import AstroCore
import Foundation

/// Deterministic display/planning constants used by Stelyra Agent.
/// Shared chart display policy owned by the standalone Stelyra Agent target.
enum StelyraAgentChartPolicy {
    static let transitAspectOrbDegrees = 3.0
}

/// Formatting helpers kept in the standalone target so chart rendering does
/// not depend on the legacy AppModel/consumer-copy sources.
func localizedTemplate(
    _ key: String,
    substitutions: [String: String],
    language: AppLanguage
) -> String {
    let template = localized(key, language: language)
    if template == key {
        // The compact standalone catalog intentionally omits legacy dynamic
        // sentence keys. Keep accessibility labels useful when a key is not
        // present while preserving the normal localized-template behavior.
        return substitutions
            .keys
            .sorted()
            .compactMap { substitutions[$0] }
            .joined(separator: " ")
    }
    return substitutions.reduce(template) { result, substitution in
        result.replacingOccurrences(of: "{{\(substitution.key)}}", with: substitution.value)
    }
}

func aspectTitle(
    _ aspect: ChartAspect,
    prefix: String = "",
    language: AppLanguage = .english
) -> String {
    let first = bodyName(CelestialBody(rawValue: aspect.firstID) ?? .sun, language: language)
    let second = bodyName(CelestialBody(rawValue: aspect.secondID) ?? .moon, language: language)
    return prefix + "\(first) \(aspect.kind.symbol) \(second)"
}

func formatOrb(_ value: Double) -> String {
    String(format: "%.2f°", value)
}

func tone(_ kind: AspectKind) -> InsightTone {
    if kind.supportive { return .supportive }
    if kind.challenging { return .challenging }
    return .transition
}

func phaseLabel(_ phase: AspectPhase, language: AppLanguage) -> String {
    AstroTerms.value("aspectPhases", phase.rawValue, language: language)
}
