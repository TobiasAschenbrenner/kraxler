import SwiftUI

/// The card reaches the display edge, while the button stack starts inside
/// the safe area. Convert the overlap to the stack’s coordinate space once.
struct MapControlsLayout {
    let mapHeight: CGFloat
    let halfHeight: CGFloat
    let interactive: Bool
    let bottom: CGFloat
    let availableHeight: CGFloat
    let buttonOpacity: Double

    init(card: MapCard?, expanded: Bool, drag: CGFloat, height: CGFloat, bottomInset: CGFloat) {
        mapHeight = height + bottomInset
        halfHeight = mapHeight * (card?.heightFraction ?? 0)
        interactive = card == nil || !expanded

        let overlap = card == nil ? 0 : max(0, halfHeight - drag)
        bottom = max(28, overlap - bottomInset + 14)
        availableHeight = height - bottom
        // Fade the buttons during the first 100 points of an upward drag.
        buttonOpacity = max(0, 1 - max(0, overlap - halfHeight) / 100)
    }
}
