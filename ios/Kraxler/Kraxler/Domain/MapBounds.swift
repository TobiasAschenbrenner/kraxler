import CoreLocation
import Foundation

nonisolated struct MapBounds: Equatable, Hashable, Sendable {
    let west: Double
    let south: Double
    let east: Double
    let north: Double

    init(west: Double, south: Double, east: Double, north: Double) {
        self.west = west
        self.south = south
        self.east = east
        self.north = north
    }

    init(
        southwest: CLLocationCoordinate2D,
        northeast: CLLocationCoordinate2D
    ) {
        self.init(
            west: southwest.longitude,
            south: southwest.latitude,
            east: northeast.longitude,
            north: northeast.latitude
        )
    }

    static let world = MapBounds(west: -180, south: -90, east: 180, north: 90)

    func contains(_ point: GeoJSONPoint) -> Bool {
        let coordinate = point.coordinate
        if west >= -180, east <= 180, west < east, south >= -90, north <= 90, south < north {
            return coordinate.latitude >= south && coordinate.latitude <= north
                && coordinate.longitude >= west && coordinate.longitude <= east
        }
        return queryRegions.contains {
            ($0.west...$0.east).contains(coordinate.longitude)
                && ($0.south...$0.north).contains(coordinate.latitude)
        }
    }

    func covers(_ bounds: MapBounds) -> Bool {
        let coverage = queryRegions
        return bounds.queryRegions.allSatisfy { region in
            coverage.contains {
                $0.west <= region.west && $0.east >= region.east
                    && $0.south <= region.south && $0.north >= region.north
            }
        }
    }

    func padded(by fraction: Double) -> MapBounds {
        let regions = queryRegions
        guard let first = regions.first else { return self }
        let width = regions.reduce(0.0) { $0 + $1.east - $1.west }
        let extra = width * fraction
        let height = (first.north - first.south) * fraction
        return MapBounds(
            west: first.west - extra, south: max(-90, first.south - height),
            east: first.west + width + extra, north: min(90, first.north + height)
        )
    }

    var queryValue: String {
        [west, south, east, north]
            .map { String($0) }
            .joined(separator: ",")
    }

    // The API accepts only non-wrapping rectangles. The globe can wrap
    // across the date line, or show the entire world at low zoom.
    var queryRegions: [MapBounds] {
        guard [west, south, east, north].allSatisfy(\.isFinite) else { return [] }
        let bottom = max(-90, south)
        let top = min(90, north)
        guard bottom < top, west != east else { return [] }

        func region(_ left: Double, _ right: Double) -> MapBounds {
            MapBounds(west: left, south: bottom, east: right, north: top)
        }

        if abs(east - west) >= 360 { return [region(-180, 180)] }

        let left = normalizedLongitude(west)
        let right = normalizedLongitude(east)
        if left < right { return [region(left, right)] }
        return [region(left, 180), region(-180, right)].filter { $0.west < $0.east }
    }

    private func normalizedLongitude(_ value: Double) -> Double {
        let longitude = value.truncatingRemainder(dividingBy: 360)
        if longitude > 180 { return longitude - 360 }
        if longitude < -180 { return longitude + 360 }
        return longitude
    }
}
