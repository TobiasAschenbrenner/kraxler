import MapboxMaps
import UIKit

/// Keep the tapped group in view, even when its members were less than a
/// pixel apart. A screen-space anchor loses precision over a deep zoom.
struct AreaFanZoom {
    let destination: Viewport
    let animation: ViewportAnimation

    init?(areas: [ClimbingArea], zoom: Double, map: MapboxMap) {
        guard let split = MarkerLayout.expansion(for: areas, zoom: zoom) else { return nil }

        // Fit every member, with room for the markers and side controls. Start
        // from the group's geographic midpoint and discard any card padding.
        let camera = CameraOptions(center: split.center, padding: .zero, zoom: split.zoom)
        let fit = try? map.camera(
            for: areas.map { $0.location.coordinate }, camera: camera,
            coordinatesPadding: .init(top: 80, left: 80, bottom: 80, right: 80),
            maxZoom: split.zoom, offset: nil
        )
        let current = map.cameraState.zoom
        let fitted = (fit?.zoom ?? 0) > current ? fit : nil
        let level = min(fitted?.zoom ?? split.zoom, split.zoom)
        destination = .camera(center: fitted?.center ?? split.center, zoom: level)

        let change = level - current
        let duration = min(1.05, 0.5 + 0.075 * max(0, change))
        // Linear center interpolation can carry a distant group off screen
        // mid-zoom. For large changes let Mapbox coordinate the pan and zoom.
        animation = change > 1.5 ? .fly(duration: duration) : .easeInOut(duration: duration)
    }
}
