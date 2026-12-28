import Foundation

/// A sector or inherited coordinate must never be shown as an individual start.
nonisolated enum RouteMapTarget: Equatable {
    case start(MapRoute)
    case area(ClimbingArea)

    init?(route: ClimbingRoute, area: ClimbingArea?, climbingAreaID: String? = nil) {
        let parent = area ?? route.climbingArea
        if route.hasVerifiedStart {
            self = .start(MapRoute(climbingAreaId: parent?.id ?? climbingAreaID ?? route.areaId, route: route))
        } else if let parent {
            self = .area(parent)
        } else {
            return nil
        }
    }

    var start: MapRoute? {
        if case .start(let route) = self { return route }
        return nil
    }

    var areaID: String? {
        if case .area(let area) = self { return area.id }
        return nil
    }
}

enum MapCard: Hashable {
    case search, filters
    case area(ClimbingArea)
    case markers(ClimbingMarker)
    case library
    case profile

    var areaID: String? {
        if case .area(let area) = self { return area.id }
        return nil
    }

    var routeID: String? {
        if case .markers(.routes(let routes)) = self, routes.count == 1 { return routes[0].id }
        return nil
    }

    var identifier: String {
        switch self {
        case .search: "map-search"
        case .filters: "filters"
        case .area: "area-detail"
        case .markers(.areas): "area-group"
        case .markers(.routes(let routes)): routes.count == 1 ? "map-route" : "route-group"
        case .library: "library"
        case .profile: "profile"
        }
    }

    var heightFraction: CGFloat { 0.5 }

    // A swipe has already moved part of the panel offscreen. Finish just
    // the remaining distance, using the full close time for a button tap.
    func dismissal(mapHeight: CGFloat, expanded: Bool, drag: CGFloat) -> (distance: CGFloat, duration: TimeInterval) {
        let height = expanded ? mapHeight : mapHeight * heightFraction
        let remaining = max(0, height - drag)
        let fraction = min(1, remaining / max(1, height))
        return (remaining, 0.25 * fraction)
    }

    var showsMapFilter: Bool {
        switch self {
        case .area, .markers, .filters: false
        case .library, .profile, .search: true
        }
    }
}
