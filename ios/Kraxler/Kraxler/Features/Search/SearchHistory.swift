import Foundation
import Observation

/// Keep only selections on this device. No typed queries, GPS fixes, photos or credentials.
@MainActor
@Observable
final class SearchHistory {
    nonisolated enum Target: Codable, Hashable {
        case area(String)
        case route(String)
    }

    nonisolated struct Visit: Identifiable, Codable, Equatable {
        let id: Target
        let date: Date
        let fromMap: Bool
        // A recent route can be outside today's nearby route window.
        let routeLabel: RouteLabel?
    }

    nonisolated struct RouteLabel: Codable, Equatable {
        let name: String
        let grade: String
        let areaID: String
    }

    static let limit = 30
    static let previewLimit = 9
    private(set) var visits: [Visit]
    private let defaults: UserDefaults
    private let key: String

    private static func key(for accountID: String) -> String { "searchRecents.\(accountID)" }

    static func erase(for accountID: String, from defaults: UserDefaults) {
        defaults.removeObject(forKey: key(for: accountID))
    }

    init(accountID: String, defaults: UserDefaults) {
        self.defaults = defaults
        key = Self.key(for: accountID)
        let stored = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Visit].self, from: $0) }
        visits = Array((stored ?? []).prefix(Self.limit))
    }

    func record(area: ClimbingArea, fromMap: Bool, now: Date = .now) {
        record(.area(area.id), fromMap: fromMap, label: nil, now: now)
    }

    func record(route: ClimbingRoute, parentID: String?, now: Date = .now) {
        let label = RouteLabel(name: route.name, grade: route.grade.value,
                               areaID: parentID ?? route.climbingArea?.id ?? route.areaId)
        record(.route(route.id), fromMap: false, label: label, now: now)
    }

    func revisit(_ visit: Visit) {
        record(visit.id, fromMap: visit.fromMap, label: visit.routeLabel, now: .now)
    }

    private func record(_ id: Target, fromMap: Bool, label: RouteLabel?, now: Date) {
        visits.removeAll { $0.id == id }
        visits.insert(Visit(id: id, date: now, fromMap: fromMap, routeLabel: label), at: 0)
        if visits.count > Self.limit { visits.removeLast() }
        save()
    }

    func remove(_ targets: Set<Target>) {
        visits.removeAll { targets.contains($0.id) }
        save()
    }

    func restore(_ removed: [Visit]) {
        let existing = Set(visits.map(\.id))
        visits += removed.filter { !existing.contains($0.id) }
        visits = Array(visits.sorted { $0.date > $1.date }.prefix(Self.limit))
        save()
    }

    private func save() {
        if visits.isEmpty {
            defaults.removeObject(forKey: key)
        } else if let encoded = try? JSONEncoder().encode(visits) {
            defaults.set(encoded, forKey: key)
        }
    }
}

extension SearchHistory.Visit {
    func isThisWeek(now: Date = .now, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear)
    }
}
