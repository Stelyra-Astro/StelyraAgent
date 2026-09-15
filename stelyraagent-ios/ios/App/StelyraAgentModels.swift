import AstroCore
import Foundation
import SwiftUI

// MARK: - App presentation preferences

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case spanish = "es"
    case french = "fr"
    case turkish = "tr"
    case german = "de"
    case italian = "it"
    case portugueseBrazil = "pt-BR"
    case korean = "ko"

    var id: String { rawValue }

    static func matchingSystemLanguage(_ identifier: String?) -> AppLanguage {
        guard let identifier else { return .english }
        let normalized = identifier.replacingOccurrences(of: "_", with: "-").lowercased()
        if normalized == "zh" || normalized.hasPrefix("zh-") { return .simplifiedChinese }
        if normalized == "en" || normalized.hasPrefix("en-") { return .english }
        if normalized == "es" || normalized.hasPrefix("es-") { return .spanish }
        if normalized == "fr" || normalized.hasPrefix("fr-") { return .french }
        if normalized == "tr" || normalized.hasPrefix("tr-") { return .turkish }
        if normalized == "de" || normalized.hasPrefix("de-") { return .german }
        if normalized == "it" || normalized.hasPrefix("it-") { return .italian }
        if normalized == "pt" || normalized.hasPrefix("pt-") { return .portugueseBrazil }
        if normalized == "ko" || normalized.hasPrefix("ko-") { return .korean }
        return .english
    }

    var title: String {
        switch self {
        case .english: localized("language.english", language: self)
        case .simplifiedChinese: localized("language.simplified-chinese", language: self)
        case .spanish: localized("language.spanish", language: self)
        case .french: localized("language.french", language: self)
        case .turkish: localized("language.turkish", language: self)
        case .german: localized("language.german", language: self)
        case .italian: localized("language.italian", language: self)
        case .portugueseBrazil: localized("language.portuguese-brazil", language: self)
        case .korean: localized("language.korean", language: self)
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }

    func title(language: AppLanguage) -> String {
        switch self {
        case .system: localized("settings.system", language: language)
        case .light: localized("settings.light", language: language)
        case .dark: localized("settings.dark", language: language)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum AppFontSize: String, CaseIterable, Identifiable, Codable {
    case small, standard, large, extraLarge
    var id: String { rawValue }

    func title(language: AppLanguage) -> String {
        switch self {
        case .small: localized("settings.small", language: language)
        case .standard: localized("settings.standard", language: language)
        case .large: localized("settings.large", language: language)
        case .extraLarge: localized("settings.extra-large", language: language)
        }
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch self {
        case .small: .medium
        case .standard: .large
        case .large: .xLarge
        case .extraLarge: .xxLarge
        }
    }
}

func localized(_ key: String, language: AppLanguage) -> String {
    guard let localizationPath = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
          let localizationBundle = Bundle(path: localizationPath)
    else { return key }
    return localizationBundle.localizedString(forKey: key, value: key, table: "Localizable")
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Clean chart/profile types reused by Stelyra Agent

enum ChartKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case natal
    case currentSky
    case transit
    case synastry
    case solarReturn
    case secondary
    case tertiary
    case lunarReturn
    case solarArc
    case relocation
    case twelfthHarmonic
    case thirteenthHarmonic

    var id: String { rawValue }
    var definition: ChartDefinition { ChartDefinitionRegistry.definition(for: self) }
}

extension RelationshipChartKind {
    var needsTargetDate: Bool {
        switch self {
        case .compositeTransit, .compositeSecondary, .compositeTertiary,
             .compositeSecondaryCompare, .compositeTertiaryCompare,
             .davisonTransit, .davisonSecondary, .davisonTertiary,
             .marksSecondary, .marksTertiary:
            true
        case .synastryA, .synastryB, .composite, .davison, .marksA, .marksB:
            false
        }
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .synastryA, .synastryB: localized("relationship.synastry", language: language)
        case .composite: localized("relationship.composite", language: language)
        case .compositeTransit: localized("relationship.transits", language: language)
        case .compositeSecondary: localized("relationship.composite-secondary", language: language)
        case .compositeTertiary: localized("relationship.composite-tertiary", language: language)
        case .compositeSecondaryCompare: localized("relationship.composite-secondary-compare", language: language)
        case .compositeTertiaryCompare: localized("relationship.composite-tertiary-compare", language: language)
        case .davison: localized("relationship.davison", language: language)
        case .davisonTransit: localized("relationship.davison-transit", language: language)
        case .davisonSecondary: localized("relationship.davison-secondary", language: language)
        case .davisonTertiary: localized("relationship.davison-tertiary", language: language)
        case .marksA: localized("relationship.marks-a", language: language)
        case .marksB: localized("relationship.marks-b", language: language)
        case .marksSecondary: localized("relationship.marks-secondary", language: language)
        case .marksTertiary: localized("relationship.marks-tertiary", language: language)
        }
    }
}

struct UserProfile: Codable, Equatable {
    var name: String
    var birthDateUTC: Date
    var placeName: String
    var timezoneID: String
    var latitude: Double
    var longitude: Double
    var avatarData: Data? = nil

    static func emptyDraft(now: Date = Date()) -> UserProfile {
        UserProfile(
            name: "",
            birthDateUTC: now,
            placeName: "",
            timezoneID: TimeZone.current.identifier,
            latitude: 0,
            longitude: 0
        )
    }

    var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map(String.init)
            .joined()
            .uppercased()
    }

    var location: GeographicLocation {
        GeographicLocation(latitudeDegrees: latitude, longitudeDegrees: longitude)
    }

    var isAstrologyComplete: Bool {
        !name.trimmed.isEmpty
            && !placeName.trimmed.isEmpty
            && TimeZone(identifier: timezoneID) != nil
            && birthDateUTC.timeIntervalSince1970 > 0
            && latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude)
            && (-180...180).contains(longitude)
    }
}

enum PersonRelationship: String, CaseIterable, Codable, Identifiable {
    case partner, family, friend, colleague, other
    var id: String { rawValue }

    func title(language: AppLanguage) -> String {
        switch self {
        case .partner: localized("settings.partner", language: language)
        case .family: localized("settings.family", language: language)
        case .friend: localized("settings.friend", language: language)
        case .colleague: localized("settings.colleague", language: language)
        case .other: localized("settings.other", language: language)
        }
    }
}

struct ChartLocationSelection: Codable, Equatable, Sendable {
    let placeName: String
    let timezoneID: String
    let latitude: Double
    let longitude: Double

    var geographicLocation: GeographicLocation {
        GeographicLocation(latitudeDegrees: latitude, longitudeDegrees: longitude)
    }

    var isValid: Bool {
        !placeName.trimmed.isEmpty
            && TimeZone(identifier: timezoneID) != nil
            && latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude)
            && (-180...180).contains(longitude)
    }
}

struct SavedPerson: Identifiable, Codable, Equatable {
    var id: UUID
    var profile: UserProfile
    var relationship: PersonRelationship

    static func new(using owner: UserProfile) -> SavedPerson {
        SavedPerson(
            id: UUID(),
            profile: UserProfile.emptyDraft(),
            relationship: .friend
        )
    }
}

enum InsightTone: String, Equatable {
    case supportive, challenging, transition, neutral
}

struct HoraryOverlay: Equatable {
    let highlightedHouses: Set<Int>
    let planetLabels: [CelestialBody: String]
    let keyAspectIDs: Set<String>

    static let empty = HoraryOverlay(highlightedHouses: [], planetLabels: [:], keyAspectIDs: [])
}

enum Zodiac {
    static let termKeys = [
        "aries", "taurus", "gemini", "cancer", "leo", "virgo",
        "libra", "scorpio", "sagittarius", "capricorn", "aquarius", "pisces",
    ]
    static let symbols = ["♈︎", "♉︎", "♊︎", "♋︎", "♌︎", "♍︎", "♎︎", "♏︎", "♐︎", "♑︎", "♒︎", "♓︎"]

    static func name(index: Int, language: AppLanguage) -> String {
        AstroTerms.value("zodiac", termKeys[index], language: language)
    }

    static func position(_ point: ChartPoint, language: AppLanguage = .english) -> String {
        "\(name(index: point.signIndex, language: language)) \(formatDegree(point.degreeInSign))\(point.retrograde ? " ℞" : "")"
    }

    static func formatDegree(_ value: Double) -> String {
        let degrees = Int(value)
        let minutes = Int((value - Double(degrees)) * 60)
        return "\(degrees)°\(String(format: "%02d", minutes))′"
    }
}

func bodyName(_ body: CelestialBody, language: AppLanguage) -> String {
    AstroTerms.value("bodies", body.rawValue, language: language)
}

func aspectKindName(_ kind: AspectKind, language: AppLanguage) -> String {
    AstroTerms.value("aspects", kind.rawValue, language: language)
}
