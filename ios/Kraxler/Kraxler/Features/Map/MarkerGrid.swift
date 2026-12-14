import CoreLocation
import Foundation

// Normalized Web Mercator coordinates. The grid moves with the map,
// so panning doesn't make nearby pins jump between groups.
nonisolated struct MarkerPoint {
    let x: Double
    let y: Double

    init(_ point: GeoJSONPoint) {
        let coordinate = point.coordinate
        let latitude = min(85.051129, max(-85.051129, coordinate.latitude))
        x = (coordinate.longitude + 180) / 360
        y = (1 - asinh(tan(latitude * .pi / 180)) / .pi) / 2
    }

    static func worldSize(zoom: Double) -> Double { 512 * exp2(zoom) }

    func offset(to point: MarkerPoint) -> (x: Double, y: Double) {
        let delta = point.x - x
        return (delta - delta.rounded(), point.y - y)
    }

    func coordinate(dx: Double, dy: Double) -> CLLocationCoordinate2D {
        let wrappedX = x + dx - floor(x + dx)
        return CLLocationCoordinate2D(
            latitude: atan(sinh(.pi * (1 - 2 * (y + dy)))) * 180 / .pi,
            longitude: wrappedX * 360 - 180
        )
    }
}

nonisolated struct MarkerGrid {
    private struct Cell: Hashable {
        let x: Int
        let y: Int
    }

    private struct Group {
        let anchor: MarkerPoint
        var areas: [ClimbingArea] = []
        var routes: [MapRoute] = []

        var marker: ClimbingMarker {
            areas.isEmpty ? .routes(routes) : .areas(areas, nearby: routes)
        }
    }

    // Each group stays at a real member's coordinate. Index only anchors,
    // avoiding a scan of all loaded points for every new candidate.
    private let columns: Int
    private let separation: Double
    private var cells: [Cell: [Int]] = [:]
    private var groups: [Group] = []
    var markers: [ClimbingMarker] { groups.map(\.marker) }

    init(zoom: Double, spacing: Double) {
        separation = spacing / MarkerPoint.worldSize(zoom: zoom)
        columns = max(1, Int(1 / separation))
    }

    mutating func add(area: ClimbingArea) {
        let index = groupIndex(for: MarkerPoint(area.location))
        groups[index].areas.append(area)
    }

    mutating func add(route: MapRoute) {
        let index = groupIndex(for: MarkerPoint(route.route.location))
        groups[index].routes.append(route)
    }

    private mutating func groupIndex(for point: MarkerPoint) -> Int {
        let cell = Cell(
            x: Int(floor(point.x * Double(columns))) % columns,
            y: Int(floor(point.y * Double(columns)))
        )
        if let match = nearbyGroup(for: point, in: cell) { return match }
        let index = groups.count
        groups.append(Group(anchor: point))
        cells[cell, default: []].append(index)
        return index
    }

    private func nearbyGroup(for point: MarkerPoint, in cell: Cell) -> Int? {
        for x in (cell.x - 1)...(cell.x + 1) {
            for y in (cell.y - 1)...(cell.y + 1) {
                let key = Cell(x: (x + columns) % columns, y: y)
                for index in cells[key] ?? [] {
                    let delta = point.offset(to: groups[index].anchor)
                    if hypot(delta.x, delta.y) < separation { return index }
                }
            }
        }
        return nil
    }
}
