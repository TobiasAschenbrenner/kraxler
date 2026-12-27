import CoreLocation
import Foundation

nonisolated struct SearchArea: Identifiable {
    let area: ClimbingArea
    let metres: Double?
    let routeCount: Int?
    let rock: String
    var id: String { area.id }

    var distance: String? {
        guard let metres else { return nil }
        if metres < 1_000 { return "\(Int(metres.rounded())) m" }
        let km = (metres / 1_000).formatted(.number.precision(.fractionLength(0...(metres < 10_000 ? 1 : 0))))
        return "\(km) km"
    }

    // Illustrative, not a claim about the local geology. Avoid the specialty
    // formations until we have explicit information for a particular crag.
    static func illustration(id: String, discipline: ClimbingRoute.Discipline?) -> String {
        let options: [Int] = switch discipline {
        case .bouldering: Array(1...8)
        case .sport: Array(9...16)
        case .trad: Array(17...24)
        case nil: [27, 31, 32, 33, 34, 35, 36, 37]
        }
        let seed = id.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        return "SearchRock\(options[Int(seed) % options.count])"
    }
}

nonisolated struct SearchRoute: Identifiable {
    let id: String
    let name: String
    let grade: String
    let area: ClimbingArea?
    let route: ClimbingRoute?

    init(route: ClimbingRoute, area: ClimbingArea?) {
        self.id = route.id
        self.name = route.name
        self.grade = route.grade.value
        self.area = area ?? route.climbingArea
        self.route = route
    }

    init(id: String, label: SearchHistory.RouteLabel, area: ClimbingArea) {
        self.id = id
        self.name = label.name
        self.grade = label.grade
        self.area = area
        self.route = nil
    }
}

nonisolated struct SearchDiscovery {
    struct Recent: Identifiable {
        enum Destination {
            case area(SearchArea)
            case route(SearchRoute)
        }
        let visit: SearchHistory.Visit
        let destination: Destination
        var id: SearchHistory.Target { visit.id }
    }

    let source: ClimbingContentSource
    let areas: [SearchArea]
    var nearbyAreas: [SearchArea] { Array(areas.prefix(6)) }

    static let suggestionLimit = 5
    private let byID: [String: SearchArea]
    private let routes: [String: MapRoute]
    private let window: MapBounds

    @concurrent static func prepare(ordered: [(ClimbingArea, Double?)], entries: [MapRoute],
                                    source: ClimbingContentSource, window: MapBounds) async -> Self {
        Self(ordered: ordered, entries: entries, source: source, window: window)
    }

    @concurrent static func orderForDisplay(_ areas: [ClimbingArea], near location: CLLocation?) async
        -> [(ClimbingArea, Double?)] {
        areas.map { area in
            let point = area.location.coordinate
            return (area, location?.distance(from: CLLocation(latitude: point.latitude, longitude: point.longitude)))
        }.sorted { a, b in
            if let lhs = a.1, let rhs = b.1, lhs != rhs { return lhs < rhs }
            let order = a.0.name.localizedStandardCompare(b.0.name)
            return order == .orderedSame ? a.0.id < b.0.id : order == .orderedAscending
        }
    }

    /// Fetch map summaries in one window around the nearest crags. Topos and
    /// descriptions are still fetched only after a route is opened.
    static func routeWindow(for ordered: [(ClimbingArea, Double?)], limit: Int = 12) -> MapBounds? {
        let crags = ordered.lazy.map(\.0).filter { $0.type == .climbingArea }
        guard let anchor = crags.first?.location.coordinate else { return nil }
        var south = anchor.latitude, north = south, west = anchor.longitude, east = west
        for crag in crags.prefix(limit) {
            let point = crag.location.coordinate
            let delta = point.longitude - anchor.longitude
            let lon = point.longitude + (delta > 180 ? -360 : delta < -180 ? 360 : 0)
            south = min(south, point.latitude)
            north = max(north, point.latitude)
            west = min(west, lon)
            east = max(east, lon)
        }
        return MapBounds(west: west - 0.001, south: south - 0.001, east: east + 0.001, north: north + 0.001)
    }

    init(ordered: [(ClimbingArea, Double?)], entries: [MapRoute], source: ClimbingContentSource,
         window: MapBounds = .world) {
        self.source = source
        self.window = window
        let groups = Dictionary(grouping: entries, by: \.climbingAreaId)
        let allAreas = ordered.map { area, metres in
            let group = groups[area.id]
            let discipline = ClimbingRoute.Discipline.dominant(in: (group ?? []).lazy.map(\.route.discipline))
            return SearchArea(area: area, metres: metres, routeCount: group?.count,
                              rock: SearchArea.illustration(id: area.id, discipline: discipline))
        }
        byID = Dictionary(allAreas.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        areas = allAreas.filter { source == .offline || $0.area.type == .climbingArea }
        routes = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func recents(_ visits: [SearchHistory.Visit]) -> [Recent] {
        visits.compactMap { visit in
            switch visit.id {
            case .area(let id):
                guard let area = byID[id] else { return nil }
                return Recent(visit: visit, destination: .area(area))
            case .route(let id):
                let route: SearchRoute
                if let entry = routes[id], let parent = byID[entry.climbingAreaId] {
                    route = SearchRoute(route: entry.route, area: parent.area)
                } else if source == .remote, let label = visit.routeLabel, let parent = byID[label.areaID],
                          !window.contains(parent.area.location) || parent.area.type != .climbingArea {
                    route = SearchRoute(id: id, label: label, area: parent.area)
                } else {
                    return nil
                }
                return Recent(visit: visit, destination: .route(route))
            }
        }
    }

    @concurrent func suggestedRoutes(for preferences: ProfilePreferences, excluding ticked: Set<String>) async -> [SearchRoute] {
        let filters = preferences.styles.map { style in
            RouteFilters(discipline: style.discipline,
                         gradeSystem: style.minimum == nil && style.maximum == nil ? nil : style.scale,
                         gradeMin: style.minimum, gradeMax: style.maximum)
        }
        let available = routes.values.filter { item in
            !ticked.contains(item.id) && (filters.isEmpty || filters.contains { item.route.matches($0) })
        }
        let grouped = Dictionary(grouping: available, by: \.climbingAreaId)
        // Keep the nearest-first order within each discipline. Take one
        // route per crag before taking a second from the same crag.
        typealias Discipline = ClimbingRoute.Discipline
        var pools: [Discipline: [[MapRoute]]] = [:]
        var order: [Discipline] = []
        for area in areas {
            guard let entries = grouped[area.id] else { continue }
            let disciplines = Dictionary(grouping: entries, by: \.route.discipline)
            for discipline in Discipline.allCases {
                guard let group = disciplines[discipline] else { continue }
                if pools[discipline] == nil { order.append(discipline) }
                pools[discipline, default: []].append(Array(group.sorted { $0.id < $1.id }.prefix(Self.suggestionLimit)))
            }
        }

        // With two well-supplied disciplines the nearest gets three slots
        // and the other gets two. Empty pools give their turn to the rest.
        let queues = pools.mapValues { groups in
            var queue: [MapRoute] = []
            for index in 0..<Self.suggestionLimit {
                for group in groups where group.indices.contains(index) {
                    queue.append(group[index])
                    if queue.count == Self.suggestionLimit { return queue }
                }
            }
            return queue
        }
        var result: [SearchRoute] = []
        for turn in 0..<Self.suggestionLimit {
            for discipline in order {
                guard let queue = queues[discipline], turn < queue.count else { continue }
                let item = queue[turn]
                result.append(SearchRoute(route: item.route, area: byID[item.climbingAreaId]?.area))
                if result.count == Self.suggestionLimit { return result }
            }
        }
        return result
    }

    func needsMoreMatches(_ suggestions: [SearchRoute], for preferences: ProfilePreferences) -> Bool {
        guard source == .remote, !preferences.styles.isEmpty else { return false }
        let minimum = Self.suggestionLimit / preferences.styles.count
        return suggestions.count < Self.suggestionLimit || preferences.styles.contains { style in
            suggestions.count { $0.route?.discipline == style.discipline } < minimum
        }
    }
}
