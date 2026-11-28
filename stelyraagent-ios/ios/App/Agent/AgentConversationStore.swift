import Combine
import Foundation

@MainActor
final class AgentConversationStore: ObservableObject {
    @Published private(set) var conversations: [AgentConversation] = []

#if DEBUG
    static let uiTestSeedArgument = "-stelyra-ui-test-seeded-conversation"
    static let uiTestSeedEnvironment = "STELYRA_UI_TEST_SEEDED_CONVERSATION"
    private static let uiTestSeedTitle = "UI Test seeded conversation"
#endif

    private let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.directory = base.appendingPathComponent("StelyraAgent/Conversations", isDirectory: true)
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        reload()
    }

    func conversation(id: UUID) -> AgentConversation? {
        conversations.first { $0.id == id }
    }

    @discardableResult
    func createConversation() -> AgentConversation {
        conversations.removeAll { $0.messages.isEmpty && $0.runtimeMetadata["active_run_id"] == nil }
        let value = AgentConversation.new()
        conversations.insert(value, at: 0)
        return value
    }

    func upsert(_ conversation: AgentConversation) {
        var value = conversation
        value.updatedAt = Date()
        conversations.removeAll { $0.id == value.id }
        conversations.append(value)
        conversations.sort { $0.updatedAt > $1.updatedAt }
        let file = directory.appendingPathComponent(value.id.uuidString + ".json")
        if value.messages.contains(where: { $0.kind == .userMessage }) || value.runtimeMetadata["active_run_id"] != nil {
            persist(value)
        } else {
            try? FileManager.default.removeItem(at: file)
        }
    }

    func append(_ message: AgentConversationMessage, to conversationID: UUID) {
        guard var conversation = conversation(id: conversationID) else { return }
        conversation.messages.append(message)
        conversation.updatedAt = message.createdAt
        for assetID in message.chartAssetIDs where !conversation.chartAssetRefs.contains(assetID) {
            conversation.chartAssetRefs.append(assetID)
        }
        upsert(conversation)
    }

    func setTitle(_ title: String, for conversationID: UUID) {
        guard var conversation = conversation(id: conversationID) else { return }
        conversation.title = String(title.prefix(80))
        upsert(conversation)
    }

    func renameConversation(_ title: String, for conversationID: UUID) {
        guard var conversation = conversation(id: conversationID) else { return }
        conversation.title = String(title.prefix(80))
        conversation.runtimeMetadata["user_renamed_title"] = "true"
        upsert(conversation)
    }

    func hasUserRenamedTitle(for conversationID: UUID) -> Bool {
        conversation(id: conversationID)?.runtimeMetadata["user_renamed_title"] == "true"
    }

    func setFallbackTitle(from question: String, for conversationID: UUID) {
        guard let current = conversation(id: conversationID), current.title == "StelyraAgent" else { return }
        let words = question
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(7)
            .map(String.init)
        let title = words.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        setTitle(String(title.prefix(64)), for: conversationID)
    }

    func addAnalysisRef(_ analysisID: UUID, to conversationID: UUID) {
        guard var conversation = conversation(id: conversationID) else { return }
        if !conversation.analysisRefs.contains(analysisID) { conversation.analysisRefs.append(analysisID) }
        upsert(conversation)
    }

    func setActiveRuntimeCheckpoint(
        runID: String,
        question: String,
        chartAssetIDs: [UUID],
        locations: [String: ChartLocationSelection] = [:],
        for conversationID: UUID
    ) {
        guard var conversation = conversation(id: conversationID) else { return }
        conversation.runtimeMetadata["active_run_id"] = runID
        conversation.runtimeMetadata["active_run_question"] = question
        conversation.runtimeMetadata["active_run_chart_asset_ids"] = chartAssetIDs.map(\.uuidString).joined(separator: ",")
        if let data = try? encoder.encode(locations), let value = String(data: data, encoding: .utf8) {
            conversation.runtimeMetadata["active_run_locations"] = value
        } else {
            conversation.runtimeMetadata.removeValue(forKey: "active_run_locations")
        }
        upsert(conversation)
    }

    func activeRuntimeCheckpoint(for conversationID: UUID) -> AgentPersistedRuntimeCheckpoint? {
        guard let conversation = conversation(id: conversationID),
              let runID = conversation.runtimeMetadata["active_run_id"], !runID.isEmpty,
              let question = conversation.runtimeMetadata["active_run_question"], !question.isEmpty else { return nil }
        let chartAssetIDs = conversation.runtimeMetadata["active_run_chart_asset_ids"]
            .map { raw in raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } } ?? []
        let locations: [String: ChartLocationSelection] = conversation.runtimeMetadata["active_run_locations"]
            .flatMap { raw in
                guard let data = raw.data(using: .utf8) else { return nil }
                return try? decoder.decode([String: ChartLocationSelection].self, from: data)
            } ?? [:]
        return AgentPersistedRuntimeCheckpoint(
            runID: runID,
            question: question,
            chartAssetIDs: chartAssetIDs,
            locations: locations
        )
    }

    func clearActiveRuntimeCheckpoint(for conversationID: UUID) {
        guard var conversation = conversation(id: conversationID) else { return }
        conversation.runtimeMetadata.removeValue(forKey: "active_run_id")
        conversation.runtimeMetadata.removeValue(forKey: "active_run_question")
        conversation.runtimeMetadata.removeValue(forKey: "active_run_chart_asset_ids")
        conversation.runtimeMetadata.removeValue(forKey: "active_run_locations")
        upsert(conversation)
    }

    func deleteConversation(id: UUID) {
        conversations.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(id.uuidString + ".json"))
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        conversations = []
    }

#if DEBUG
    func prepareUITestSeedConversationIfNeeded() {
        if let existing = conversations.first(where: { $0.title == Self.uiTestSeedTitle }) {
            var refreshed = existing
            refreshed.updatedAt = Date(timeIntervalSinceNow: 120)
            conversations.removeAll { $0.id == refreshed.id }
            conversations.insert(refreshed, at: 0)
            persist(refreshed)
            return
        }

        let anchor = Date(timeIntervalSinceNow: 120)
        var value = AgentConversation.new(now: anchor)
        value.title = Self.uiTestSeedTitle
        value.messages = [
            AgentConversationMessage(kind: .userMessage, text: "UI Test round one question", createdAt: anchor.addingTimeInterval(-5)),
            AgentConversationMessage(
                kind: .assistantMessage,
                text: "UI Test round one answer. " + String(repeating: "Grounded local evidence remains attached to this conversation. ", count: 8),
                createdAt: anchor.addingTimeInterval(-4)
            ),
            AgentConversationMessage(kind: .userMessage, text: "UI Test round two question", createdAt: anchor.addingTimeInterval(-3)),
            AgentConversationMessage(
                kind: .assistantMessage,
                text: "UI Test round two answer. " + String(repeating: "The next round should preserve the earlier context on this device. ", count: 8),
                createdAt: anchor.addingTimeInterval(-2)
            ),
            AgentConversationMessage(kind: .userMessage, text: "UI Test round three question", createdAt: anchor.addingTimeInterval(-1)),
            AgentConversationMessage(kind: .assistantMessage, text: "UI Test round three answer", createdAt: anchor)
        ]
        value.updatedAt = anchor
        conversations.insert(value, at: 0)
        persist(value)
    }
#endif

    private func reload() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        conversations = files.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            guard let conversation = try? decoder.decode(AgentConversation.self, from: data) else { return nil }
            guard conversation.messages.contains(where: { $0.kind == .userMessage })
                || conversation.runtimeMetadata["active_run_id"] != nil else {
                return nil
            }
            return conversation
        }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func persist(_ conversation: AgentConversation) {
        guard let data = try? encoder.encode(conversation) else { return }
        try? data.write(to: directory.appendingPathComponent(conversation.id.uuidString + ".json"), options: [.atomic])
    }
}
