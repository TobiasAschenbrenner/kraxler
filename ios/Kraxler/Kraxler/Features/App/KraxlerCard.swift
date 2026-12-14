import SwiftUI

struct KraxlerCard<Content: View>: View {
    enum Surface {
        case solid, glass
    }

    let surface: Surface
    let identifier: String
    let heightFraction: CGFloat
    var anchorsBelowKeyboard = false
    @Binding var isExpanded: Bool
    let onDismiss: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var translation: CGFloat = 0

    var body: some View {
        GeometryReader { available in
            // Keep the glass on the screen edge. Only the results need to
            // give up space when iOS changes the keyboard safe area.
            GeometryReader { screen in
                let inset = max(0, screen.size.height - available.size.height)
                panel(height: screen.size.height, bottomInset: inset)
            }
            .ignoresSafeArea(anchorsBelowKeyboard ? .keyboard : [], edges: .bottom)
        }
        .accessibilityAction(.escape, onDismiss)
    }

    private func panel(height availableHeight: CGFloat, bottomInset: CGFloat) -> some View {
        content
            .padding(.bottom, bottomInset)
            .environment(\.isMapCardExpanded, isExpanded)
            .environment(\.cardResizeGesture, AnyGesture(resizeGesture))
            .overlay(alignment: .top) { grabber }
            .geometryGroup()
            .frame(maxWidth: .infinity)
            .frame(height: height(in: availableHeight), alignment: .top)
            .clipShape(KraxlerDesign.panelShape)
            .background {
                background.ignoresSafeArea(.container, edges: [.horizontal, .bottom])
            }
            .contentShape(KraxlerDesign.panelShape)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier + "-panel")
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: isExpanded)
    }

    @ViewBuilder
    private var background: some View {
        switch surface {
        case .solid:
            KraxlerDesign.panelShape.fill(KraxlerDesign.cardBackground)
        case .glass:
            Color.clear.glassEffect(.regular, in: KraxlerDesign.panelShape)
        }
    }

    private func height(in availableHeight: CGFloat) -> CGFloat {
        let restingHeight = isExpanded ? availableHeight : availableHeight * heightFraction
        return min(availableHeight, max(200, restingHeight - translation))
    }

    private var grabber: some View {
        Capsule()
            .fill(.secondary.opacity(0.45))
            .frame(width: 44, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: KraxlerDesign.grabberHeight)
            .contentShape(Rectangle())
            .gesture(resizeGesture)
            .onTapGesture { isExpanded.toggle() }
            .accessibilityLabel("Sheet Grabber")
            .accessibilityIdentifier(identifier + "-grabber")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: isExpanded = true
                case .decrement: collapseOrDismiss()
                @unknown default: break
                }
            }
    }

    private var resizeGesture: some Gesture<DragGesture.Value> {
        // The card moves during a drag. Measure travel in screen coordinates.
        DragGesture(coordinateSpace: .global)
            .updating($translation) { value, offset, _ in
                offset = value.translation.height
            }
            .onEnded { value in
                let distance = value.translation.height
                let travel = abs(distance) >= 60 ? distance : value.predictedEndTranslation.height
                if travel < -60 {
                    isExpanded = true
                } else if travel > 100 {
                    collapseOrDismiss()
                }
            }
    }

    private func collapseOrDismiss() {
        if isExpanded {
            isExpanded = false
        } else {
            onDismiss()
        }
    }
}

extension EnvironmentValues {
    @Entry var isMapCardExpanded = true
}

private extension EnvironmentValues {
    @Entry var cardResizeGesture: AnyGesture<DragGesture.Value>? = nil
}

// Only non-scrolling headers opt in. Lists and forms retain their native gestures.
private struct CardResizeArea: ViewModifier {
    @Environment(\.cardResizeGesture) private var resizeGesture

    func body(content: Content) -> some View {
        if let resizeGesture {
            content.contentShape(Rectangle()).simultaneousGesture(resizeGesture)
        } else {
            content
        }
    }
}

extension View {
    func cardResizeArea() -> some View {
        modifier(CardResizeArea())
    }
}
