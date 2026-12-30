import Foundation

nonisolated enum RouteFilterPreview: Equatable, Sendable {
    case loading
    case unavailable
    case map(markers: [ClimbingMarker], visibleIDs: Set<String>, routes: [MapRoute], showsStarts: Bool)
    case routes([ClimbingRoute])

    func result(for filters: RouteFilters) -> FilterResult {
        switch self {
        case .loading: return .loading
        case .unavailable: return .unavailable
        case .routes(let routes):
            return .routes(filters.isEmpty ? routes.count : routes.count { $0.matches(filters) })
        case .map(let markers, let visibleIDs, let routes, let showsStarts):
            // A visible fan represents the entire group, even at the edge of the map.
            var areaIDs = Set<String>()
            var starts = 0
            for marker in markers where visibleIDs.contains(marker.id) {
                switch marker {
                case .areas(let areas, let nearby):
                    areaIDs.formUnion(areas.lazy.map(\.id))
                    starts += nearby.count
                case .routes(let group):
                    starts += group.count
                }
            }
            guard showsStarts else { return .areas(areaIDs.count) }
            // Routes without verified starts stay attached to their parent pin.
            let inherited = routes.count {
                !$0.hasVerifiedStart && areaIDs.contains($0.climbingAreaId)
                    && (filters.isEmpty || $0.route.matches(filters))
            }
            return .routes(starts + inherited)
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
        case .loading, .areas(0), .routes(0): "Done"
        case .unavailable: "Retry Count"
        case .areas(let count): count == 1 ? "Show 1 Area" : "Show \(count) Areas"
        case .routes(let count): count == 1 ? "Show 1 Route" : "Show \(count) Routes"
        }
    }
}
