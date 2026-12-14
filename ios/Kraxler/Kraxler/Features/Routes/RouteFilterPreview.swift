import Foundation

enum RouteFilterPreview {
    case loading
    case unavailable
    case areas(ids: Set<String>, routes: [MapRoute])
    case routes([ClimbingRoute])

    // The map also fetches records outside the screen. Don't count those in
    // the preview. Approximate locations remain attached to their area pin.
    static func map(
        in bounds: MapBounds, areas: [ClimbingArea], routes: [MapRoute], showsStarts: Bool
    ) -> Self {
        let ids = Set(areas.lazy.filter { bounds.contains($0.location) }.map(\.id))
        guard showsStarts else { return .areas(ids: ids, routes: routes) }
        return .routes(routes.compactMap { entry in
            let visible = entry.hasVerifiedStart
                ? bounds.contains(entry.route.location)
                : ids.contains(entry.climbingAreaId)
            return visible ? entry.route : nil
        })
    }

    func result(for filters: RouteFilters) -> FilterResult {
        switch self {
        case .loading: return .loading
        case .unavailable: return .unavailable
        case .areas(let ids, let routes):
            if filters.isEmpty { return .areas(ids.count) }
            let matches = routes.lazy.filter {
                ids.contains($0.climbingAreaId) && $0.route.matches(filters)
            }
            return .areas(Set(matches.map(\.climbingAreaId)).count)
        case .routes(let routes):
            return .routes(routes.count { $0.matches(filters) })
        }
    }
}

enum FilterResult: Equatable {
    case loading
    case unavailable
    case areas(Int)
    case routes(Int)

    var title: String {
        switch self {
        case .loading: "Counting matches…"
        case .unavailable: "Retry count"
        case .areas(0), .routes(0): "No matches"
        case .areas(let count): count == 1 ? "Show 1 area" : "Show \(count) areas"
        case .routes(let count): count == 1 ? "Show 1 route" : "Show \(count) routes"
        }
    }

    var hasMatches: Bool {
        switch self {
        case .areas(let count), .routes(let count): count > 0
        default: false
        }
    }
}
