import SwiftUI
import UIKit

// This clear surface fills the pinned bar, including gaps between its controls.
// Keeping it outside the list prevents a covered row from receiving the touch.
struct PinnedHeaderSurface: UIViewRepresentable {
    final class Surface: UIView {}

    func makeUIView(context: Context) -> Surface {
        let surface = Surface()
        surface.isAccessibilityElement = false
        return surface
    }

    func updateUIView(_ uiView: Surface, context: Context) {}
}

/// Decide at touch-down, before a list can scroll to its top during this drag.
struct CardPan: UIGestureRecognizerRepresentable {
    let isExpanded: Bool
    let onMove: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.expanded = isExpanded
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.expanded = isExpanded
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let distance = pan.location(in: nil).y - context.coordinator.startY
        switch pan.state {
        case .began, .changed:
            onMove(distance)
        case .ended:
            // The final velocity can already be zero after a short, fast swipe.
            let elapsed = max(0.01, CACurrentMediaTime() - context.coordinator.startTime)
            let flick = abs(distance) >= 16 && elapsed < 0.25
            onEnd(flick ? distance + distance / elapsed * 0.15 : distance)
        case .failed, .cancelled:
            onEnd(0)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var expanded = false
        private enum Origin { case header, top, scrolled }
        private var origin = Origin.top
        private(set) var startY: CGFloat = 0
        private(set) var startTime: TimeInterval = 0

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            startY = touch.location(in: nil).y
            startTime = touch.timestamp
            origin = .top
            var ancestor = touch.view
            while let view = ancestor, view !== recognizer.view {
                if view is PinnedHeaderSurface.Surface {
                    origin = .header
                    break
                }
                if let list = view as? UIScrollView, list.isScrollEnabled,
                   list.contentOffset.y + list.adjustedContentInset.top > 1 {
                    origin = .scrolled
                    break
                }
                ancestor = view.superview
            }
            return true
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let motion = pan.velocity(in: nil)
            guard abs(motion.y) > abs(motion.x) else { return false }
            return !expanded || (origin != .scrolled && motion.y > 0)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            // Let the card claim a downward pull from the top before the
            // list starts bouncing inside the moving card. Upward scrolling
            // and drags below the top pass through via gestureRecognizerShouldBegin.
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }
}
