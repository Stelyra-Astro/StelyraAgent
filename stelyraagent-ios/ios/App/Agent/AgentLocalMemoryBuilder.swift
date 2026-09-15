import Foundation

struct AgentLocalMemorySnapshot: Codable, Equatable, Sendable {
    let conversationGoal: String?
    let chartAssetRefs: [String]
    let previousConclusions: [String]
    let analysisRefs: [String]
    let conversationHistory: [AgentConversationHistoryEntry]
    let recentChartContext: [AgentRecentChartContext]
}

struct AgentConversationHistoryEntry: Codable, Equatable, Sendable {
    let role: String
    let kind: String
    let text: String
}

struct AgentRecentChartContext: Codable, Equatable, Sendable {
    let chartKind: String
    let subjects: [String]
    let timeSummary: String?
    let resolution: String?
}

enum AgentLocalMemoryBuilder {
    private static let maxHistoryEntries = 20
    private static let maxHistoryTextLength = 600

    static func build(
        conversation: AgentConversation?,
        analyses: [AgentAnalysisAsset],
        chartAssets: [ConversationChartAsset] = []
    ) -> AgentLocalMemorySnapshot? {
        guard let conversation else { return nil }

        let goal: String?
        if conversation.title != "StelyraAgent", !conversation.title.trimmed.isEmpty {
            goal = String(conversation.title.prefix(240))
        } else if let firstUser = conversation.messages.first(where: { $0.kind == .userMessage })?.text,
                  !firstUser.trimmed.isEmpty {
            goal = String(firstUser.prefix(240))
        } else {
            goal = nil
        }

        let recentAnalyses = Array(analyses.prefix(3))
        let previousConclusions = recentAnalyses.map { boundedText($0.finalAnswer) }
        let analysisRefs = analyses.prefix(6).map { $0.analysisID.uuidString }
        let chartRefs = conversation.chartAssetRefs.suffix(12).map(\.uuidString)
        let history = conversation.messages
            .suffix(maxHistoryEntries)
            .map { message in
                AgentConversationHistoryEntry(
                    role: role(for: message.kind),
                    kind: message.kind.rawValue,
                    text: boundedText(message.text)
                )
            }
            .filter { !$0.text.isEmpty }
        let recentChartContext = chartAssets
            .filter { $0.conversationID == conversation.id }
            .prefix(6)
            .map {
                AgentRecentChartContext(
                    chartKind: $0.chartKind,
                    subjects: Array($0.subjectRefs.prefix(4)),
                    timeSummary: $0.timeSummary,
                    resolution: $0.resolution
                )
            }

        guard goal != nil || !chartRefs.isEmpty || !previousConclusions.isEmpty || !analysisRefs.isEmpty
                || !history.isEmpty || !recentChartContext.isEmpty else {
            return nil
        }

        return AgentLocalMemorySnapshot(
            conversationGoal: goal,
            chartAssetRefs: chartRefs,
            previousConclusions: previousConclusions,
            analysisRefs: analysisRefs,
            conversationHistory: history,
            recentChartContext: recentChartContext
        )
    }

    private static func role(for kind: AgentMessageKind) -> String {
        switch kind {
        case .userMessage, .interactionResponse:
            return "user"
        case .assistantMessage, .interaction:
            return "assistant"
        case .chartReference, .systemNotice:
            return "system"
        }
    }

    private static func boundedText(_ text: String) -> String {
        let trimmed = text.trimmed
        guard trimmed.count > maxHistoryTextLength else { return trimmed }

        let headLength = (maxHistoryTextLength - 1) / 2
        let tailLength = maxHistoryTextLength - 1 - headLength
        return "\(trimmed.prefix(headLength))…\(trimmed.suffix(tailLength))"
    }
}
