import SwiftUI

// Only the header observes the first few points of travel. The list and the
// route filters don't need to be rebuilt for each step of a slow drag.
@Observable
final class AreaHeaderScroll {
    struct Position: Equatable {
        static let threshold: CGFloat = 36
        let distance: CGFloat
        let canCollapse: Bool

        init(_ geometry: ScrollGeometry) {
            let travel = geometry.contentSize.height + geometry.contentInsets.top
                + geometry.contentInsets.bottom - geometry.containerSize.height
            canCollapse = travel > 76
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            let headerHeight = max(Self.threshold, geometry.contentInsets.top)
            distance = canCollapse ? min(headerHeight, max(0, offset.rounded())) : 0
        }
    }

    private(set) var compact = false
    private(set) var distance: CGFloat = 0
    private(set) var canCollapse = false

    func update(_ position: Position, reduceMotion: Bool) {
        canCollapse = position.canCollapse
        distance = position.distance
        // Keep a dead band when a finger pauses at the handoff.
        let next = compact ? distance > Position.threshold - 8 : distance >= Position.threshold
        guard compact != next else { return }
        withAnimation(KraxlerDesign.headerAnimation(compacting: next, reduceMotion: reduceMotion)) {
            compact = next
        }
    }

    func reset() {
        distance = 0
        canCollapse = false
        compact = false
    }
}
