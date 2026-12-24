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

    // Read the puck provider on demand without subscribing to another stream.
    @ObservationIgnored weak var locationProvider: MapboxMaps.LocationManager?

    var latestLocation: CLLocation? {
        guard let fix = locationProvider?.latestLocation, let accuracy = fix.horizontalAccuracy else { return nil }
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
        guard let target = MarkerLayout.expansion(for: areas, zoom: zoom) else { return false }
        let destination = Viewport.camera(center: target.center, zoom: target.zoom)
        if animated {
            withViewportAnimation(.easeInOut(duration: 0.35)) { viewport = destination }
        } else {
            viewport = destination
        }
        return true
    }

    func showSearchResult(_ area: ClimbingArea) {
        viewport = .camera(center: area.location.coordinate, zoom: 13.5)
    }

    func showArea(_ area: ClimbingArea, coveredHeight: CGFloat) {
        viewport = .camera(center: area.location.coordinate, zoom: 14)
            .padding(.bottom, coveredHeight)
    }

    func showLocation(_ location: CLLocation, coveredHeight: CGFloat) {
        viewport = .camera(center: location.coordinate, zoom: 14)
            .padding(.bottom, coveredHeight)
    }
}
