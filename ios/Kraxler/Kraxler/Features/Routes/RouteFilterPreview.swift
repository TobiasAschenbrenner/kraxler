import Foundation

// Hold the map's copy-on-write arrays without walking them as the card moves.
// A change to the viewport, source records or draft invalidates the count.
nonisolated enum RouteFilterPreview: Equatable, Sendable {
    case loading
    case unavailable
    case map(in: MapBounds, areas: [ClimbingArea], routes: [MapRoute], showsStarts: Bool)
    case routes([ClimbingRoute])

    func result(for filters: RouteFilters) -> FilterResult {
        switch self {
        case .loading: return .loading
        case .unavailable: return .unavailable
        case .routes(let routes):
            return .routes(filters.isEmpty ? routes.count : routes.count { $0.matches(filters) })
        case .map(let bounds, let areas, let routes, let showsStarts):
            // Exclude the map's prefetch buffer. Approximate locations remain
            // attached to the area while verified starts use their own location.
            let ids = Set(areas.lazy.filter { bounds.contains($0.location) }.map(\.id))
            if showsStarts {
                return .routes(routes.count { entry in
                    let visible = entry.hasVerifiedStart
                        ? bounds.contains(entry.route.location)
                        : ids.contains(entry.climbingAreaId)
                    return visible && (filters.isEmpty || entry.route.matches(filters))
                })
            }
            if filters.isEmpty { return .areas(ids.count) }
            var matches = Set<String>()
            for entry in routes {
                if matches.count == ids.count { break }
                let id = entry.climbingAreaId
                if ids.contains(id), !matches.contains(id), entry.route.matches(filters) {
                    matches.insert(id)
                }
            }
            return .areas(matches.count)
        }
    }
}

nonisolated struct FilterCountRequest: Equatable, Sendable {
    let preview: RouteFilterPreview
    let filters: RouteFilters

    @concurrent func count() async -> FilterResult {
        preview.result(for: filters)
    }
}

nonisolated enum FilterResult: Equatable, Sendable {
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
