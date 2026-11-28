import AuthenticationServices
import SwiftUI
import UIKit
import Combine

@MainActor
struct StelyraAgentChatView: View {
    @EnvironmentObject private var model: StelyraAgentLocalModel
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var conversations: AgentConversationStore
    @StateObject private var assets: AgentChartAssetStore
    @StateObject private var analyses: AgentAnalysisAssetStore
    @StateObject private var account: AgentAccountCoordinator
    @StateObject private var storeKit: AgentStoreKitCoordinator
    @StateObject private var revenueCat: AgentRevenueCatCoordinator
    @StateObject private var runs: AgentRunCoordinator

    @State private var conversationID: UUID?
    @State private var input = ""
    @State private var chips: [AgentDraftContextChip] = []
    @State private var sheet: Sheet?
    @State private var showsAIConsent = false
    @State private var availableModels: [AgentModelOption] = []
    @State private var selectedModelID: String?
    // The UIKit text view is the focus owner. A plain binding avoids SwiftUI
    // FocusState re-evaluating as false during each textViewDidChange callback.
    @State private var isMessageFieldFocused = false
    @State private var isHistorySidebarOpen = false
    @State private var displayedSuggestion = ""
    @State private var isRenamingConversation = false
    @State private var proposedConversationTitle = ""
    @State private var localOwnerID: String?
    private let latestMessageAnchorID = "agent.latest-message-anchor"
    private static let localOwnerKey = "stelyraagent.local.owner.account-id.v1"

    fileprivate enum Sheet: String, Identifiable {
        case add
        case charts
        case themes
        case profiles
        case assets
        case more
        case profile
        case account
        case credits
        case settings
        case privacy
        case legal
        case support
        var id: String { rawValue }
    }

    init() {
        let conversationStore = AgentConversationStore()
        let assetStore = AgentChartAssetStore()
        let analysisStore = AgentAnalysisAssetStore()
        let credentialStore = AgentCredentialStore()
        let apiClient = AgentAPIClient(backupBaseURL: AgentAPIClient.configuredBackupURL())
        let accountCoordinator = AgentAccountCoordinator(client: apiClient, credentialStore: credentialStore)
        let existingOwnerID = UserDefaults.standard.string(forKey: Self.localOwnerKey)
        let initialOwnerID = existingOwnerID ?? accountCoordinator.session?.accountID
        if existingOwnerID == nil, let initialOwnerID {
            // Existing installations with an active Apple session belong to that account.
            UserDefaults.standard.set(initialOwnerID, forKey: Self.localOwnerKey)
        }
        let storeKitCoordinator = AgentStoreKitCoordinator { [weak accountCoordinator] _, signedJWS in
            guard let accountCoordinator else { return false }
            return try await accountCoordinator.reconcileStoreTransaction(signedJWS: signedJWS)
        }
        let runCoordinator = AgentRunCoordinator(
            client: apiClient,
            toolExecutor: AgentAstrologyToolExecutor(assetStore: assetStore),
            conversations: conversationStore,
            analysisStore: analysisStore
        )

        _conversations = StateObject(wrappedValue: conversationStore)
        _assets = StateObject(wrappedValue: assetStore)
        _analyses = StateObject(wrappedValue: analysisStore)
        _account = StateObject(wrappedValue: accountCoordinator)
        _storeKit = StateObject(wrappedValue: storeKitCoordinator)
        _revenueCat = StateObject(wrappedValue: AgentRevenueCatCoordinator(
            account: accountCoordinator,
            storeKit: storeKitCoordinator
        ))
        _runs = StateObject(wrappedValue: runCoordinator)
        _localOwnerID = State(initialValue: initialOwnerID)
    }

    var body: some View {
        GeometryReader { geometry in
            if canAccessLocalData {
            let sidebarWidth = geometry.size.width * 0.75
            ZStack(alignment: .leading) {
                AgentConversationHistoryView(
                    store: conversations,
                    analyses: analyses,
                    selectedID: conversationID,
                    selectConversation: selectConversation,
                    createNewConversation: createNewConversation,
                    clearConversations: clearConversations,
                    prepareClear: prepareToClearConversations
                )
                .frame(width: sidebarWidth, height: geometry.size.height)

                ZStack {
                    ScreenBackground()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                AgentTopBar(
                    title: currentConversationTitle,
                    subtitle: messages.isEmpty ? "Private conversation · stored on this device" : "Stelyra Agent · local charts + AI analysis",
                    credits: account.credits,
                    renameConversation: beginRenameConversation,
                    openCredits: { dismissKeyboard(); sheet = .credits },
                    showConversationHistory: openHistorySidebar,
                    showMoreMenu: { dismissKeyboard(); sheet = .more }
                )

                ScrollViewReader { proxy in
                    ScrollView {
                        // Conversations are local and usually short. A regular
                        // stack keeps ScrollViewReader's history selection and
                        // latest-message anchor in one stable layout pass on
                        // device; LazyVStack can repeatedly invalidate the
                        // AttributeGraph when the selected conversation swaps
                        // from empty to populated content.
                        VStack(alignment: .leading, spacing: 18) {
                            if messages.isEmpty { emptyState }
                            else { messageList }

                            if let interaction = runs.pendingInteraction {
                                if interaction.kind == .requiredInput {
                                    AgentRequiredInputView(
                                        model: model,
                                        interaction: interaction,
                                        context: runs.pendingLocalContext ?? AgentLocalContextSnapshot.from(model: model)
                                    ) { result, displayText, context in
                                        Task {
                                            await runs.submitInteraction(
                                                result: result,
                                                displayText: displayText,
                                                localContext: context
                                            )
                                        }
                                    } onDecline: {
                                        Task {
                                            await runs.submitInteraction(
                                                result: ["declined": .bool(true)],
                                                displayText: "Declined required information"
                                            )
                                        }
                                    }
                                    .id(interaction.actionID)
                                } else {
                                    AgentInteractionView(interaction: interaction, language: model.language) { result in
                                        Task {
                                            await runs.submitInteraction(
                                                result: result,
                                                displayText: interactionChoiceText(interaction: interaction, result: result)
                                            )
                                        }
                                    } onDecline: {
                                        Task {
                                            if interaction.kind == .planReview {
                                                await runs.cancelPendingRun(displayText: "Cancelled analysis plan")
                                            }
                                            else {
                                                await runs.submitInteraction(
                                                    result: ["declined": .bool(true)],
                                                    displayText: "Use best judgment"
                                                )
                                            }
                                        }
                                    }
                                    .id(interaction.actionID)
                                }
                            }

                            if isAnalyzing {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("Analyzing…").font(.footnote).foregroundStyle(AppTheme.muted)
                                }
                                .accessibilityIdentifier("agent.analyzing")
                            }

                            Color.clear
                                .frame(height: 1)
                                .id(latestMessageAnchorID)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 16)
                        .padding(.bottom, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scrollDismissesKeyboard(.interactively)
                    .onTapGesture { dismissKeyboard() }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 10).onEnded { value in
                            if value.translation.height > 0 { dismissKeyboard() }
                        }
                    )
                    .onAppear { scheduleScrollToLatest(using: proxy, animated: false) }
                    .onChange(of: conversationID) { _, _ in
                        scheduleScrollToLatest(using: proxy, animated: false)
                    }
                    .onChange(of: messages.count) { _, _ in
                        scheduleScrollToLatest(using: proxy, animated: true)
                    }
                    .onChange(of: isMessageFieldFocused) { _, isFocused in
                        if isFocused { scheduleScrollToLatest(using: proxy, animated: true) }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                        guard isMessageFieldFocused else { return }
                        scheduleScrollToLatest(using: proxy, animated: true)
                    }
                }

                composer
                    .padding(.bottom, isMessageFieldFocused ? 0 : -min(geometry.safeAreaInsets.bottom * 0.3, 10))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .background(AppTheme.background)
                .compositingGroup()
                .overlay {
                    if isHistorySidebarOpen {
                        Color.black.opacity(0.28)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: closeHistorySidebar)
                            .accessibilityIdentifier("agent.sidebar.dismiss")
                    }
                }
                .offset(x: isHistorySidebarOpen ? sidebarWidth : 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.5,
                          abs(value.translation.width) > 60 else { return }
                    if value.translation.width > 0 && !isHistorySidebarOpen { openHistorySidebar() }
                    if value.translation.width < 0 && isHistorySidebarOpen { closeHistorySidebar() }
                }
            )
            } else {
                accountAccessGate
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .background(ScreenBackground())
        .alert("Rename conversation", isPresented: $isRenamingConversation) {
            TextField("Conversation name", text: $proposedConversationTitle)
            Button("Cancel", role: .cancel) { }
            Button("Save") { saveConversationTitle() }
        } message: {
            Text("Choose a name for this conversation.")
        }
        .task {
            if localOwnerID == nil && !account.isSignedIn {
                // This pre-release installation has no real users. Discard unowned
                // test data so a later sign-in cannot claim another person's data.
                clearUnownedTestData()
            }
            guard canAccessLocalData else { return }
            ensureConversation()
            await account.refreshCredits()
            await loadModels()
            await restorePersistedRunIfNeeded()
        }
        .task(id: account.session?.accountID) {
            guard let accountID = account.session?.accountID else {
                revenueCat.clearIdentity()
                return
            }
            bindLocalOwnerIfUnclaimed(to: accountID)
            guard localOwnerID == accountID else { return }
            ensureConversation()
            await revenueCat.activate(accountID: accountID)
            // This is recovery of unfinished Apple transactions only. It is not
            // a RevenueCat consumable restore and never creates a new identity.
            _ = await storeKit.reconcileUnfinished()
            await restorePersistedRunIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await restorePersistedRunIfNeeded() }
        }
        .onChange(of: account.session?.accountID) { _, newAccountID in
            if let newAccountID { bindLocalOwnerIfUnclaimed(to: newAccountID) }
            if newAccountID == nil || localOwnerID != newAccountID {
                closeHistorySidebar()
                sheet = nil
                input = ""
                chips = []
                conversationID = nil
                dismissKeyboard()
            }
        }
        .onChange(of: account.isSigningOut) { _, signingOut in
            if signingOut {
                sheet = nil
                closeHistorySidebar()
                dismissKeyboard()
            }
        }
        .onChange(of: conversationID) { _, _ in
            refreshSuggestedQuestion()
            Task { await restorePersistedRunIfNeeded() }
        }
        .sheet(item: $sheet) { item in
            sheetView(item)
                .presentationBackground(AppTheme.background)
        }
        .alert("Allow AI Analysis", isPresented: $showsAIConsent) {
            Button("Not Now", role: .cancel) { }
            Button("Allow") {
                model.grantAIConsent()
                submitDraft()
            }
        } message: {
            Text("Charts are calculated on this iPhone. For this analysis, Stelyra sends your question, selected context, bounded relevant conversation memory, and calculated astrology evidence to its Runtime and DeepSeek. Raw birth fields and precise coordinates are not sent as chart data, unless you type them into your question. You can turn off AI analysis in Settings.")
        }
    }

    private var canAccessLocalData: Bool {
        guard !account.isSigningOut, let accountID = account.session?.accountID else { return false }
        return localOwnerID == accountID
    }

    private func bindLocalOwnerIfUnclaimed(to accountID: String) {
        guard localOwnerID == nil else { return }
        UserDefaults.standard.set(accountID, forKey: Self.localOwnerKey)
        localOwnerID = accountID
    }

    private func clearUnownedTestData() {
        guard localOwnerID == nil, !account.isSignedIn else { return }
        conversations.removeAll()
        assets.removeAll()
        analyses.removeAll()
        model.erasePersonalData()
    }

    private var accountAccessGate: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 38))
                .foregroundStyle(AppTheme.blue)
            Text("Stelyra")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(AppTheme.text)
            if account.isSigningOut {
                ProgressView("Signing out…")
            } else if account.isSignedIn {
                Text("This iPhone's private content belongs to another Stelyra account.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(AppTheme.muted)
                Button("Sign Out") { Task { await account.signOut() } }
                    .buttonStyle(.bordered)
            } else {
                Text("Sign in with Apple to see your private conversations and profiles on this iPhone.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(AppTheme.muted)
                SignInWithAppleButton(.signIn) { request in
                    account.configureAppleRequest(request)
                } onCompletion: { result in
                    Task { await account.completeAppleAuthorization(result) }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 48)
                .frame(maxWidth: 300)
                .disabled(account.isBusy)
                if account.isBusy {
                    ProgressView("Signing in…")
                        .tint(AppTheme.blue)
                        .accessibilityIdentifier("agent.account.signing-in")
                }
            }
            if let errorMessage = account.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            StelyraAgentLegalLinksView()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background)
    }

    private var messages: [AgentConversationMessage] {
        guard let conversationID else { return [] }
        return conversations.conversation(id: conversationID)?.messages ?? []
    }

    private var isAnalyzing: Bool {
        if runs.isWorking { return true }
        guard let conversationID else { return false }
        return conversations.activeRuntimeCheckpoint(for: conversationID) != nil
            && runs.pendingInteraction == nil
    }

    private var currentConversationTitle: String {
        guard let conversationID else { return "Stelyra" }
        let title = conversations.conversation(id: conversationID)?.title ?? "StelyraAgent"
        return title == "StelyraAgent" ? "Stelyra" : title
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(spacing: 13) {
                ZStack {
                    Circle().stroke(AppTheme.violet.opacity(0.28), lineWidth: 1).frame(width: 94, height: 94)
                    Circle().stroke(AppTheme.blue.opacity(0.18), lineWidth: 1).frame(width: 62, height: 62)
                    Circle().fill(AppTheme.violet).frame(width: 7, height: 7).offset(y: -47)
                    Circle().fill(AppTheme.blue).frame(width: 6, height: 6).offset(x: 47)
                    Image(systemName: "sparkles").foregroundStyle(AppTheme.violet)
                }
                Text("Stelyra").font(.system(size: 29, weight: .bold)).foregroundStyle(AppTheme.text)
                Text("Ask freely, start from a theme, or choose a chart. Add people from Profiles whenever your question involves someone else.")
                    .font(.subheadline).foregroundStyle(AppTheme.muted).multilineTextAlignment(.center)
                    .frame(maxWidth: 330)
            }
            .frame(maxWidth: .infinity)

            shortcutSection(title: "Themes", items: AgentThemeCatalog.homeShortcuts.map { ($0.title, $0.symbol) }) { title in
                if let theme = AgentThemeCatalog.all.first(where: { $0.title == title }) {
                    addChip(kind: .theme, value: theme.id, title: "Theme · \(theme.title)")
                    isMessageFieldFocused = true
                }
            }

            shortcutSection(title: "Charts", items: [
                ("Natal", "circle"), ("Transit", "clock.arrow.circlepath"), ("Secondary", "arrow.triangle.2.circlepath"), ("Synastry", "person.2")
            ]) { title in
                let value: String
                switch title {
                case "Natal": value = AgentCapability.natal.rawValue
                case "Transit": value = AgentCapability.transit.rawValue
                case "Secondary": value = AgentCapability.secondary.rawValue
                default: value = AgentCapability.synastry.rawValue
                }
                addChip(kind: .chart, value: value, title: "Chart · \(title)")
                isMessageFieldFocused = true
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("Try asking").font(.caption.weight(.bold)).foregroundStyle(AppTheme.text)
                HStack(spacing: 0) {
                    Button(action: submitSuggestedQuestion) {
                        Text(displayedSuggestion)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("agent.suggestion.send")

                    Button(action: shuffleSuggestedQuestion) {
                        Image(systemName: "shuffle")
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show another question")
                    .accessibilityIdentifier("agent.suggestion.shuffle")
                }
                .font(.subheadline)
                .foregroundStyle(AppTheme.text)
                .padding(.horizontal, 13)
                .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(AppTheme.line))
            }
        }
        .onAppear(perform: refreshSuggestedQuestion)
        .accessibilityIdentifier("agent.empty-state")
    }

    private var messageList: some View {
        ForEach(messages) { message in
            if message.kind == .chartReference {
                chartReference(message)
                    .accessibilityIdentifier(messageAccessibilityIdentifier(for: message))
            } else if message.kind == .userMessage {
                userBubble(message.text, kind: .userMessage) {
                    Spacer(minLength: 58)
                }
                .accessibilityIdentifier(messageAccessibilityIdentifier(for: message))
            } else if message.kind == .interactionResponse {
                userBubble(message.text, kind: .interactionResponse) {
                    Spacer(minLength: 58)
                }
                .accessibilityIdentifier(messageAccessibilityIdentifier(for: message))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Stelyra Agent")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.violet)
                    if message.kind == .systemNotice {
                        Text(message.text)
                            .font(.body)
                            .foregroundStyle(AppTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        AgentMarkdownText(markdown: message.text)
                            .accessibilityIdentifier(message.kind == .assistantMessage ? "agent.final-answer-content" : "agent.assistant-message-content")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(messageAccessibilityIdentifier(for: message))
            }
        }
    }

    @ViewBuilder
    private func userBubble(_ text: String, kind: AgentMessageKind, @ViewBuilder leading: () -> some View) -> some View {
        HStack {
            leading()
            VStack(alignment: .trailing, spacing: 5) {
                Text("You")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppTheme.blue)
                Text(text)
                    .font(.body)
                    .foregroundStyle(AppTheme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(userBubbleColor, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(AppTheme.blue.opacity(0.28), lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    private var userBubbleColor: Color {
        AppTheme.backgroundAccent
    }

    private func interactionChoiceText(interaction: AgentInteraction, result: [String: AgentJSONValue]) -> String {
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
        return interaction.kind == .planReview ? "Approved analysis plan" : "Confirmed"
    }

    private func messageAccessibilityIdentifier(for message: AgentConversationMessage) -> String {
        if message.id == messages.last?.id { return "agent.latest-message" }
        switch message.kind {
        case .userMessage:
            return "agent.user-message"
        case .interactionResponse:
            return "agent.user-response"
        case .assistantMessage:
            return "agent.final-answer"
        case .interaction:
            return "agent.interaction-message"
        case .systemNotice:
            return "agent.system-message"
        default:
            return "agent.assistant-message"
        }
    }

    private func scheduleScrollToLatest(using proxy: ScrollViewProxy, animated: Bool) {
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            if animated {
                withAnimation(.easeOut(duration: 0.22)) {
                    proxy.scrollTo(latestMessageAnchorID, anchor: .bottom)
                }
            } else {
                proxy.scrollTo(latestMessageAnchorID, anchor: .bottom)
            }
        }
    }

    private func chartReference(_ message: AgentConversationMessage) -> some View {
        let matching = message.chartAssetIDs.compactMap { id in assets.assets.first { $0.assetID == id } }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(matching.count) charts calculated").font(.headline)
                    Text("Used for this answer").font(.caption).foregroundStyle(AppTheme.muted)
                }
                Spacer()
                Text("✓ Local").font(.caption).foregroundStyle(AppTheme.mint)
            }
            if matching.count >= 5 {
                Button { sheet = .assets } label: {
                    HStack { Image(systemName: "circle.hexagongrid.fill"); Text("View all charts"); Spacer(); Image(systemName: "chevron.right") }
                }.buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(matching) { asset in
                            Button { sheet = .assets } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Image(systemName: "circle.hexagongrid")
                                    Text(displayChartKind(asset.chartKind)).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(asset.displaySubjects.joined(separator: " + ")).font(.caption).foregroundStyle(AppTheme.muted).lineLimit(1)
                                }
                                .frame(width: matching.count == 1 ? 240 : 145, alignment: .leading)
                                .padding(12)
                                .background(AppTheme.panelRaised, in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("agent.chart-reference.\(asset.chartKind)")
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(AppTheme.panel.opacity(0.72), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppTheme.line))
    }

    private var composer: some View {
        VStack(spacing: 7) {
            if !chips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(chips) { chip in
                            HStack(spacing: 6) {
                                Text(chip.title).font(.caption)
                                Button { chips.removeAll { $0.id == chip.id } } label: { Image(systemName: "xmark") }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(AppTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line))
                            .accessibilityIdentifier("agent.draft-chip.\(chip.kind.rawValue).\(chip.value)")
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }

            HStack(alignment: .bottom, spacing: 7) {
                Button {
                    dismissKeyboard()
                    sheet = .add
                } label: {
                    Image(systemName: "plus").font(.headline).frame(width: 38, height: 38)
                        .background(AppTheme.chrome, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("agent.add")

                ZStack(alignment: .leading) {
                    AgentGrowingTextView(text: $input, isFocused: $isMessageFieldFocused)
                        // The representable reports its content height. Keep the
                        // empty state at exactly one line; the internal cap only
                        // applies after the text actually wraps.
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 40, alignment: .center)
                    if input.isEmpty {
                        Text("Message Stelyra Agent")
                            .font(.body)
                            .foregroundStyle(AppTheme.muted)
                            .padding(.horizontal, 4)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 40, alignment: .center)
                .layoutPriority(1)

                Button(action: submitDraft) {
                    Image(systemName: "arrow.up").font(.headline).foregroundStyle(input.trimmed.isEmpty ? AppTheme.muted : .white)
                        .frame(width: 38, height: 38)
                        .background(input.trimmed.isEmpty ? AppTheme.panelRaised : AppTheme.blue, in: Circle())
                }
                .disabled(input.trimmed.isEmpty || isAnalyzing || runs.pendingInteraction != nil)
                .accessibilityIdentifier("agent.send")
            }
            .frame(maxWidth: .infinity, alignment: .bottom)
            .padding(7)
            .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(AppTheme.line))
        }
        .padding(.horizontal, 10)
        .padding(.top, 7)
        .padding(.bottom, 4)
        .background(AppTheme.chrome, ignoresSafeAreaEdges: .bottom)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func sheetView(_ item: Sheet) -> some View {
        switch item {
        case .add:
            AgentAddMenuView { destination in
                selectedDestination(destination)
            }
            .presentationDetents([.height(294)])
            .presentationDragIndicator(.visible)
        case .more:
            AgentMoreMenuView(
                name: model.primaryProfileConfigured ? model.profile.name : nil,
                peopleCount: model.savedPeople.count + (model.primaryProfileConfigured ? 1 : 0),
                email: account.session?.email,
                isSignedIn: account.isSignedIn,
                credits: account.credits
            ) { destination in selectedDestination(destination) }
        case .assets:
            AgentAssetsView(store: assets, conversationID: conversationID, language: model.language)
        case .themes:
            NavigationStack {
                List(AgentThemeCatalog.all) { theme in
                    Button { addChip(kind: .theme, value: theme.id, title: "Theme · \(theme.title)"); sheet = nil; isMessageFieldFocused = true } label: {
                        Label(theme.title, systemImage: theme.symbol)
                    }
                    .accessibilityIdentifier("agent.theme.\(theme.id)")
                }.navigationTitle("Themes")
            }
        case .charts:
            NavigationStack {
                List {
                    Section("You") { ForEach(AgentCapability.allSupported.filter { !$0.isRelationship && !$0.isAdvanced }) { chartChoice($0) } }
                    Section("Bonds") { ForEach(AgentCapability.allSupported.filter { $0.isRelationship && !$0.isAdvanced }) { chartChoice($0) } }
                    Section("Advanced") { ForEach(AgentCapability.allSupported.filter(\.isAdvanced)) { chartChoice($0) } }
                }.navigationTitle("Charts")
            }
        case .profiles:
            StelyraAgentProfilesView(model: model) { person in
                if let person { addChip(kind: .person, value: person.id.uuidString, title: "Person · \(person.profile.name)") }
                else { addChip(kind: .person, value: "primary", title: "Person · You") }
                isMessageFieldFocused = true
            }
        case .profile:
            StelyraAgentProfileView(model: model)
        case .account:
            StelyraAgentAccountView(
                account: account,
                storeKit: storeKit,
                revenueCat: revenueCat,
                openCredits: { sheet = .credits },
                canSignOut: !runs.isWorking
                    && runs.pendingInteraction == nil
                    && !storeKit.hasPendingPurchase
                    && !conversations.conversations.contains(where: { conversations.activeRuntimeCheckpoint(for: $0.id) != nil }),
                onResetLocalData: clearLocalUserData,
                onDeleteLocalData: clearLocalUserData
            )
        case .credits:
            AgentCreditsSummaryView(account: account, revenueCat: revenueCat) { selectedDestination(.account) }
        case .settings:
            StelyraAgentSettingsView(model: model, availableModels: availableModels, selectedModelID: $selectedModelID)
        case .privacy:
            StelyraAgentInfoView(title: "Privacy", symbol: "hand.raised", paragraphs: [
                "Profiles, conversations, chart assets and long-term memory stay on this iPhone by default.",
                "Only the active question and the astrology evidence required for an AI analysis are sent through the Stelyra Agent Runtime."
            ], showsLegalLinks: true)
        case .legal:
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(AppTheme.violet)
                        Text("Stelyra Agent provides astrology-based interpretation for reflection and entertainment. It is not medical, legal or financial advice.")
                            .foregroundStyle(AppTheme.text)
                        StelyraAgentLegalLinksView()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .background(ScreenBackground())
                .navigationTitle("Legal")
            }
        case .support:
            StelyraAgentInfoView(title: "Support", symbol: "questionmark.circle", paragraphs: [
                "If an analysis or purchase fails, keep the conversation and transaction available and contact support with the time of the issue.",
                "Stelyra Agent does not need access to your full conversation history for support."
            ], supportEmail: "Stelyra-Astro@proton.me")
        }
    }

    private func shortcutSection(title: String, items: [(String, String)], action: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).font(.caption.weight(.bold)).foregroundStyle(AppTheme.text)
                Spacer()
                Button("See all") { sheet = title == "Themes" ? .themes : .charts }.font(.caption)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.0) { item in
                        Button { action(item.0) } label: {
                            Text(item.0)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.text)
                                .padding(.horizontal, 11).padding(.vertical, 8)
                                .background(AppTheme.panel, in: Capsule())
                                .overlay(Capsule().stroke(AppTheme.line))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var suggestionCandidates: [String] {
        AgentSuggestionPicker.defaultQuestions(savedPersonName: model.savedPeople.first?.profile.name)
    }

    private func refreshSuggestedQuestion() {
        displayedSuggestion = suggestionCandidates.randomElement() ?? ""
    }

    private func shuffleSuggestedQuestion() {
        displayedSuggestion = AgentSuggestionPicker.alternatives(to: displayedSuggestion, in: suggestionCandidates)
            .randomElement() ?? displayedSuggestion
    }

    private func submitSuggestedQuestion() {
        guard !displayedSuggestion.isEmpty else { return }
        selectSuggestion(displayedSuggestion)
        submitDraft()
    }

    private func addChip(kind: AgentDraftContextKind, value: String, title: String) {
        guard !chips.contains(where: { $0.kind == kind && $0.value == value }) else { return }
        chips.append(.init(kind: kind, value: value, title: localizedDraftChipTitle(kind: kind, value: value, fallback: title)))
    }

    private func localizedDraftChipTitle(kind: AgentDraftContextKind, value: String, fallback: String) -> String {
        guard model.language == .simplifiedChinese else { return fallback }
        switch kind {
        case .chart:
            let titles: [String: String] = [
                AgentCapability.natal.rawValue: "本命盘",
                AgentCapability.transit.rawValue: "行运盘",
                AgentCapability.secondary.rawValue: "次限盘",
                AgentCapability.tertiary.rawValue: "三限盘",
                AgentCapability.solarArc.rawValue: "太阳弧",
                AgentCapability.solarReturn.rawValue: "太阳回归",
                AgentCapability.lunarReturn.rawValue: "月亮回归",
                AgentCapability.currentSky.rawValue: "当前天空",
                AgentCapability.relocation.rawValue: "迁移盘",
                AgentCapability.harmonic12.rawValue: "第十二谐波盘",
                AgentCapability.harmonic13.rawValue: "第十三谐波盘",
                AgentCapability.synastry.rawValue: "比较盘",
                AgentCapability.composite.rawValue: "组合盘",
                AgentCapability.compositeTransit.rawValue: "关系行运盘",
            ]
            return "星盘 · \(titles[value] ?? value)"
        case .theme:
            let titles: [String: String] = [
                "love": "爱情与关系",
                "career": "事业与目标",
                "money": "金钱与成长",
                "family": "家庭与居所",
                "self": "自我与身心",
                "creativity": "创造力与表达",
                "learning": "学习与探索",
                "direction": "人生方向",
            ]
            return "主题 · \(titles[value] ?? fallback.replacingOccurrences(of: "Theme · ", with: ""))"
        case .person:
            return fallback.replacingOccurrences(of: "Person · ", with: "对象 · ")
        case .asset:
            return fallback.replacingOccurrences(of: "Asset · ", with: "图表资产 · ")
        }
    }

    private func selectSuggestion(_ suggestion: String) {
        input = suggestion
        guard let person = model.savedPeople.first,
              !person.profile.name.trimmed.isEmpty,
              suggestion.localizedCaseInsensitiveContains("relationship with \(person.profile.name)")
        else { return }
        addChip(kind: .person, value: person.id.uuidString, title: "Person · \(person.profile.name)")
    }

    private func submitDraft() {
        let question = input.trimmed
        guard !question.isEmpty else { return }
        guard canAccessLocalData else { return }
        guard account.isSignedIn else {
            dismissKeyboard()
            sheet = .account
            return
        }
        ensureConversation()
        guard let conversationID else { return }
        guard model.aiConsentGranted else {
            dismissKeyboard()
            showsAIConsent = true
            return
        }

        let submittedChips = chips
        input = ""
        chips = []
        dismissKeyboard()
        Task {
            do {
                try await account.ensureFreshSession()
                await runs.send(
                    question: question,
                    chips: submittedChips,
                    conversationID: conversationID,
                    localContext: AgentLocalContextSnapshot.from(model: model),
                    clientVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1",
                    modelID: selectedModelID,
                    aiDataConsent: model.aiConsentGranted,
                    language: model.language,
                    replyLanguageCode: "en",
                    chartAssets: assets.assets(for: conversationID)
                )
                await account.refreshCredits()
            } catch {
                conversations.append(.init(kind: .systemNotice, text: error.localizedDescription), to: conversationID)
            }
        }
    }

    private func dismissKeyboard() {
        isMessageFieldFocused = false
    }

    private func selectedDestination(_ destination: Sheet) {
        guard sheet != nil else {
            sheet = destination
            return
        }
        sheet = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 120_000_000)
            sheet = destination
        }
    }

    private func selectConversation(_ id: UUID) {
        conversationID = id
        closeHistorySidebar()
    }

    private func createNewConversation() {
        conversationID = conversations.createConversation().id
        closeHistorySidebar()
    }

    private func beginRenameConversation() {
        guard let conversationID, let conversation = conversations.conversation(id: conversationID) else { return }
        proposedConversationTitle = conversation.title == "StelyraAgent" ? "" : conversation.title
        isRenamingConversation = true
    }

    private func saveConversationTitle() {
        guard let conversationID else { return }
        let title = proposedConversationTitle.trimmed
        guard !title.isEmpty else { return }
        conversations.renameConversation(title, for: conversationID)
    }

    private func clearConversations(_ ids: Set<UUID>) {
        guard canClearConversations(ids) else { return }
        let existingIDs = Set(conversations.conversations.map(\.id))
        let validIDs = ids.intersection(existingIDs)
        guard !validIDs.isEmpty else { return }
        if validIDs == existingIDs {
            conversations.removeAll()
            assets.removeAll()
            analyses.removeAll()
        } else {
            for id in validIDs {
                conversations.deleteConversation(id: id)
                assets.removeConversationAssets(id)
                analyses.removeConversationAnalyses(id)
            }
        }
        if let conversationID, validIDs.contains(conversationID) {
            self.conversationID = nil
            chips = []
            input = ""
            dismissKeyboard()
        }
    }

    private func canClearConversations(_ ids: Set<UUID>) -> Bool {
        if runs.isWorking, let activeID = runs.activeConversationID, ids.contains(activeID) { return false }
        return ids.allSatisfy { conversations.activeRuntimeCheckpoint(for: $0) == nil }
    }

    private func prepareToClearConversations(_ ids: Set<UUID>) async -> Bool {
        guard !ids.isEmpty else { return true }
        if runs.isWorking, let activeID = runs.activeConversationID, ids.contains(activeID) { return false }
        for id in ids where conversations.activeRuntimeCheckpoint(for: id) != nil {
            guard account.isSignedIn else { return false }
            do {
                let settled = try await runs.reconcileTerminalCheckpoint(
                    conversationID: id,
                    localContext: AgentLocalContextSnapshot.from(model: model),
                    language: model.language
                )
                guard settled else { return false }
            } catch {
                return false
            }
        }
        return canClearConversations(ids)
    }

    private func openHistorySidebar() {
        dismissKeyboard()
        withAnimation(.easeInOut(duration: 0.24)) { isHistorySidebarOpen = true }
    }

    private func closeHistorySidebar() {
        withAnimation(.easeInOut(duration: 0.24)) { isHistorySidebarOpen = false }
    }

    private func loadModels() async {
        do {
            let models = try await runs.availableModels()
            availableModels = models
            if selectedModelID == nil || !models.contains(where: { $0.id == selectedModelID }) { selectedModelID = models.first?.id }
        } catch {
            availableModels = []
            selectedModelID = nil
        }
    }

    private func restorePersistedRunIfNeeded() async {
        guard account.isSignedIn, let conversationID else { return }
        try? await account.ensureFreshSession()
        guard account.isSignedIn else { return }
        await runs.resumePersistedRun(
            conversationID: conversationID,
            localContext: AgentLocalContextSnapshot.from(model: model),
            language: model.language
        )
    }

    private func clearLocalUserData() {
        conversations.removeAll()
        assets.removeAll()
        analyses.removeAll()
        model.erasePersonalData()
        if let accountID = account.session?.accountID {
            UserDefaults.standard.set(accountID, forKey: Self.localOwnerKey)
            localOwnerID = accountID
        } else {
            UserDefaults.standard.removeObject(forKey: Self.localOwnerKey)
            localOwnerID = nil
        }
        ensureConversation(replace: true)
    }

    private func ensureConversation(replace: Bool = false) {
        guard canAccessLocalData else { return }
        if replace { conversationID = nil }
        if conversationID == nil { conversationID = conversations.createConversation().id }
#if DEBUG
        if shouldPrepareUITestSeed {
            conversations.prepareUITestSeedConversationIfNeeded()
        }
#endif
    }

#if DEBUG
    private var shouldPrepareUITestSeed: Bool {
        ProcessInfo.processInfo.arguments.contains(AgentConversationStore.uiTestSeedArgument)
            || ProcessInfo.processInfo.environment[AgentConversationStore.uiTestSeedEnvironment] == "1"
    }
#endif

    @ViewBuilder
    private func chartChoice(_ capability: AgentCapability) -> some View {
        Button {
            addChip(kind: .chart, value: capability.rawValue, title: "Chart · \(capability.displayTitle)")
            sheet = nil
            isMessageFieldFocused = true
        } label: {
            HStack {
                Text(capability.displayTitle)
                Spacer()
                if capability.isAdvanced { Text("Advanced").font(.caption2).foregroundStyle(.secondary) }
            }
        }
        .accessibilityIdentifier("agent.chart.\(capability.rawValue)")
    }

    private func displayChartKind(_ raw: String) -> String {
        AgentCapability(rawValue: raw)?.displayTitle ?? raw
    }
}

private struct AgentGrowingTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool

    private let minHeight: CGFloat = 40
    private let maxHeight: CGFloat = 160

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.font = UIFont.preferredFont(forTextStyle: .body)
        view.textColor = .label
        view.tintColor = .label
        view.textContainerInset = UIEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.maximumNumberOfLines = 50
        view.textContainer.lineBreakMode = .byWordWrapping
        view.returnKeyType = .default
        view.isScrollEnabled = false
        view.clipsToBounds = true
        view.accessibilityIdentifier = "agent.composer"
        view.accessibilityLabel = "Message Stelyra Agent"
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        if uiView.text != text {
            uiView.text = text
        }
        uiView.isScrollEnabled = measuredHeight(of: uiView) > maxHeight
        uiView.invalidateIntrinsicContentSize()

        if isFocused, !uiView.isFirstResponder {
            uiView.becomeFirstResponder()
        } else if !isFocused, uiView.isFirstResponder {
            uiView.resignFirstResponder()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else {
            return CGSize(width: proposal.width ?? 0, height: minHeight)
        }
        if text.isEmpty {
            return CGSize(width: width, height: minHeight)
        }
        let fittedHeight = measuredHeight(of: uiView, width: width)
        return CGSize(width: width, height: min(max(fittedHeight, minHeight), maxHeight))
    }

    private func measuredHeight(of view: UITextView, width: CGFloat? = nil) -> CGFloat {
        if view.text.isEmpty { return minHeight }
        let measurementWidth = width ?? view.bounds.width
        guard measurementWidth > 0 else { return minHeight }
        return view.sizeThatFits(CGSize(width: measurementWidth, height: .greatestFiniteMagnitude)).height
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: AgentGrowingTextView

        init(_ parent: AgentGrowingTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.isFocused = false
        }
    }
}

private struct AgentTopBar: View {
    let title: String
    let subtitle: String
    let credits: Int?
    let renameConversation: () -> Void
    let openCredits: () -> Void
    let showConversationHistory: () -> Void
    let showMoreMenu: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: showConversationHistory) {
                Image(systemName: "line.3.horizontal")
                    .frame(width: 36, height: 36)
                    .background(AppTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open history")
            .accessibilityIdentifier("agent.history")

            Button(action: renameConversation) {
                VStack(spacing: 2) {
                    Text(title).font(.subheadline.weight(.bold)).lineLimit(1)
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(AppTheme.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rename conversation")

            Button(action: openCredits) { creditPill }
                .buttonStyle(.plain)
            Button(action: showMoreMenu) {
                Image(systemName: "ellipsis").frame(width: 36, height: 36)
                    .background(AppTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).accessibilityIdentifier("agent.more")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(AppTheme.chrome, ignoresSafeAreaEdges: .top)
        .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.line.opacity(0.55)).frame(height: 0.5) }
    }

    private var creditPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkle").font(.caption).foregroundStyle(AppTheme.amber)
            Text(credits.map(String.init) ?? "—").font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 9)
        .frame(height: 34)
        .background(AppTheme.panel, in: Capsule())
        .overlay(Capsule().stroke(AppTheme.line))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("agent.credits")
    }
}

private struct AgentAddMenuView: View {
    let select: (StelyraAgentChatView.Sheet) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add to this conversation").font(.subheadline.bold())
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tile("Charts", "Choose a specific chart", "circle.hexagongrid", .charts)
                tile("Themes", "Start from a life theme", "sparkles", .themes)
                tile("Assets", "Use charts from this chat", "rectangle.stack", .assets)
                tile("Profiles", "You and saved people", "person.2", .profiles)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 34)
        .padding(.bottom, 14)
    }

    private func tile(_ title: String, _ subtitle: String, _ icon: String, _ destination: StelyraAgentChatView.Sheet) -> some View {
        Button { select(destination) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.subheadline.bold())
                Text(subtitle).font(.caption2).foregroundStyle(AppTheme.muted).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .padding(12)
            .background(AppTheme.panelRaised, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(AppTheme.line))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("agent.add.\(destination.rawValue)")
    }
}

private struct AgentMoreMenuHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct AgentMoreMenuView: View {
    let name: String?
    let peopleCount: Int
    let email: String?
    let isSignedIn: Bool
    let credits: Int?
    let select: (StelyraAgentChatView.Sheet) -> Void
    @State private var measuredHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            row("Me", name?.isEmpty == false ? name : nil, "person.crop.circle", .profile)
            row("Profiles", "\(peopleCount) \(peopleCount == 1 ? "person" : "people")", "person.2", .profiles)
            row("Account", email ?? (isSignedIn ? "Apple ID" : "Not signed in"), "person.badge.key", .account)
            row("Credits", credits.map { "\($0) remaining" }, "sparkle", .credits)
            Divider().padding(.vertical, 5)
            row("Settings", nil, "gearshape", .settings)
            row("Privacy", nil, "hand.raised", .privacy)
            row("Legal", nil, "doc.text", .legal)
            row("Support", nil, "questionmark.circle", .support)
        }
        .padding(.horizontal, 12)
        .padding(.top, 34)
        .padding(.bottom, 10)
        .accessibilityIdentifier("agent.more.menu")
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: AgentMoreMenuHeightPreferenceKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(AgentMoreMenuHeightPreferenceKey.self) { height in
            guard height > 0 else { return }
            measuredHeight = height
        }
        .presentationDetents([.height(measuredHeight > 0 ? measuredHeight : 390)])
        .presentationDragIndicator(.visible)
    }

    private func row(_ title: String, _ meta: String?, _ icon: String, _ destination: StelyraAgentChatView.Sheet) -> some View {
        Button { select(destination) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 26).foregroundStyle(AppTheme.muted)
                Text(title).font(.body).foregroundStyle(AppTheme.text)
                Spacer()
                if let meta { Text(meta).font(.footnote).foregroundStyle(AppTheme.muted).lineLimit(1).truncationMode(.middle) }
            }
            .frame(minHeight: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("agent.more.\(destination.rawValue)")
    }
}

private struct AgentConversationHistoryView: View {
    @ObservedObject var store: AgentConversationStore
    @ObservedObject var analyses: AgentAnalysisAssetStore
    let selectedID: UUID?
    let selectConversation: (UUID) -> Void
    let createNewConversation: () -> Void
    let clearConversations: (Set<UUID>) -> Void
    let prepareClear: (Set<UUID>) async -> Bool

    @State private var isSelecting = false
    @State private var selectedConversationIDs: Set<UUID> = []
    @State private var pendingClearIDs: Set<UUID> = []
    @State private var pendingClearWasSelecting = false
    @State private var showsClearConfirmation = false
    @State private var showsBusyNotice = false

    private var visibleConversations: [AgentConversation] {
        store.conversations.filter { $0.messages.contains(where: { $0.kind == .userMessage }) }
    }

    private var clearTargetIDs: Set<UUID> {
        isSelecting ? selectedConversationIDs : Set(visibleConversations.map(\.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("History")
                .font(.headline)
                .foregroundStyle(AppTheme.text)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 4) {
                    Button(action: createNewConversation) {
                        Label("New conversation", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("agent.history.new")

                    HStack(spacing: 12) {
                        Button(isSelecting ? "Done" : "Select") {
                            isSelecting.toggle()
                            selectedConversationIDs.removeAll()
                        }
                        .accessibilityIdentifier("agent.history.select")
                        Spacer()
                        Button("Clear", role: .destructive) {
                            let targetIDs = clearTargetIDs
                            let wasSelecting = isSelecting
                            Task {
                                if await prepareClear(targetIDs) {
                                    pendingClearIDs = targetIDs
                                    pendingClearWasSelecting = wasSelecting
                                    showsClearConfirmation = true
                                }
                                else { showsBusyNotice = true }
                            }
                        }
                        .disabled(isSelecting && selectedConversationIDs.isEmpty)
                        .accessibilityIdentifier("agent.history.clear")
                        .alert("Analysis not settled", isPresented: $showsBusyNotice) {
                            Button("OK", role: .cancel) { }
                        } message: {
                            Text("A saved analysis still needs to be verified or finished. Sign in and open that conversation to resume it, then try Clear again.")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 42)

                    ForEach(visibleConversations) { conversation in
                        Button {
                            if isSelecting {
                                if !selectedConversationIDs.insert(conversation.id).inserted {
                                    selectedConversationIDs.remove(conversation.id)
                                }
                            } else {
                                selectConversation(conversation.id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                if isSelecting {
                                    Image(systemName: selectedConversationIDs.contains(conversation.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(AppTheme.violet)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(conversation.title == "StelyraAgent" ? "New astrology conversation" : conversation.title)
                                        .foregroundStyle(AppTheme.text).lineLimit(1)
                                    HStack(spacing: 7) {
                                        Text(conversation.updatedAt, style: .relative)
                                        Text("·")
                                        Text(creditHistoryLabel(for: conversation))
                                            .foregroundStyle(AppTheme.violet)
                                            .accessibilityIdentifier("agent.history.credits")
                                    }
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.muted)
                                }
                                Spacer(minLength: 0)
                                if !isSelecting && conversation.id == selectedID {
                                    Image(systemName: "checkmark").foregroundStyle(AppTheme.violet)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("agent.history.conversation")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppTheme.sidebar.ignoresSafeArea())
        .accessibilityIdentifier("agent.sidebar")
        .alert(pendingClearWasSelecting ? "Clear selected conversations?" : "Clear all conversations?", isPresented: $showsClearConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clear", role: .destructive) {
                clearConversations(pendingClearIDs)
                pendingClearIDs.removeAll()
                selectedConversationIDs.removeAll()
                isSelecting = false
            }
        } message: {
            Text(pendingClearWasSelecting ? "The selected conversations and their chart and analysis assets will be removed from this iPhone." : "All conversations and their chart and analysis assets will be removed from this iPhone.")
        }
    }

    private func creditHistoryLabel(for conversation: AgentConversation) -> String {
        let spent = AgentCreditHistory.creditsSpent(in: conversation, analyses: analyses.analyses)
        return "\(spent) Credit\(spent == 1 ? "" : "s")"
    }
}

private struct AgentInteractionView: View {
    let interaction: AgentInteraction
    let language: AppLanguage
    let onSubmit: ([String: AgentJSONValue]) -> Void
    let onDecline: () -> Void
    @State private var selectedOption: String?
    @State private var fieldValues: [String: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(interaction.kind == .planReview ? (language == .simplifiedChinese ? "分析计划" : "Analysis") : (language == .simplifiedChinese ? "Stelyra Agent 需要一个选择" : "Stelyra Agent needs one choice"))
                .font(.caption.weight(.bold)).foregroundStyle(AppTheme.violet)
            Text(interaction.prompt).font(.headline).foregroundStyle(AppTheme.text)
            ForEach(Array(interaction.options.enumerated()), id: \.element) { index, option in
                Button { selectedOption = option } label: {
                    HStack { Image(systemName: selectedOption == option ? "checkmark.circle.fill" : "circle"); Text(option); Spacer() }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("agent.interaction.option.\(index)")
            }
            ForEach(interaction.fields) { field in
                VStack(alignment: .leading, spacing: 6) {
                    Text(field.label).font(.caption).foregroundStyle(AppTheme.muted)
                    if field.options.isEmpty {
                        TextField(field.label, text: Binding(get: { fieldValues[field.id, default: ""] }, set: { fieldValues[field.id] = $0 }))
                            .textFieldStyle(.roundedBorder)
                    } else {
                        Picker(field.label, selection: Binding(get: { fieldValues[field.id, default: field.options.first ?? ""] }, set: { fieldValues[field.id] = $0 })) {
                            ForEach(field.options, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
            }
            HStack {
                Button(interaction.kind == .planReview ? (language == .simplifiedChinese ? "取消" : "Cancel") : (language == .simplifiedChinese ? "按最佳判断" : "Use best judgment"), action: onDecline)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("agent.interaction.decline")
                Spacer()
                Button(interaction.kind == .planReview ? (language == .simplifiedChinese ? "开始分析" : "Analyze") : (language == .simplifiedChinese ? "继续" : "Continue")) {
                    var result: [String: AgentJSONValue] = ["approved": .bool(true)]
                    if let selectedOption { result["selection"] = .string(selectedOption) }
                    if !fieldValues.isEmpty { result["fields"] = .object(fieldValues.mapValues(AgentJSONValue.string)) }
                    onSubmit(result)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isSubmittable)
                .accessibilityIdentifier("agent.interaction.continue")
            }
        }
        .padding(16)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityIdentifier("agent.interaction")
        .onAppear {
            selectedOption = nil
            fieldValues = [:]
        }
    }

    private var isSubmittable: Bool {
        if !interaction.options.isEmpty && interaction.kind != .planReview && selectedOption == nil { return false }
        return interaction.fields
            .filter(\.required)
            .allSatisfy { !(fieldValues[$0.id] ?? "").trimmed.isEmpty }
    }
}
