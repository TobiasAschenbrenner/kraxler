import Foundation

struct ClimbingPreferences: Codable, Equatable {
    typealias Discipline = ClimbingRoute.Discipline
    static let order: [Discipline] = [.bouldering, .sport, .trad]
    private(set) var choices: [Discipline: GradeRange] = [:]

    struct GradeRange: Codable, Equatable {
        var scale: ClimbingRoute.GradeSystem
        var minimum: String?
        var maximum: String?

        var summary: String {
            if minimum == nil && maximum == nil { return "Any" }
            return "\(minimum ?? "Any") – \(maximum ?? "Any")"
        }
    }

    var summary: String {
        let names = Self.order.filter { choices[$0] != nil }.map(\.shortName)
        return names.isEmpty ? "All Disciplines" : names.joined(separator: " · ")
    }

    mutating func toggle(_ discipline: Discipline) {
        if choices.removeValue(forKey: discipline) == nil {
            choices[discipline] = GradeRange(scale: discipline.defaultScale)
        }
    }

    mutating func set(_ range: GradeRange, for discipline: Discipline) {
        guard discipline.scales.contains(range.scale), let current = choices[discipline] else { return }
        choices[discipline] = range.scale == current.scale ? range : GradeRange(scale: range.scale)
    }

    static func load(for accountID: String, from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key(accountID)),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    func save(for accountID: String, in defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.key(accountID))
    }

    static func remove(for accountID: String, from defaults: UserDefaults) {
        defaults.removeObject(forKey: key(accountID))
    }

    private static func key(_ id: String) -> String { "climbingPreferences.\(id)" }
}

extension ClimbingRoute.Discipline {
    var shortName: String { rawValue.capitalized }
    var defaultScale: ClimbingRoute.GradeSystem { self == .bouldering ? .fontainebleau : .french }
    var scales: [ClimbingRoute.GradeSystem] { [defaultScale, self == .bouldering ? .vScale : .uiaa] }
}

// Use named fields on the wire. The local cache predates sync and uses an enum-keyed dictionary.
nonisolated struct ProfilePreferences: Codable, Equatable, Sendable {
    enum Outcome: String, Codable, Sendable { case completed, skipped }
    struct Style: Codable, Equatable, Sendable {
        let discipline: ClimbingRoute.Discipline
        let scale: ClimbingRoute.GradeSystem
        let minimum: String?
        let maximum: String?
    }

    var styles: [Style]
    var onboarding: Outcome?
}

extension ClimbingPreferences {
    func payload(onboarding: ProfilePreferences.Outcome?) -> ProfilePreferences {
        let styles = Self.order.compactMap { discipline -> ProfilePreferences.Style? in
            guard let range = choices[discipline] else { return nil }
            return .init(discipline: discipline, scale: range.scale, minimum: range.minimum, maximum: range.maximum)
        }
        return ProfilePreferences(styles: styles, onboarding: onboarding)
    }

    init(_ payload: ProfilePreferences) {
        for style in payload.styles where style.discipline.scales.contains(style.scale) {
            choices[style.discipline] = GradeRange(scale: style.scale, minimum: style.minimum, maximum: style.maximum)
        }
    }
}
