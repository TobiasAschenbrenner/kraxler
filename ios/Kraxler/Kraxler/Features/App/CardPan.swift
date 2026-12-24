import SwiftUI
import UIKit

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
        let distance = pan.translation(in: nil).y
        switch pan.state {
        case .began, .changed:
            onMove(distance)
        case .ended:
            let momentum = pan.velocity(in: nil).y * 0.12
            onEnd(abs(distance) < 48 ? distance + momentum : distance)
        case .failed, .cancelled:
            onEnd(0)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var expanded = false
        private var startedAtTop = true

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            startedAtTop = true
            var ancestor = touch.view
            while let view = ancestor, view !== recognizer.view {
                if let list = view as? UIScrollView, list.isScrollEnabled,
                   list.contentOffset.y + list.adjustedContentInset.top > 1 {
                    startedAtTop = false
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
            return !expanded || (startedAtTop && motion.y > 0)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
