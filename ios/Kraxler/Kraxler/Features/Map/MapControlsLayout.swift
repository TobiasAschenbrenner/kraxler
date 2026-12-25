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

        // Match the panel's live top edge in either direction. Stop moving
        // the stack once it's invisible so a short swipe can ease it back in.
        let restingHeight = expanded ? mapHeight : halfHeight
        let overlap = card == nil ? 0 : max(0, restingHeight - drag)
        let fadeDistance: CGFloat = 100
        let covered = min(overlap, halfHeight + fadeDistance)
        bottom = max(28, covered - bottomInset + 14)
        availableHeight = height - bottom
        buttonOpacity = max(0, 1 - max(0, overlap - halfHeight) / fadeDistance)
    }
}
