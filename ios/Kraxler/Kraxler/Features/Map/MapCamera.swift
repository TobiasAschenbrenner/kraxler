import CoreLocation
import MapboxMaps
import SwiftUI

@MainActor
@Observable
final class MapCamera {
    private static let start = CLLocationCoordinate2D(latitude: 49.1, longitude: 6.9)
    private static let initialZoom = 4.8

    var viewport: Viewport = .camera(center: start, zoom: initialZoom)
    var scale = CompactMapScale(latitude: start.latitude, zoom: initialZoom)
    private(set) var bearing = 0

    // Read the live camera and location only when a user requests them.
    @ObservationIgnored var mapProxy: MapProxy?
    @ObservationIgnored var mapSize: CGSize = .zero

    var latestLocation: CLLocation? {
        guard let fix = mapProxy?.location?.latestLocation, let accuracy = fix.horizontalAccuracy else { return nil }
        return CLLocation(
            coordinate: fix.coordinate, altitude: 0, horizontalAccuracy: accuracy,
            verticalAccuracy: -1, timestamp: fix.timestamp
        )
    }

    func updateBearing(_ angle: CLLocationDirection) {
        guard angle.isFinite else { return }
        let rounded = Int(angle.truncatingRemainder(dividingBy: 360).rounded())
        let normalized = (rounded + 360) % 360
        if bearing != normalized { bearing = normalized }
    }

    func resetNorth(animated: Bool) {
        if animated {
            withViewportAnimation(.easeInOut(duration: 0.4)) {
                viewport = .camera(bearing: 0)
            }
        } else {
            viewport = .camera(bearing: 0)
        }
    }

    func expand(_ areas: [ClimbingArea], from zoom: Double, animated: Bool) -> Bool {
        guard let target = MarkerLayout.expansion(for: areas, zoom: zoom),
              let map = mapProxy?.map, let first = areas.first else { return false }

        let motion = AreaFanZoom(
            pin: map.point(for: first.location.coordinate), midpoint: map.point(for: target.center),
            mapSize: mapSize, zoomChange: target.zoom - map.cameraState.zoom
        )
        let destination = Viewport.camera(anchor: motion.anchor, zoom: target.zoom)
        if animated {
            withViewportAnimation(.easeInOut(duration: motion.duration)) { viewport = destination }
        } else {
            viewport = destination
        }
        return true
    }

    func showSearchResult(_ area: ClimbingArea) {
        viewport = .camera(center: area.location.coordinate, zoom: 13.5)
    }

    func recenter(on coordinate: CLLocationCoordinate2D, coveredHeight: CGFloat, animated: Bool) {
        let zoom: CGFloat = 14
        let destination = Viewport.camera(center: coordinate, zoom: zoom)
            .padding(.bottom, coveredHeight)
        guard animated, let current = mapProxy?.map?.cameraState else {
            viewport = destination
            return
        }

        let start = CLLocation(latitude: current.center.latitude, longitude: current.center.longitude)
        let end = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let motion = RecenterMotion(distance: start.distance(from: end), zoomChange: zoom - current.zoom)
        withViewportAnimation(motion.animation) { viewport = destination }
    }
}

/// Keep nearby moves at street level. A longer flight reveals the path between places.
enum RecenterMotion: Equatable {
    case pan
    case flight(duration: TimeInterval)

    init(distance: CLLocationDistance, zoomChange: CGFloat) {
        if distance < 1_000 && abs(zoomChange) < 2 {
            self = .pan
        } else {
            self = .flight(duration: distance > 100_000 ? 1.5 : 1)
        }
    }

    var animation: ViewportAnimation {
        switch self {
        case .pan: .easeInOut(duration: 0.45)
        case .flight(let duration): .fly(duration: duration)
        }
    }
}
