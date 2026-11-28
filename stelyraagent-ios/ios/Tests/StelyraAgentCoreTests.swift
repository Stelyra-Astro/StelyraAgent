import XCTest
import CoreLocation
@testable import StelyraAgent

private actor TestAgentRunClient: AgentRunClient {
    private var current: AgentRunResponse
    private(set) var createRunCalls = 0
    private(set) var getRunCalls = 0
    private(set) var acknowledgeCalls = 0

    init(current: AgentRunResponse) {
        self.current = current
    }

    func models() async throws -> [AgentModelOption] { [] }

    func createRun(
        question: String,
        manifest: AgentCapabilityManifest,
        draftContext: [AgentDraftContextChip],
        modelID: String?,
        localMemory: AgentLocalMemorySnapshot?,
        aiDataConsent: Bool,
        language: String
    ) async throws -> AgentRunResponse {
        createRunCalls += 1
        throw NSError(domain: "TestAgentRunClient", code: 1)
    }

    func getRun(_ runID: String) async throws -> AgentRunResponse {
        getRunCalls += 1
        return current
    }

    func submitAction(runID: String, actionID: String, result: [String: AgentJSONValue]) async throws -> AgentRunResponse {
        current
    }

    func acknowledge(runID: String) async throws -> AgentRunResponse {
        acknowledgeCalls += 1
        current = AgentRunResponse(
            runID: current.runID,
            status: .acknowledged,
            creditsRequired: current.creditsRequired,
            action: nil,
            finalAnswer: nil,
            failureReason: nil
        )
        return current
    }

    func cancel(runID: String) async throws -> AgentRunResponse { current }

    func callCounts() -> (create: Int, get: Int, acknowledge: Int) {
        (createRunCalls, getRunCalls, acknowledgeCalls)
    }
}

@MainActor
final class StelyraAgentCoreTests: XCTestCase {
    func testSuggestionPickerHasFourFallbacksAndAChangeCandidate() {
        let defaults = AgentSuggestionPicker.defaultQuestions(savedPersonName: nil)
        XCTAssertEqual(defaults.count, 4)
        XCTAssertEqual(Set(defaults).count, 4)
        XCTAssertEqual(AgentSuggestionPicker.alternatives(to: defaults[0], in: defaults).count, 3)
    }

    func testSuggestionPickerUsesSavedPersonOnlyForFourthDefault() {
        let questions = AgentSuggestionPicker.defaultQuestions(savedPersonName: "Bill")
        XCTAssertEqual(questions.count, 4)
        XCTAssertEqual(questions[3], "What should I understand about my relationship with Bill?")
        XCTAssertEqual(questions[0], "What should I focus on in the next three months?")
    }

    func testDeletingOneConversationKeepsSharedChartArtifactUntilLastReferenceIsRemoved() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-clear-chart-\(UUID().uuidString)", isDirectory: true)
        let first = UUID()
        let second = UUID()
        let store = AgentChartAssetStore(directory: directory)
        for conversationID in [first, second] {
            _ = store.addLogicalAsset(
                conversationID: conversationID,
                semanticFingerprint: "shared-chart",
                chartKind: "you.natal",
                subjectRefs: ["primary"],
                displaySubjects: ["You"],
                locationSummary: nil,
                timeSummary: nil,
                resolution: nil
            )
        }
        let artifact = directory.appendingPathComponent("StelyraAgent/ChartAssets/Artifacts/shared-chart.json")
        try Data("artifact".utf8).write(to: artifact)

        store.removeConversationAssets(first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: artifact.path))
        XCTAssertEqual(store.assets.count, 1)
        store.removeConversationAssets(second)
        XCTAssertFalse(FileManager.default.fileExists(atPath: artifact.path))
        XCTAssertTrue(store.assets.isEmpty)
    }

    func testDeletingConversationRemovesOnlyItsAnalysisFiles() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-clear-analysis-\(UUID().uuidString)", isDirectory: true)
        let store = AgentAnalysisAssetStore(directory: directory)
        let first = UUID()
        let second = UUID()
        for conversationID in [first, second] {
            _ = store.save(
                runtimeRunID: UUID().uuidString,
                conversationID: conversationID,
                userQuestion: "Question",
                analysisPlanJSON: nil,
                chartAssetRefs: [],
                keyEvidenceRefs: [],
                finalAnswer: "Answer"
            )
        }
        store.removeConversationAnalyses(first)
        XCTAssertTrue(store.analyses(for: first).isEmpty)
        XCTAssertEqual(store.analyses(for: second).count, 1)
    }

    func testEmptyNewConversationIsTransientUntilFirstMessage() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-empty-chat-\(UUID().uuidString)", isDirectory: true)
        let store = AgentConversationStore(directory: directory)
        let first = store.createConversation()
        let file = directory.appendingPathComponent("StelyraAgent/Conversations/\(first.id.uuidString).json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))

        let second = store.createConversation()
        XCTAssertEqual(store.conversations.map(\.id), [second.id])
        store.append(.init(kind: .userMessage, text: "A real question"), to: second.id)
        let secondFile = directory.appendingPathComponent("StelyraAgent/Conversations/\(second.id.uuidString).json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: secondFile.path))
    }

    func testMarkdownRendererConvertsHeadingsAndEmphasisToReadableText() {
        let rendered = AgentMarkdownRenderer.render("# Report\n\n**Important**")
        let readableText = String(rendered.characters)

        XCTAssertTrue(readableText.contains("Report"))
        XCTAssertTrue(readableText.contains("Important"))
        XCTAssertFalse(readableText.contains("#"))
        XCTAssertFalse(readableText.contains("**"))
        XCTAssertGreaterThan(rendered.runs.count, 1)
    }

    func testCreditHistoryCountsOnlyAnalysesConfirmedAfterRuntimeAck() {
        let conversationID = UUID()
        var conversation = AgentConversation.new(id: conversationID)
        let committed = AgentAnalysisAsset(
            analysisID: UUID(),
            runtimeRunID: "run_committed",
            conversationID: conversationID,
            userQuestion: "Committed",
            creditsSpent: 3,
            creditsCommitted: true,
            analysisPlanJSON: nil,
            chartAssetRefs: [],
            keyEvidenceRefs: [],
            finalAnswer: "Answer",
            createdAt: Date()
        )
        let awaitingAck = AgentAnalysisAsset(
            analysisID: UUID(),
            runtimeRunID: "run_awaiting_ack",
            conversationID: conversationID,
            userQuestion: "Awaiting ACK",
            creditsSpent: 2,
            creditsCommitted: false,
            analysisPlanJSON: nil,
            chartAssetRefs: [],
            keyEvidenceRefs: [],
            finalAnswer: "Answer",
            createdAt: Date()
        )
        conversation.analysisRefs = [committed.analysisID, awaitingAck.analysisID]

        XCTAssertEqual(
            AgentCreditHistory.creditsSpent(in: conversation, analyses: [committed, awaitingAck]),
            3
        )
    }

    func testEmptyProfileDraftContainsNoLegacySampleIdentity() {
        let draft = UserProfile.emptyDraft(now: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(draft.name, "")
        XCTAssertEqual(draft.placeName, "")
        XCTAssertEqual(draft.latitude, 0)
        XCTAssertEqual(draft.longitude, 0)
    }

    func testTransitOrbIsOwnedByStelyraAgentPolicy() {
        XCTAssertEqual(StelyraAgentChartPolicy.transitAspectOrbDegrees, 3.0)
    }

    func testMissingLocalInputsAreAggregatedBeforeCalculation() async throws {
        let incomplete = UserProfile.emptyDraft(now: Date(timeIntervalSince1970: 1_700_000_000))
        let context = AgentLocalContextSnapshot(
            primaryID: "primary",
            primary: incomplete,
            primaryIsConfigured: false,
            savedPeople: ["primary": incomplete],
            locations: [:],
            preset: .modern
        )
        let assetDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-missing-inputs-\(UUID().uuidString)", isDirectory: true)
        let executor = AgentAstrologyToolExecutor(assetStore: AgentChartAssetStore(directory: assetDirectory))

        do {
            _ = try await executor.execute(
                actionPayload: request(
                    capability: "you.transit",
                    locations: ["analysis_location"],
                    timeScope: ["end": .string("2027-01-01")]
                ),
                conversationID: UUID(),
                context: context
            )
            XCTFail("Calculation should stop at the native required-input handoff")
        } catch let error as AgentAstrologyToolExecutor.ToolError {
            guard case let .missingInputs(requirements) = error else {
                return XCTFail("Expected an aggregated missing-input error, got \(error)")
            }
            XCTAssertEqual(requirements.map(\.type), [.profile, .location, .dateRange])
        }
    }

    func testTargetDateIsRequiredInsteadOfSilentlyUsingToday() async throws {
        let profile = UserProfile(
            name: "Date Smoke",
            birthDateUTC: Date(timeIntervalSince1970: 631152000),
            placeName: "Beijing",
            timezoneID: "Asia/Shanghai",
            latitude: 39.9042,
            longitude: 116.4074
        )
        let location = ChartLocationSelection(
            placeName: profile.placeName,
            timezoneID: profile.timezoneID,
            latitude: profile.latitude,
            longitude: profile.longitude
        )
        let context = AgentLocalContextSnapshot(
            primaryID: "primary",
            primary: profile,
            primaryIsConfigured: true,
            savedPeople: ["primary": profile],
            locations: ["primary": location],
            preset: .modern
        )
        let assetDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-missing-date-\(UUID().uuidString)", isDirectory: true)
        let executor = AgentAstrologyToolExecutor(assetStore: AgentChartAssetStore(directory: assetDirectory))

        do {
            _ = try await executor.execute(
                actionPayload: request(capability: "you.transit"),
                conversationID: UUID(),
                context: context
            )
            XCTFail("Transit without a target date should request the date form")
        } catch let error as AgentAstrologyToolExecutor.ToolError {
            guard case let .missingInputs(requirements) = error else {
                return XCTFail("Expected a missing-date handoff, got \(error)")
            }
            XCTAssertEqual(requirements.map(\.type), [.date])
        }
    }

    func testDeviceLocalNatalAndTransitProduceAssetsAndEvidence() async throws {
        let profile = UserProfile(
            name: "Device Smoke",
            birthDateUTC: Date(timeIntervalSince1970: 631152000),
            placeName: "Beijing",
            timezoneID: "Asia/Shanghai",
            latitude: 39.9042,
            longitude: 116.4074
        )
        let location = ChartLocationSelection(
            placeName: profile.placeName,
            timezoneID: profile.timezoneID,
            latitude: profile.latitude,
            longitude: profile.longitude
        )
        let context = AgentLocalContextSnapshot(
            primaryID: "primary",
            primary: profile,
            primaryIsConfigured: true,
            savedPeople: ["primary": profile],
            locations: ["primary": location],
            preset: .modern
        )
        let assetDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-device-smoke-\(UUID().uuidString)", isDirectory: true)
        let assets = AgentChartAssetStore(directory: assetDirectory)
        let executor = AgentAstrologyToolExecutor(assetStore: assets)
        let conversationID = UUID()

        let natal = try await executor.execute(
            actionPayload: request(capability: "you.natal"),
            conversationID: conversationID,
            context: context
        )
        XCTAssertFalse(arrayValue(natal["facts"]).isEmpty)
        XCTAssertEqual(arrayValue(natal["chart_asset_ids"]).count, 1)
        XCTAssertNotNil(assets.assets.first.flatMap(assets.computedPayload(for:)))

        let targetDate = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: 1_767_168_000))
        let transit = try await executor.execute(
            actionPayload: request(
                capability: "you.transit",
                timeScope: ["start": .string(targetDate)]
            ),
            conversationID: conversationID,
            context: context
        )
        XCTAssertFalse(arrayValue(transit["facts"]).isEmpty)
        XCTAssertEqual(arrayValue(transit["chart_asset_ids"]).count, 1)
        XCTAssertEqual(assets.assets.count, 2)
        XCTAssertTrue(assets.assets.allSatisfy { assets.computedPayload(for: $0) != nil })
    }

    func testSameConversationDoesNotCreateDuplicateLogicalChartAssets() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-dedup-\(UUID().uuidString)", isDirectory: true)
        let conversationID = UUID()
        let store = AgentChartAssetStore(directory: directory)

        let first = store.addLogicalAsset(
            conversationID: conversationID,
            semanticFingerprint: "same-chart",
            chartKind: "you.natal",
            subjectRefs: ["primary"],
            displaySubjects: ["我"],
            locationSummary: nil,
            timeSummary: nil,
            resolution: nil
        )
        let duplicate = store.addLogicalAsset(
            conversationID: conversationID,
            semanticFingerprint: "same-chart",
            chartKind: "you.natal",
            subjectRefs: ["primary"],
            displaySubjects: ["我"],
            locationSummary: nil,
            timeSummary: nil,
            resolution: nil
        )
        let otherConversation = store.addLogicalAsset(
            conversationID: UUID(),
            semanticFingerprint: "same-chart",
            chartKind: "you.natal",
            subjectRefs: ["primary"],
            displaySubjects: ["我"],
            locationSummary: nil,
            timeSummary: nil,
            resolution: nil
        )

        XCTAssertEqual(first.assetID, duplicate.assetID)
        XCTAssertEqual(store.assets(for: conversationID).map(\.assetID), [first.assetID])
        XCTAssertNotEqual(first.assetID, otherConversation.assetID)
    }

    func testLegacyDuplicateChartAssetsAreNormalizedWhenTheIndexReloads() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-dedup-reload-\(UUID().uuidString)", isDirectory: true)
        let conversationID = UUID()
        let first = ConversationChartAsset(
            assetID: UUID(), conversationID: conversationID, semanticFingerprint: "same-chart",
            chartKind: "you.natal", subjectRefs: ["primary"], displaySubjects: ["我"],
            locationSummary: nil, timeSummary: nil, resolution: nil, createdAt: Date(timeIntervalSince1970: 1),
            usedByMessageIDs: []
        )
        let duplicate = ConversationChartAsset(
            assetID: UUID(), conversationID: conversationID, semanticFingerprint: "same-chart",
            chartKind: "you.natal", subjectRefs: ["primary"], displaySubjects: ["我"],
            locationSummary: nil, timeSummary: nil, resolution: nil, createdAt: Date(timeIntervalSince1970: 2),
            usedByMessageIDs: []
        )
        let indexURL = directory
            .appendingPathComponent("StelyraAgent/ChartAssets", isDirectory: true)
            .appendingPathComponent("assets.json")
        try FileManager.default.createDirectory(at: indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([first, duplicate]).write(to: indexURL)

        let store = AgentChartAssetStore(directory: directory)

        XCTAssertEqual(store.assets(for: conversationID).count, 1)
        XCTAssertEqual(store.assets(for: conversationID).first?.assetID, first.assetID)
    }

    func testLocalMemoryPreservesTheTailOfAnAssistantAnswerForFollowUpIntent() throws {
        let conversationID = UUID()
        var conversation = AgentConversation.new(id: conversationID)
        conversation.messages = [
            .init(
                kind: .assistantMessage,
                text: String(repeating: "本命盘结论。", count: 120)
                    + "\n\n后续可以结合现实推运，看看今年哪些阶段会被触发。"
            ),
        ]

        let memory = try XCTUnwrap(AgentLocalMemoryBuilder.build(conversation: conversation, analyses: []))

        XCTAssertTrue(memory.conversationHistory.first?.text.contains("看看今年哪些阶段") == true)
    }

    func testReturningToChatFetchesCompletedRunInsteadOfCreatingANewRun() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stelyraagent-run-recovery-\(UUID().uuidString)", isDirectory: true)
        let conversations = AgentConversationStore(directory: directory)
        let conversation = conversations.createConversation()
        conversations.setActiveRuntimeCheckpoint(
            runID: "run_completed",
            question: "看看今年哪些阶段",
            chartAssetIDs: [],
            for: conversation.id
        )
        let completed = AgentRunResponse(
            runID: "run_completed",
            status: .completed,
            creditsRequired: 1,
            action: nil,
            finalAnswer: .object(["answer": .string("今年的阶段性变化需要结合行运证据解读。")]),
            failureReason: nil
        )
        let client = TestAgentRunClient(current: completed)
        let analyses = AgentAnalysisAssetStore(directory: directory)
        let coordinator = AgentRunCoordinator(
            client: client,
            toolExecutor: AgentAstrologyToolExecutor(assetStore: AgentChartAssetStore(directory: directory)),
            conversations: conversations,
            analysisStore: analyses
        )
        let profile = UserProfile.emptyDraft(now: Date(timeIntervalSince1970: 1_700_000_000))
        let context = AgentLocalContextSnapshot(
            primaryID: "primary",
            primary: profile,
            primaryIsConfigured: false,
            savedPeople: ["primary": profile],
            locations: [:],
            preset: .modern
        )

        await coordinator.resumePersistedRun(
            conversationID: conversation.id,
            localContext: context,
            language: .simplifiedChinese
        )

        let callCounts = await client.callCounts()
        XCTAssertEqual(callCounts.create, 0)
        XCTAssertEqual(callCounts.get, 2)
        XCTAssertEqual(callCounts.acknowledge, 1)
        XCTAssertFalse(coordinator.isWorking)
        XCTAssertNil(conversations.activeRuntimeCheckpoint(for: conversation.id))
        XCTAssertEqual(conversations.conversation(id: conversation.id)?.messages.last?.text, "今年的阶段性变化需要结合行运证据解读。")
        XCTAssertEqual(analyses.analyses(for: conversation.id).count, 1)
    }

    func testLocalCityCatalogReturnsTimezoneForSearchAndMapPoint() throws {
        let store = try AgentOfflineLocationStore()

        let paris = try XCTUnwrap(store.search("Paris", limit: 6).first {
            $0.timezoneID == "Europe/Paris"
        })
        XCTAssertEqual(paris.name, "Paris")
        XCTAssertEqual(paris.countryCode, "FR")

        let mapPoint = try XCTUnwrap(store.resolve(CLLocationCoordinate2D(latitude: 48.8566, longitude: 2.3522)))
        XCTAssertEqual(mapPoint.timezoneID, "Europe/Paris")
        XCTAssertLessThan(
            CLLocation(latitude: mapPoint.latitude, longitude: mapPoint.longitude)
                .distance(from: CLLocation(latitude: 48.8566, longitude: 2.3522)),
            2_000
        )

        XCTAssertNil(store.resolve(CLLocationCoordinate2D(latitude: 0, longitude: -140)))
    }

    private func request(
        capability: String,
        locations: [String] = [],
        timeScope: [String: AgentJSONValue] = [:]
    ) -> [String: AgentJSONValue] {
        var body: [String: AgentJSONValue] = [
            "capability": .string(capability),
            "subjects": .array([.string("primary")])
        ]
        if !locations.isEmpty { body["locations"] = .array(locations.map(AgentJSONValue.string)) }
        if !timeScope.isEmpty { body["time_scope"] = .object(timeScope) }
        return [
            "requests": .array([.object(body)])
        ]
    }

    private func arrayValue(_ value: AgentJSONValue?) -> [AgentJSONValue] {
        guard case let .array(values)? = value else { return [] }
        return values
    }
}
