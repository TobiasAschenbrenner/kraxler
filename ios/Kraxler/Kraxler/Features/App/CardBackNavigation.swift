import SwiftUI
import UIKit

extension View {
    /// Stack destinations let iOS track, finish and cancel the swipe. A local
    /// step (such as onboarding) has no previous controller to reveal.
    func cardBackNavigation(enabled: Bool = true, local: Bool = false,
                            leaving: Binding<Bool>? = nil, action: (() -> Void)? = nil) -> some View {
        modifier(CardBackNavigation(enabled: enabled, local: local, leaving: leaving, action: action))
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

nonisolated enum CardBackPhase {
    case idle, dragging, cancelling
}

private struct CardBackNavigation: ViewModifier {
    let enabled: Bool
    let local: Bool
    let leaving: Binding<Bool>?
    let action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var backPhase = CardBackPhase.idle

    func body(content: Content) -> some View {
        if enabled {
            let back = action.map(CardBackAction.custom) ?? .pop(dismiss)
            content
                // Empty states have no scroll view to receive a drag in the margins.
                .contentShape(Rectangle())
                .environment(\.cardBackAction, back)
                .background {
                    if !local {
                        CardInteractivePop(leaving: leaving, backPhase: $backPhase)
                            .allowsHitTesting(false)
                    }
                }
                .transformPreference(CardNavigationControls.self) { controls in
                    controls?.backPhase = backPhase
                }
                .gesture(CardBackSwipe(back: back, enabled: local))
        } else {
            content.environment(\.cardBackAction, nil)
        }
    }
}

struct CardPageOutline {
    let height: CGFloat
    let floating: Bool

    func path(in container: UIView, topInset: CGFloat) -> CGPath {
        // Navigation pages can extend under the status bar and below the floating card.
        var rect = container.bounds
        rect.origin.y += topInset
        rect.size.height = min(height, max(0, rect.height - topInset))

        var bottom: CGFloat = 0
        if floating {
            // Attach first. A detached view resolves the concentric radius to its minimum.
            let guide = UIView(frame: rect)
            container.addSubview(guide)
            guide.cornerConfiguration = .uniformEdges(
                topRadius: .fixed(KraxlerDesign.cardTopRadius),
                bottomRadius: .containerConcentric(minimum: KraxlerDesign.minimumCardBottomRadius)
            )
            bottom = guide.effectiveRadius(corner: .bottomLeft)
            guide.removeFromSuperview()
        }
        return UnevenRoundedRectangle(topLeadingRadius: KraxlerDesign.cardTopRadius,
                                      bottomLeadingRadius: bottom, bottomTrailingRadius: bottom,
                                      topTrailingRadius: KraxlerDesign.cardTopRadius)
            .path(in: rect).cgPath
    }
}

/// Hiding the navigation bar also disables the standard pop gestures. Scope
/// the override to the visible card so another stack keeps its own behavior.
private struct CardInteractivePop: UIViewControllerRepresentable {
    let leaving: Binding<Bool>?
    @Binding var backPhase: CardBackPhase
    @Environment(\.cardPageOutline) private var outline

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.outline = outline
        controller.leaving = leaving
        controller.backPhase = $backPhase
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.restore()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private struct Original {
            weak var recognizer: UIGestureRecognizer?
            weak var delegate: UIGestureRecognizerDelegate?
            let enabled: Bool
        }
        private var originals: [Original] = []
        var outline: CardPageOutline?
        var leaving: Binding<Bool>?
        var backPhase: Binding<CardBackPhase>?

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            // SwiftUI can insert this child without animation during an
            // animated push. Follow the parent stack's transition instead.
            roundMovingPage(.to)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            roundMovingPage(.from)
            // Floating controls belong to the outer card, outside UIKit's slide.
            guard let transitionCoordinator, transitionCoordinator.isInteractive else { return }
            leaving?.wrappedValue = true
            backPhase?.wrappedValue = .dragging
            // A paused drag may still have the outgoing Save or Clear under
            // Close. Reveal new controls when UIKit starts settling the page.
            transitionCoordinator.notifyWhenInteractionChanges { [weak self] context in
                self?.backPhase?.wrappedValue = context.isCancelled ? .cancelling : .idle
            }
        }

        // Reversing an interactive swipe can expose either edge of the page.
        private func roundMovingPage(_ key: UITransitionContextViewKey) {
            guard let outline, let transition = transitionCoordinator else { return }
            if transition.isInteractive {
                // A back swipe may still cancel, leaving the stack intact.
                guard key == .from else { return }
            } else {
                // A push keeps its source on the stack. A Back tap removes it.
                guard let navigationController, let from = transition.viewController(forKey: .from),
                      transition.viewController(forKey: .to) === navigationController.topViewController
                else { return }
                let pushing = navigationController.viewControllers.contains(from)
                guard key == (pushing ? .to : .from) else { return }
            }

            let mask = CAShapeLayer()
            weak var surface: UIView?
            transition.animate(alongsideTransition: { context in
                guard let page = context.view(forKey: key) else { return }
                var moving = page
                while let parent = moving.superview, parent !== context.containerView {
                    moving = parent
                }
                guard moving.superview === context.containerView, moving.layer.mask == nil else { return }
                surface = moving
                mask.frame = moving.bounds
                mask.path = outline.path(in: context.containerView, topInset: page.safeAreaInsets.top)
                moving.layer.mask = mask
            }, completion: { _ in
                // UIKit can reuse the same view after a cancelled swipe.
                if surface?.layer.mask === mask { surface?.layer.mask = nil }
            })
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            // UIKit calls this again when the drag is cancelled.
            if backPhase?.wrappedValue != .idle { backPhase?.wrappedValue = .idle }
            if leaving?.wrappedValue == true { leaving?.wrappedValue = false }
            guard let navigationController, navigationController.viewControllers.count > 1 else { return }
            // Keep UIKit's interactive progress and cancellation for both
            // the screen edge and a drag starting in the card body.
            for gesture in [navigationController.interactivePopGestureRecognizer,
                            navigationController.interactiveContentPopGestureRecognizer].compactMap({ $0 })
                where gesture.delegate !== self {
                originals.append(Original(recognizer: gesture, delegate: gesture.delegate, enabled: gesture.isEnabled))
                gesture.delegate = self
                gesture.isEnabled = true
            }
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            restore()
        }

        func restore() {
            for original in originals {
                guard let gesture = original.recognizer, gesture.delegate === self else { continue }
                gesture.delegate = original.delegate
                gesture.isEnabled = original.enabled
            }
            originals.removeAll()
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            recognizer === navigationController?.interactivePopGestureRecognizer
                || CardBackTouch.accepts(touch, in: recognizer.view)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            if let pan = gestureRecognizer as? UIPanGestureRecognizer {
                let speed = pan.velocity(in: nil)
                guard speed.x > abs(speed.y) else { return false }
            }
            return navigationController.viewControllers.count > 1 && navigationController.transitionCoordinator == nil
        }
    }
}

// Let controls that already use a horizontal drag keep that interaction.
private enum CardBackTouch {
    @MainActor static func accepts(_ touch: UITouch, in container: UIView?) -> Bool {
        var ancestor = touch.view
        while let view = ancestor, view !== container {
            if view is UITextInput || view is UISlider || view is UISegmentedControl { return false }
            if let scroll = view as? UIScrollView, scroll.isScrollEnabled {
                let insets = scroll.adjustedContentInset
                if scroll.alwaysBounceHorizontal ||
                    scroll.contentSize.width + insets.left + insets.right > scroll.bounds.width + 1 {
                    return false
                }
            }
            ancestor = view.superview
        }
        return true
    }
}

private struct CardBackSwipe: UIGestureRecognizerRepresentable {
    let back: CardBackAction
    let enabled: Bool

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.isEnabled = enabled
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        pan.isEnabled = enabled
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
            CardBackTouch.accepts(touch, in: recognizer.view)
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
