import CoreGraphics
import Foundation

/// Zoom around the pin the user touched. Only shift the anchor if the split
/// would put part of the fan off screen or underneath the map header.
nonisolated struct AreaFanZoom {
    let anchor: CGPoint
    let duration: TimeInterval

    init(pin: CGPoint, midpoint: CGPoint, mapSize: CGSize, zoomChange: Double) {
        duration = min(1.05, 0.5 + 0.075 * max(0, zoomChange))
        let scale = exp2(zoomChange)
        guard scale > 1.01, mapSize.width > 0, mapSize.height > 0 else {
            anchor = pin
            return
        }

        // At this zoom the group spans about 116 points. Leave room for
        // the pin targets on either side of its projected midpoint.
        func axis(_ pin: CGFloat, _ middle: CGFloat, length: CGFloat, header: CGFloat = 0) -> CGFloat {
            let projected = pin + (middle - pin) * scale
            let margin = min(96, length / 2)
            let lower = min(margin + header, length / 2)
            let visible = min(max(lower, projected), length - margin)
            // Zoom about a: end = a + (middle - a) * scale.
            return pin + (projected - visible) / (scale - 1)
        }

        anchor = CGPoint(
            x: axis(pin.x, midpoint.x, length: mapSize.width),
            y: axis(pin.y, midpoint.y, length: mapSize.height, header: 110)
        )
    }
}
