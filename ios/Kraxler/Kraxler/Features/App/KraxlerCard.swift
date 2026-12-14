import SwiftUI

struct KraxlerCard<Content: View>: View {
    enum Surface {
        case solid, glass
    }

    let surface: Surface
    let identifier: String
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var translation: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)

                content
                    .overlay(alignment: .top) { grabber }
                    .geometryGroup()
                    .frame(maxWidth: .infinity)
                    .frame(height: height(in: geometry.size.height), alignment: .top)
                    .clipShape(KraxlerDesign.panelShape)
                    .background {
                        background.ignoresSafeArea(.container, edges: [.horizontal, .bottom])
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(identifier + "-panel")
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: isExpanded)
            }
        }
        .presentationBackground(.clear)
        .tint(KraxlerDesign.accent)
        .accessibilityAction(.escape) { dismiss() }
    }

    @ViewBuilder
    private var background: some View {
        switch surface {
        case .solid:
            KraxlerDesign.panelShape.fill(Color(.systemBackground))
        case .glass:
            Color.clear.glassEffect(.regular, in: KraxlerDesign.panelShape)
        }
    }

    private func height(in availableHeight: CGFloat) -> CGFloat {
        let restingHeight = isExpanded ? availableHeight : availableHeight * 0.56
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

    private var resizeGesture: some Gesture {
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
            dismiss()
        }
    }
}
