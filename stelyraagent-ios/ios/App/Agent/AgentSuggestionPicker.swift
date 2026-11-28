import Foundation

enum AgentSuggestionPicker {
    static func defaultQuestions(savedPersonName: String?) -> [String] {
        let person = savedPersonName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [
            "What should I focus on in the next three months?",
            "When might be a better time for a career change?",
            "What patterns keep showing up in my relationships?",
            person.isEmpty
                ? "What part of my natal chart matters most right now?"
                : "What should I understand about my relationship with \(person)?",
        ]
    }

    static func alternatives(to current: String, in candidates: [String]) -> [String] {
        candidates.filter { $0 != current }
    }
}
