import SwiftUI
import UIKit

private struct CardInputFocus<Value: Hashable>: ViewModifier {
    let focus: FocusState<Value>.Binding
    let inactive: Value
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.mapCardActions) private var cardActions

    func body(content: Content) -> some View {
        content
            .onChange(of: focus.wrappedValue) { _, value in
                if value != inactive && !expanded { cardActions?.expand() }
            }
            .onChange(of: expanded) { _, full in
                if !full { focus.wrappedValue = inactive }
            }
    }
}

extension View {
    func cardInputFocus<Value>(_ focus: FocusState<Value>.Binding, inactive: Value) -> some View {
        modifier(CardInputFocus(focus: focus, inactive: inactive))
    }

    /// Apply to the whole input, including its clear or reveal button.
    func dismissKeyboardOnOutsideTap(when focused: Bool) -> some View {
        background {
            if focused {
                ActiveInputBounds().allowsHitTesting(false)
            }
        }
    }
}

private struct ActiveInputBounds: UIViewRepresentable {
    func makeUIView(context: Context) -> Boundary { Boundary() }
    func updateUIView(_ view: Boundary, context: Context) {}

    // Observe taps only while the field is focused. A window-level recognizer
    // also sees empty space in a Form and taps outside a scrolling card.
    final class Boundary: UIView, UIGestureRecognizerDelegate {
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(endEditingOutside))

        override func didMoveToWindow() {
            super.didMoveToWindow()
            tap.view?.removeGestureRecognizer(tap)
            tap.cancelsTouchesInView = false
            tap.delegate = self
            window?.addGestureRecognizer(tap)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !bounds.contains(touch.location(in: self)) else { return false }
            // Let another text field take focus directly, without hiding the keyboard.
            var ancestor = touch.view
            while let view = ancestor {
                if view is UITextInput { return false }
                ancestor = view.superview
            }
            return true
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }

        @objc private func endEditingOutside() {
            window?.endEditing(false)
        }
    }
}
