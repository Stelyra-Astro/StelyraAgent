import Foundation

protocol AgentRunClient: Sendable {
    func models() async throws -> [AgentModelOption]
    func createRun(
        question: String,
        manifest: AgentCapabilityManifest,
        draftContext: [AgentDraftContextChip],
        modelID: String?,
        localMemory: AgentLocalMemorySnapshot?,
        aiDataConsent: Bool,
        language: String
    ) async throws -> AgentRunResponse
    func getRun(_ runID: String) async throws -> AgentRunResponse
    func submitAction(runID: String, actionID: String, result: [String: AgentJSONValue]) async throws -> AgentRunResponse
    func acknowledge(runID: String) async throws -> AgentRunResponse
    func cancel(runID: String) async throws -> AgentRunResponse
}

extension AgentAPIClient: AgentRunClient {}

@MainActor
final class AgentRunCoordinator: ObservableObject {
    @Published private(set) var activeRun: AgentRunResponse?
    @Published private(set) var pendingInteraction: AgentInteraction?
    @Published private(set) var isWorking = false
    @Published private(set) var errorMessage: String?

    var pendingLocalContext: AgentLocalContextSnapshot? { resumeContext?.localContext }
    var activeConversationID: UUID? { resumeContext?.conversationID }

    private let client: AgentRunClient
    private let toolExecutor: AgentAstrologyToolExecutor
    private let conversations: AgentConversationStore
    private let analysisStore: AgentAnalysisAssetStore
    private var resumeContext: ResumeContext?
    private var accumulatedChartAssetIDs: [UUID] = []
    private var inFlightRunIDs: Set<String> = []

    private struct ResumeContext {
        let conversationID: UUID
        let question: String
        var localContext: AgentLocalContextSnapshot
        let language: AppLanguage
    }

    init(
        client: AgentRunClient,
        toolExecutor: AgentAstrologyToolExecutor,
        conversations: AgentConversationStore,
        analysisStore: AgentAnalysisAssetStore
    ) {
        self.client = client
        self.toolExecutor = toolExecutor
        self.conversations = conversations
        self.analysisStore = analysisStore
    }

    func availableModels() async throws -> [AgentModelOption] {
        try await client.models()
    }

    func send(
        question: String,
        chips: [AgentDraftContextChip],
        conversationID: UUID,
        localContext: AgentLocalContextSnapshot,
        clientVersion: String,
        modelID: String? = nil,
        aiDataConsent: Bool,
        language: AppLanguage,
        replyLanguageCode: String? = nil,
        chartAssets: [ConversationChartAsset] = []
    ) async {
        guard !question.trimmed.isEmpty else { return }
        guard !isWorking, pendingInteraction == nil else { return }

        // A conversation can have at most one unresolved paid Run. If the
        // previous app task was interrupted, recover that Run instead of
        // creating a second reservation for a short follow-up such as
        // “看看” or “继续”.
        if conversations.activeRuntimeCheckpoint(for: conversationID) != nil {
            await resumePersistedRun(
                conversationID: conversationID,
                localContext: localContext,
                language: language
            )
            return
        }

        isWorking = true
        errorMessage = nil
        pendingInteraction = nil
        resumeContext = ResumeContext(
            conversationID: conversationID,
            question: question,
            localContext: localContext,
            language: language
        )
        accumulatedChartAssetIDs = []
        let localMemory = AgentLocalMemoryBuilder.build(
            conversation: conversations.conversation(id: conversationID),
            analyses: analysisStore.analyses(for: conversationID),
            chartAssets: chartAssets
        )
        conversations.append(
            .init(kind: .userMessage, text: contextualUserMessage(question: question, chips: chips, language: language)),
            to: conversationID
        )
        do {
            let run = try await client.createRun(
                question: question,
                manifest: .current(clientVersion: clientVersion),
                draftContext: chips,
                modelID: modelID,
                localMemory: localMemory,
                aiDataConsent: aiDataConsent,
                language: replyLanguageCode ?? language.rawValue
            )
            conversations.setActiveRuntimeCheckpoint(
                runID: run.runID,
                question: question,
                chartAssetIDs: [],
                locations: localContext.locations,
                for: conversationID
            )
            guard beginRunFlight(run.runID) else {
                isWorking = false
                return
            }
            defer { endRunFlight(run.runID) }
            try await process(run)
        } catch is CancellationError {
            // Backgrounding/cancellation must not turn a recoverable Run into
            // a local failure. The checkpoint remains available for the next
            // active lifecycle pass.
            isWorking = false
        } catch {
            if let run = activeRun, let context = resumeContext {
                await recoverAfterProcessingError(error, run: run, context: context)
            } else {
                failLocally(error, conversationID: conversationID, language: language)
            }
        }
    }

    func resumePersistedRun(
        conversationID: UUID,
        localContext: AgentLocalContextSnapshot,
        language: AppLanguage
    ) async {
        guard !isWorking,
              pendingInteraction == nil,
              let checkpoint = conversations.activeRuntimeCheckpoint(for: conversationID) else { return }
        guard beginRunFlight(checkpoint.runID) else { return }
        defer { endRunFlight(checkpoint.runID) }
        isWorking = true
        errorMessage = nil
        pendingInteraction = nil
        var resumedLocalContext = localContext
        for (id, location) in checkpoint.locations {
            resumedLocalContext.locations[id] = location
        }
        resumeContext = ResumeContext(
            conversationID: conversationID,
            question: checkpoint.question,
            localContext: resumedLocalContext,
            language: language
        )
        accumulatedChartAssetIDs = checkpoint.chartAssetIDs
        do {
            let run = try await client.getRun(checkpoint.runID)
            try await process(run)
        } catch is CancellationError {
            // Keep the checkpoint and retry the same Runtime Run when the
            // conversation becomes active again.
            isWorking = false
        } catch {
            if let run = activeRun, let context = resumeContext {
                await recoverAfterProcessingError(error, run: run, context: context)
            } else {
                failLocally(error, conversationID: conversationID, language: language)
            }
        }
    }

    // History may contain a checkpoint from a Run that has already settled on
    // Runtime. Reconcile only terminal states before allowing local deletion.
    // A completed Run still goes through local persistence and ACK.
    func reconcileTerminalCheckpoint(
        conversationID: UUID,
        localContext: AgentLocalContextSnapshot,
        language: AppLanguage
    ) async throws -> Bool {
        guard let checkpoint = conversations.activeRuntimeCheckpoint(for: conversationID) else { return true }
        guard !isWorking else { return false }
        let run = try await client.getRun(checkpoint.runID)
        switch run.status {
        case .acknowledged:
            analysisStore.markCreditsCommitted(runtimeRunID: run.runID)
            conversations.clearActiveRuntimeCheckpoint(for: conversationID)
        case .failed, .cancelled, .expired:
            conversations.clearActiveRuntimeCheckpoint(for: conversationID)
        case .completed:
            await resumePersistedRun(conversationID: conversationID, localContext: localContext, language: language)
        default:
            return false
        }
        return conversations.activeRuntimeCheckpoint(for: conversationID) == nil
    }

    func submitInteraction(
        result: [String: AgentJSONValue],
        displayText: String? = nil,
        localContext: AgentLocalContextSnapshot? = nil
    ) async {
        guard let interaction = pendingInteraction, let run = activeRun else { return }
        guard beginRunFlight(run.runID) else { return }
        defer { endRunFlight(run.runID) }
        if let localContext, var context = resumeContext {
            context.localContext = localContext
            resumeContext = context
        }
        guard let context = resumeContext else { return }
        persistCheckpoint(context)
        isWorking = true
        errorMessage = nil
        do {
            let resumed = try await client.submitAction(
                runID: run.runID,
                actionID: interaction.actionID,
                result: result
            )
            pendingInteraction = nil
            conversations.append(
                .init(
                    kind: .interactionResponse,
                    text: displayText ?? interactionResponseText(interaction: interaction, result: result)
                ),
                to: context.conversationID
            )
            try await process(resumed)
        } catch is CancellationError {
            isWorking = false
        } catch {
            await recoverAfterProcessingError(error, run: run, context: context)
        }
    }

    func cancelPendingRun(displayText: String? = nil) async {
        guard let run = activeRun else { return }
        let conversationID = resumeContext?.conversationID
        do {
            _ = try await client.cancel(runID: run.runID)
        } catch {
            if let conversationID {
                failLocally(error, conversationID: conversationID, language: resumeContext?.language ?? .english)
            }
            return
        }
        if let conversationID {
            if let displayText {
                conversations.append(.init(kind: .interactionResponse, text: displayText), to: conversationID)
            }
            conversations.clearActiveRuntimeCheckpoint(for: conversationID)
        }
        pendingInteraction = nil
        resumeContext = nil
        isWorking = false
    }

    private func process(_ initialRun: AgentRunResponse) async throws {
        guard let context = resumeContext else { throw AgentAPIClient.ClientError.invalidResponse }
        var run = initialRun
        activeRun = run

        while true {
            switch run.status {
            case .requiresAction, .waitingForClient:
                guard let action = run.action else { throw AgentAPIClient.ClientError.invalidResponse }
                if action.type == "astrology_tool", action.tool == "request_astrology_evidence" {
                    let result: [String: AgentJSONValue]
                    do {
                        result = try await toolExecutor.execute(
                            actionPayload: action.payload,
                            conversationID: context.conversationID,
                            context: context.localContext
                        )
                        appendChartReference(from: result, conversationID: context.conversationID)
                    } catch {
                        result = toolErrorResult(error)
                    }
                    run = try await client.submitAction(runID: run.runID, actionID: action.id, result: result)
                    activeRun = run
                } else if let interaction = AgentInteraction.decode(action: action) {
                    pendingInteraction = interaction
                    let alreadyDisplayed = conversations.conversation(id: context.conversationID)?.messages.contains {
                        $0.kind == .interaction && $0.text == interaction.prompt
                    } == true
                    if !alreadyDisplayed {
                        conversations.append(.init(kind: .interaction, text: interaction.prompt), to: context.conversationID)
                    }
                    isWorking = false
                    return
                } else {
                    throw AgentAPIClient.ClientError.invalidResponse
                }

            case .completed:
                let answer = text(from: run.finalAnswer) ?? "Analysis completed."
                let alreadyDisplayed = conversations.conversation(id: context.conversationID)?.messages.contains {
                    $0.kind == .assistantMessage && $0.text == answer
                } == true
                if !alreadyDisplayed {
                    conversations.append(.init(kind: .assistantMessage, text: answer), to: context.conversationID)
                }
                if !isNonBillableFinal(run.finalAnswer) {
                    let analysis = analysisStore.save(
                        runtimeRunID: run.runID,
                        conversationID: context.conversationID,
                        userQuestion: context.question,
                        creditsSpent: run.creditsRequired ?? 1,
                        creditsCommitted: false,
                        analysisPlanJSON: nil,
                        chartAssetRefs: accumulatedChartAssetIDs,
                        keyEvidenceRefs: [],
                        finalAnswer: answer
                    )
                    conversations.addAnalysisRef(analysis.analysisID, to: context.conversationID)
                    if !conversations.hasUserRenamedTitle(for: context.conversationID) {
                        if let title = title(from: run.finalAnswer), !title.trimmed.isEmpty {
                            conversations.setTitle(title, for: context.conversationID)
                        } else {
                            conversations.setFallbackTitle(from: context.question, for: context.conversationID)
                        }
                    }
                }
                _ = try await client.acknowledge(runID: run.runID)
                // The local asset is intentionally staged before ACK so a
                // crash cannot lose a completed answer. It becomes visible in
                // Credit History only after the server confirms the charge.
                analysisStore.markCreditsCommitted(runtimeRunID: run.runID)
                conversations.clearActiveRuntimeCheckpoint(for: context.conversationID)
                activeRun = try? await client.getRun(run.runID)
                pendingInteraction = nil
                resumeContext = nil
                isWorking = false
                return

            case .failed, .cancelled, .expired:
                conversations.clearActiveRuntimeCheckpoint(for: context.conversationID)
                let reason = run.failureReason
                throw NSError(
                    domain: "StelyraAgentRun",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: localizedFailureMessage(reason: reason, language: context.language)]
                )

            case .created, .reasoning, .resuming, .finalizing:
                try await Task.sleep(for: .milliseconds(250))
                run = try await client.getRun(run.runID)
                activeRun = run

            case .acknowledged:
                // Covers the crash window after Runtime committed the ACK but
                // before the previous app process persisted this local flag.
                analysisStore.markCreditsCommitted(runtimeRunID: run.runID)
                conversations.clearActiveRuntimeCheckpoint(for: context.conversationID)
                pendingInteraction = nil
                resumeContext = nil
                isWorking = false
                return
            }
        }
    }

    private func toolErrorResult(_ error: Error) -> [String: AgentJSONValue] {
        let code: String
        var details: [String: AgentJSONValue] = [:]
        if let toolError = error as? AgentAstrologyToolExecutor.ToolError {
            code = toolError.code
            switch toolError {
            case let .missingSubject(subject): details["subject"] = .string(subject)
            case let .missingLocation(location): details["location"] = .string(location)
            case let .missingDate(capability): details["capability"] = .string(capability)
            case let .missingTimeScope(capability): details["capability"] = .string(capability)
            case let .missingInputs(requirements):
                details["requirements"] = .array(requirements.map { requirement in
                    var value: [String: AgentJSONValue] = [
                        "id": .string(requirement.id),
                        "type": .string(requirement.type.rawValue),
                        "label": .string(requirement.label),
                        "required": .bool(requirement.required),
                        "allow_create": .bool(requirement.allowCreate),
                    ]
                    if let role = requirement.role { value["role"] = .string(role) }
                    if let requestedID = requirement.requestedID { value["requested_id"] = .string(requestedID) }
                    return .object(value)
                })
            default: break
            }
        } else {
            code = "local_calculation_failed"
        }
        details["code"] = .string(code)
        details["message"] = .string(error.localizedDescription)
        details["recoverable"] = .bool(true)
        return [
            "error": .object(details),
        ]
    }

    private func interactionResponseText(
        interaction: AgentInteraction,
        result: [String: AgentJSONValue]
    ) -> String {
        var parts: [String] = []
        if case let .string(selection)? = result["selection"], !selection.trimmed.isEmpty {
            parts.append(selection)
        }
        if case let .object(fields)? = result["fields"] {
            parts.append(contentsOf: fields.keys.sorted().compactMap { key in
                guard case let .string(value) = fields[key], !value.trimmed.isEmpty else { return nil }
                return value
            })
        }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        if case .bool(true)? = result["approved"] {
            return interaction.kind == .planReview ? "Approved analysis plan" : "Confirmed"
        }
        if case .bool(true)? = result["declined"] { return "Declined" }
        return "Provided required information"
    }

    private func appendChartReference(from result: [String: AgentJSONValue], conversationID: UUID) {
        guard case let .array(rawIDs)? = result["chart_asset_ids"] else { return }
        let assetIDs = rawIDs.compactMap { value -> UUID? in
            guard case let .string(raw) = value else { return nil }
            return UUID(uuidString: raw)
        }
        guard !assetIDs.isEmpty else { return }
        for assetID in assetIDs where !accumulatedChartAssetIDs.contains(assetID) {
            accumulatedChartAssetIDs.append(assetID)
        }
        if let context = resumeContext {
            conversations.setActiveRuntimeCheckpoint(
                runID: activeRun?.runID ?? "",
                question: context.question,
                chartAssetIDs: accumulatedChartAssetIDs,
                locations: context.localContext.locations,
                for: conversationID
            )
        }
        let label = assetIDs.count == 1 ? "1 chart analyzed" : "\(assetIDs.count) charts analyzed"
        conversations.append(.init(kind: .chartReference, text: label, chartAssetIDs: assetIDs), to: conversationID)
    }

    private func text(from value: AgentJSONValue?) -> String? {
        guard let value else { return nil }
        switch value {
        case let .string(text): return text
        case let .object(object):
            if case let .string(text)? = object["text"] { return text }
            if case let .string(text)? = object["answer"] { return text }
            return nil
        default: return nil
        }
    }

    private func title(from value: AgentJSONValue?) -> String? {
        guard case let .object(object)? = value,
              case let .string(title)? = object["title"] else { return nil }
        return title
    }

    private func isNonBillableFinal(_ value: AgentJSONValue?) -> Bool {
        guard case let .object(object)? = value,
              case let .bool(nonBillable)? = object["nonBillable"] else { return false }
        return nonBillable
    }

    private func recoverAfterProcessingError(_ error: Error, run: AgentRunResponse, context: ResumeContext) async {
        do {
            let latest = try await client.getRun(run.runID)
            switch latest.status {
            case .created, .reasoning, .resuming, .finalizing, .requiresAction, .waitingForClient, .completed, .acknowledged:
                activeRun = latest
                do {
                    try await process(latest)
                } catch {
                    if let checked = try? await client.getRun(run.runID),
                       [.failed, .cancelled, .expired].contains(checked.status) {
                        failTerminalRunLocally(error, context: context)
                    } else {
                        activeRun = latest
                        errorMessage = nil
                        isWorking = false
                    }
                }
            case .failed, .cancelled, .expired:
                failTerminalRunLocally(error, context: context)
            }
        } catch {
            activeRun = run
            errorMessage = nil
            isWorking = false
        }
    }

    private func failTerminalRunLocally(_ error: Error, context: ResumeContext) {
        conversations.clearActiveRuntimeCheckpoint(for: context.conversationID)
        failLocally(error, conversationID: context.conversationID, language: context.language)
    }

    private func failLocally(_ error: Error, conversationID: UUID, language: AppLanguage) {
        let message = localizedFailureMessage(reason: error.localizedDescription, language: language)
        errorMessage = message
        conversations.append(.init(kind: .systemNotice, text: message), to: conversationID)
        isWorking = false
    }

    private func contextualUserMessage(
        question: String,
        chips: [AgentDraftContextChip],
        language: AppLanguage
    ) -> String {
        guard !chips.isEmpty else { return question }
        let heading = language == .simplifiedChinese ? "已选上下文" : "Selected context"
        let selections = chips.map { "• \($0.title)" }.joined(separator: "\n")
        return "\(question)\n\n\(heading)：\n\(selections)"
    }

    private func localizedFailureMessage(reason: String?, language: AppLanguage) -> String {
        let raw = reason?.lowercased() ?? ""
        if language == .simplifiedChinese {
            if raw.contains("credit") || raw.contains("evidence") || raw.contains("grounded") || raw.contains("validate") || raw.contains("repeat") || raw.contains("budget") || raw.contains("astrology") {
                return "本次分析未能生成可验证的结果，积分已退回。请重试或缩小问题范围。"
            }
            return "本次分析未能完成，积分已退回。请检查资料后重试。"
        }
        if language != .english {
            return "This analysis could not be completed. Your Credit was returned. Please retry or check the information."
        }
        return "This analysis could not be completed. Your Credit was returned. Please retry or check the information."
    }

    private func persistCheckpoint(_ context: ResumeContext) {
        guard let runID = activeRun?.runID else { return }
        conversations.setActiveRuntimeCheckpoint(
            runID: runID,
            question: context.question,
            chartAssetIDs: accumulatedChartAssetIDs,
            locations: context.localContext.locations,
            for: context.conversationID
        )
    }

    private func beginRunFlight(_ runID: String) -> Bool {
        guard !inFlightRunIDs.contains(runID) else { return false }
        inFlightRunIDs.insert(runID)
        return true
    }

    private func endRunFlight(_ runID: String) {
        inFlightRunIDs.remove(runID)
    }
}
