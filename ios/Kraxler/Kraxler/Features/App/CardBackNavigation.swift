import SwiftUI
import UIKit

extension View {
    /// A card opts in only when it has a Back button. The button and the
    /// leading-edge gesture use the same local destination, even outside a stack.
    func cardBackNavigation(enabled: Bool = true, action: (() -> Void)? = nil) -> some View {
        modifier(CardBackNavigation(enabled: enabled, action: action))
    }
}

enum CardBackAction {
    case pop(DismissAction)
    case custom(() -> Void)

    @MainActor func callAsFunction() {
        switch self {
        case .pop(let dismiss): dismiss()
        case .custom(let action): action()
        }
    }
}

extension EnvironmentValues {
    @Entry var cardBackAction: CardBackAction?
}

private struct CardBackNavigation: ViewModifier {
    let enabled: Bool
    let action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        if enabled {
            let back = action.map(CardBackAction.custom) ?? .pop(dismiss)
            content
                // Empty states have no scroll view to receive a drag in the margins.
                .contentShape(Rectangle())
                .environment(\.cardBackAction, back)
                .gesture(CardBackSwipe(back: back))
        } else {
            content.environment(\.cardBackAction, nil)
        }
    }
}

private struct CardBackSwipe: UIGestureRecognizerRepresentable {
    let back: CardBackAction

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard pan.state == .ended else { return }
        let delta = pan.translation(in: nil)
        let speed = pan.velocity(in: nil).x
        guard delta.x > abs(delta.y), speed > -100 else { return }
        if delta.x >= 64 || (delta.x >= 26 && speed > 470) { back() }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Include the eight-point outer inset of a half card in this limit.
            touch.location(in: nil).x <= 32
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return velocity.x > 1.4 * abs(velocity.y)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }
}
