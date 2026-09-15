import AstroCore
import Foundation
import SwiftUI

/// Stelyra Agent's local, long-lived user context.
/// This deliberately contains only the local profile and presentation state required by Stelyra Agent.
@MainActor
final class StelyraAgentLocalModel: ObservableObject {
    @Published var profile: UserProfile {
        didSet { persistProfileIfConfigured() }
    }
    @Published private(set) var primaryProfileConfigured: Bool
    @Published private(set) var savedPeople: [SavedPerson]
    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }
    @Published var fontSize: AppFontSize {
        didSet { defaults.set(fontSize.rawValue, forKey: Keys.fontSize) }
    }
    @Published private(set) var aiConsentGranted: Bool
    @Published var presets: [ChartKind: CalculationPreset]

    private let defaults: UserDefaults

    private enum Keys {
        static let profile = "stelyraagent.profile.v1"
        static let profileConfigured = "stelyraagent.profile.configured.v1"
        static let people = "stelyraagent.people.v1"
        static let language = "stelyraagent.language.v1"
        static let appearance = "stelyraagent.appearance.v1"
        static let fontSize = "stelyraagent.font-size.v1"
        static let consent = "stelyraagent.ai-consent.v1"
        static let presetPrefix = "stelyraagent.preset."
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let configured = defaults.bool(forKey: Keys.profileConfigured)
        primaryProfileConfigured = configured
        if configured,
           let data = defaults.data(forKey: Keys.profile),
           let decoded = try? JSONDecoder().decode(UserProfile.self, from: data) {
            profile = decoded
        } else {
            // Placeholder only. The executor treats primary as unavailable until
            // `primaryProfileConfigured == true`, so these values never become astrology evidence.
            profile = UserProfile(
                name: "",
                birthDateUTC: Date(timeIntervalSince1970: 0),
                placeName: "",
                timezoneID: TimeZone.current.identifier,
                latitude: 0,
                longitude: 0
            )
        }
        if let data = defaults.data(forKey: Keys.people),
           let decoded = try? JSONDecoder().decode([SavedPerson].self, from: data) {
            savedPeople = decoded
        } else {
            savedPeople = []
        }
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "")
            ?? AppLanguage.matchingSystemLanguage(Locale.preferredLanguages.first)
        appearance = AppAppearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .dark
        fontSize = AppFontSize(rawValue: defaults.string(forKey: Keys.fontSize) ?? "") ?? .standard
        aiConsentGranted = defaults.bool(forKey: Keys.consent)

        var restored: [ChartKind: CalculationPreset] = [:]
        for kind in ChartKind.allCases {
            let raw = defaults.string(forKey: Keys.presetPrefix + kind.rawValue)
            let decoded = raw.flatMap(CalculationPreset.init(rawValue:)) ?? .modern
            restored[kind] = decoded == .special ? .modern : decoded
        }
        presets = restored
    }

    func savePrimaryProfile(_ value: UserProfile) {
        profile = value
        primaryProfileConfigured = true
        defaults.set(true, forKey: Keys.profileConfigured)
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: Keys.profile) }
    }

    func savePerson(_ person: SavedPerson) {
        if let index = savedPeople.firstIndex(where: { $0.id == person.id }) {
            savedPeople[index] = person
        } else {
            savedPeople.append(person)
        }
        savedPeople.sort { $0.profile.name.localizedCaseInsensitiveCompare($1.profile.name) == .orderedAscending }
        persistPeople()
    }

    func deletePerson(id: UUID) {
        savedPeople.removeAll { $0.id == id }
        persistPeople()
    }

    func grantAIConsent() {
        aiConsentGranted = true
        defaults.set(true, forKey: Keys.consent)
    }

    func revokeAIConsent() {
        aiConsentGranted = false
        defaults.set(false, forKey: Keys.consent)
    }

    func setPreset(_ preset: CalculationPreset, for chart: ChartKind = .natal) {
        guard preset != .special else { return }
        presets[chart] = preset
        defaults.set(preset.rawValue, forKey: Keys.presetPrefix + chart.rawValue)
    }

    func erasePersonalData() {
        primaryProfileConfigured = false
        profile = UserProfile(
            name: "",
            birthDateUTC: Date(timeIntervalSince1970: 0),
            placeName: "",
            timezoneID: TimeZone.current.identifier,
            latitude: 0,
            longitude: 0
        )
        savedPeople = []
        aiConsentGranted = false
        for key in [Keys.profile, Keys.profileConfigured, Keys.people, Keys.consent] {
            defaults.removeObject(forKey: key)
        }
    }

    private func persistProfileIfConfigured() {
        guard primaryProfileConfigured else { return }
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: Keys.profile) }
    }

    private func persistPeople() {
        if let data = try? JSONEncoder().encode(savedPeople) { defaults.set(data, forKey: Keys.people) }
    }
}
