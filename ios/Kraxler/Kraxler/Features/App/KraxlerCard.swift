import SwiftUI

struct KraxlerCard<Content: View>: View {
    let identifier: String
    let heightFraction: CGFloat
    @Binding var isExpanded: Bool
    @Binding var translation: CGFloat
    let onDismiss: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { available in
            GeometryReader { screen in
                let inset = max(0, screen.size.height - available.size.height)
                panel(height: screen.size.height, bottomInset: max(inset, available.safeAreaInsets.bottom))
            }
            .ignoresSafeArea([.keyboard, .container], edges: .bottom)
        }
        .accessibilityAction(.escape, onDismiss)
    }

    private func panel(height: CGFloat, bottomInset: CGFloat) -> some View {
        let half = height * heightFraction
        let travel = (isExpanded ? height : half) - translation
        let progress = min(1, max(0, (travel - half) / max(1, height - half)))
        let margin = KraxlerDesign.halfCardInset * (1 - progress)
        let shape = ConcentricRectangle(
            uniformTopCorners: .fixed(KraxlerDesign.cardTopRadius),
            uniformBottomCorners: CardCorners.bottom(progress: progress)
        )

        return content
            .padding(.bottom, max(0, bottomInset - margin))
            .environment(\.isMapCardExpanded, isExpanded)
            .geometryGroup()
            .frame(maxWidth: .infinity)
            .frame(height: min(height, max(half, travel)) - margin, alignment: .top)
            .clipShape(shape)
            .background {
                Color.clear.glassEffect(.regular, in: shape)
                    .overlay(shape.fill(KraxlerDesign.cardBackground.opacity(0.18 + 0.82 * progress)))
            }
            .contentShape(shape)
            .gesture(CardPan(isExpanded: isExpanded, onMove: { translation = $0 }, onEnd: settle))
            .overlay(alignment: .top) { grabber }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier + "-panel")
            .padding([.horizontal, .bottom], margin)
            // NavigationStack can lay out a frame behind a live resize. Anchor
            // actions to the outer edges but let them travel with dismissal.
            .overlayPreferenceValue(AreaActionPreference.self) { actions in
                if let actions {
                    actions
                        .transition(.identity)
                        .padding(.bottom, max(KraxlerDesign.halfCardInset, bottomInset))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
            .offset(y: max(0, half - travel))
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(motion, value: isExpanded)
    }

    private var motion: Animation? {
        reduceMotion ? nil : .smooth(duration: 0.28)
    }

    private func settle(_ travel: CGFloat) {
        if travel > 48 {
            collapseOrDismiss()
        } else {
            snap(expanded: isExpanded || travel < -48)
        }
    }

    private func snap(expanded: Bool) {
        withAnimation(motion) {
            translation = 0
            isExpanded = expanded
        }
    }

    private var grabber: some View {
        Capsule()
            .fill(.secondary.opacity(0.45))
            .frame(width: 60, height: 4)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, minHeight: KraxlerDesign.grabberHeight, alignment: .top)
            .contentShape(Rectangle())
            // The grabber is outside the scrolling content's pan recognizer.
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { translation = $0.translation.height }
                    .onEnded { value in
                        let delta = value.translation
                        // A short downward stroke across the slim handle
                        // should dismiss a half card instead of toggling it up.
                        let threshold = KraxlerDesign.grabberHeight / 3
                        if abs(delta.width) >= max(threshold, abs(delta.height)) {
                            snap(expanded: isExpanded)
                        } else if delta.height > threshold {
                            collapseOrDismiss()
                        } else {
                            snap(expanded: delta.height < -threshold || !isExpanded)
                        }
                    }
            )
            .accessibilityAction { isExpanded.toggle() }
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

    private func collapseOrDismiss() {
        if isExpanded {
            snap(expanded: false)
        } else {
            // Keep the release position. Resetting it here springs the panel
            // upward while its removal transition is moving it down.
            onDismiss()
        }
    }
}

enum CardCorners {
    static func bottom(progress: CGFloat) -> Edge.Corner.Style {
        // A zero minimum still follows the physical screen. Interpolate the
        // entire style so both the glass and the clipping mask end square.
        var corner = Edge.Corner.Style.concentric(minimum: .fixed(32))
        corner.animatableData.interpolate(towards: Edge.Corner.Style.fixed(0).animatableData, amount: progress)
        return corner
    }
}

struct MapCardActions {
    let expand: () -> Void
    let showArea: (ClimbingArea) -> Void
}

extension EnvironmentValues {
    @Entry var isMapCardExpanded = true
    @Entry var mapCardActions: MapCardActions?
}

private struct CardScrolling: ViewModifier {
    @Environment(\.isMapCardExpanded) private var expanded
    let firstRow: String?
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        // Lists and forms are backed by collection views. They need a row
        // target, while a regular scroll view supports an absolute edge.
        ScrollViewReader { reader in
            content
                .scrollPosition($position)
                .scrollDisabled(!expanded)
                // A parent may be offscreen when a detail card collapses.
                // Recheck its current height when navigating back to it.
                .onChange(of: expanded, initial: true) { _, isFull in
                    guard !isFull else { return }
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        if let firstRow {
                            // Centering the first item clamps to the start, including
                            // any section title and its margin above the row.
                            reader.scrollTo(firstRow, anchor: .center)
                        } else {
                            position.scrollTo(edge: .top)
                        }
                    }
                }
        }
    }
}

extension View {
    func cardScrolling(firstRow: String? = nil) -> some View {
        modifier(CardScrolling(firstRow: firstRow))
    }
}
