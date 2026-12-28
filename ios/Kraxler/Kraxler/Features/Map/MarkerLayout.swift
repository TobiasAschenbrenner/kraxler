import CoreLocation
import Foundation

nonisolated enum ClimbingMarker: Identifiable, Hashable {
    case areas([ClimbingArea], nearby: [MapRoute] = [])
    case routes([MapRoute])

    var id: String {
        switch self {
        case .areas(let areas, let nearby):
            let prefix = areas.count == 1 && nearby.isEmpty ? "map-area-" : "map-area-group-"
            return prefix + areas[0].id
        case .routes(let routes):
            let prefix = routes.count == 1 ? "map-route-" : "map-route-group-"
            return prefix + routes[0].id
        }
    }

    // The chosen start is inserted first, so even a mixed group can be
    // drawn at its exact position while retaining the whole picker on tap.
    func focusedStart(id: String?) -> MapRoute? {
        guard let id else { return nil }
        switch self {
        case .areas(_, let routes), .routes(let routes):
            return routes.first?.id == id ? routes.first : nil
        }
    }

    var coordinate: CLLocationCoordinate2D {
        switch self {
        case .areas(let areas, _): areas[0].location.coordinate
        case .routes(let routes): routes[0].route.location.coordinate
        }
    }
}

nonisolated enum MarkerLayout {
    static let routeZoom = 16.0
    static let areaDetailZoom = routeZoom + 1
    static let startZoom = routeZoom + 4
    static let prefetchZoom = routeZoom - 1
    static let spacing = 52.0

    static func markers(
        areas: [ClimbingArea], routes: [MapRoute], filters: RouteFilters, zoom: Double,
        focusedStart: MapRoute? = nil
    ) -> [ClimbingMarker] {
        var grid = MarkerGrid(zoom: zoom, spacing: spacing)
        let orderedAreas = areas.sorted { $0.id < $1.id }

        // At area zoom, only an active filter needs to inspect routes. Keep
        // just the matching IDs instead of copying every route into a group.
        if zoom < routeZoom {
            if filters.isEmpty {
                for area in orderedAreas { grid.add(area: area) }
            } else {
                let matches = routes.lazy.filter { $0.route.matches(filters) }
                let ids = Set(matches.map(\.climbingAreaId))
                for area in orderedAreas where ids.contains(area.id) { grid.add(area: area) }
            }
            return grid.markers
        }

        // A route explicitly opened from Search or Library may be outside
        // the current filters or still waiting on the map's network request.
        if let focusedStart, focusedStart.hasVerifiedStart { grid.add(route: focusedStart) }
        let matches = filters.isEmpty ? routes : routes.filter { $0.route.matches(filters) }
        let byArea = Dictionary(grouping: matches, by: \.climbingAreaId)
        for area in orderedAreas {
            let matching = byArea[area.id] ?? []
            guard filters.isEmpty || !matching.isEmpty else { continue }
            // Inherited sector and area coordinates are never precise route starts.
            if matching.isEmpty || matching.contains(where: { !$0.hasVerifiedStart }) {
                grid.add(area: area)
            }
        }
        // A start may be inside the window even when its parent is outside.
        for start in matches.filter(\.hasVerifiedStart).sorted(by: { $0.id < $1.id }) {
            if start.id != focusedStart?.id { grid.add(route: start) }
        }
        return grid.markers
    }

    // Some area pins are hundreds of metres from the actual climbs. Keep
    // the crag centred when a start is already in view, otherwise bring the
    // closest matching start into the free space above the half-height card.
    static func areaCenter(_ area: ClimbingArea, routes: [ClimbingRoute], filters: RouteFilters,
                           zoom: Double = areaDetailZoom) -> GeoJSONPoint {
        let origin = MarkerPoint(area.location)
        var nearest = area.location
        var distance = Double.infinity
        for route in routes where route.hasVerifiedStart && (filters.isEmpty || route.matches(filters)) {
            let delta = origin.offset(to: MarkerPoint(route.location))
            let span = hypot(delta.x, delta.y)
            if span < distance {
                distance = span
                nearest = route.location
            }
        }
        return distance * MarkerPoint.worldSize(zoom: zoom) <= 80 ? area.location : nearest
    }

    // Aim for a readable first split. Identical coordinates get a picker
    // instead of repeatedly zooming in on the same point.
    static func expansion(for areas: [ClimbingArea], zoom: Double) -> (center: CLLocationCoordinate2D, zoom: Double)? {
        guard areas.count > 1, zoom < 21 else { return nil }
        let origin = MarkerPoint(areas[0].location)
        let offsets = areas.map { origin.offset(to: MarkerPoint($0.location)) }
        let xs = offsets.map(\.x)
        let ys = offsets.map(\.y)
        let left = xs.min() ?? 0, right = xs.max() ?? 0
        let top = ys.min() ?? 0, bottom = ys.max() ?? 0
        let span = max(right - left, bottom - top)
        guard span * MarkerPoint.worldSize(zoom: 21) >= spacing else { return nil }

        let center = origin.coordinate(dx: (left + right) / 2, dy: (top + bottom) / 2)
        let target = ceil(log2(116 / (512 * span)) * 4) / 4
        // Let the user choose a crag before revealing its individual routes.
        let lastAreaZoom = routeZoom - 0.25
        let canSplit = span * MarkerPoint.worldSize(zoom: lastAreaZoom) >= spacing
        let limit = zoom < lastAreaZoom && canSplit ? lastAreaZoom : 21
        return (center, min(limit, max(zoom + 0.5, target)))
    }
}
