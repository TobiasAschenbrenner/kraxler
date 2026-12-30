import SwiftUI

struct KraxlerCard<Content: View>: View {
    let identifier: String
    let heightFraction: CGFloat
    @Binding var isExpanded: Bool
    @Binding var translation: CGFloat
    let onDismiss: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mapBackdropBlur) private var backdropBlur

    var body: some View {
        GeometryReader { available in
            GeometryReader { screen in
                let top = available.safeAreaInsets.top
                let height = screen.size.height - top
                let inset = max(0, height - available.size.height)
                // At the exact safe-area boundary NavigationStack extends under
                // the status bar. Keep it detached throughout the drag and snap.
                let clearance: CGFloat = top > 0 ? 1 : 0
                panel(height: height, topClearance: clearance, bottomInset: max(inset, available.safeAreaInsets.bottom))
                    .environment(\.mapCardWidth, screen.size.width)
            }
            .ignoresSafeArea(.all, edges: .vertical)
        }
        .accessibilityAction(.escape, onDismiss)
    }

    private func panel(height availableHeight: CGFloat, topClearance: CGFloat, bottomInset: CGFloat) -> some View {
        let height = availableHeight - topClearance
        let half = availableHeight * heightFraction
        let travel = (isExpanded ? height : half) - translation
        let progress = min(1, max(0, (travel - half) / max(1, height - half)))
        let margin = KraxlerDesign.halfCardInset * (1 - progress)
        let panelHeight = min(height, max(half, travel)) - margin
        let minContentHeight = max(0, half - max(KraxlerDesign.halfCardInset, bottomInset))
        let maxContentHeight = max(minContentHeight, height - bottomInset)

        return content
            // Let scrolling content run to the physical card edge. Reserve the
            // home indicator and keyboard inside the scrollable safe area.
            .safeAreaPadding(.bottom, max(0, bottomInset - margin))
            .environment(\.mapCardContentHeights, minContentHeight...maxContentHeight)
            .environment(\.isMapCardExpanded, isExpanded)
            .environment(\.mapCardBottomInset, bottomInset)
            .environment(\.cardPageOutline, CardPageOutline(height: panelHeight, floating: margin > 0))
            .geometryGroup()
            .frame(maxWidth: .infinity)
            .frame(height: panelHeight, alignment: .top)
            .overlayPreferenceValue(CardNavigationControls.self) { controls in
                CardNavigationOverlay(controls: controls)
                    .accessibilityHidden(backdropBlur > 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            // Blur only the contents. Blurring the solid backing also fades its
            // outer pixels, letting the map show through a full-height card.
            .blur(radius: backdropBlur)
            .modifier(CardSurface(inset: margin))
            .gesture(CardPan(isExpanded: isExpanded, onMove: { translation = $0 }, onEnd: settle))
            .overlay(alignment: .top) { grabber.blur(radius: backdropBlur) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier + "-panel")
            .padding([.horizontal, .bottom], margin)
            // NavigationStack can lay out a frame behind a live resize. Anchor
            // actions to the outer edges but let them travel with dismissal.
            .overlayPreferenceValue(CardActionPreference.self) { actions in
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

// Animate the inset, not the corner radius. This also follows intermediate
// frames of a tap or release, when the target inset is already zero.
struct CardSurface: ViewModifier, Animatable {
    @Environment(\.displayScale) private var displayScale
    var inset: CGFloat

    var animatableData: CGFloat {
        get { inset }
        set { inset = newValue }
    }

    // At a fractional pixel the straight edges already cover part of the map.
    // Cover the same fraction at the corners, even during a spring's tail.
    func cornerCoverage(scale: CGFloat) -> CGFloat {
        min(1, max(0, 1 - inset * scale))
    }

    func body(content: Content) -> some View {
        let shape = ConcentricRectangle(
            uniformTopCorners: .fixed(KraxlerDesign.cardTopRadius),
            uniformBottomCorners: inset > 0 ? .concentric(minimum: .fixed(KraxlerDesign.minimumCardBottomRadius)) : .fixed(0)
        )
        let progress = min(1, max(0, 1 - inset / KraxlerDesign.halfCardInset))
        let opacity = 0.18 + 0.82 * progress
        let backing = KraxlerDesign.screenBackground.mix(with: KraxlerDesign.cardBackground, by: progress)
        content
            .environment(\.cardExpansion, progress)
            .clipShape(shape)
            .background {
                Color.clear.glassEffect(.regular, in: shape)
                    .overlay(shape.fill(backing.opacity(opacity)))
                // Cover the glass rim too. Making this a separate shape keeps
                // the glass concentric with the display while the card floats.
                UnevenRoundedRectangle(topLeadingRadius: KraxlerDesign.cardTopRadius,
                                       topTrailingRadius: KraxlerDesign.cardTopRadius)
                    .fill(KraxlerDesign.cardBackground.opacity(cornerCoverage(scale: displayScale)))
            }
            .contentShape(shape)
    }
}

// NavigationStack can finish resizing before the card. Keep empty messages
// centered using the same progress as the card surface.
struct CardEmptyStateFrame: ViewModifier {
    let isEmpty: Bool
    @Environment(\.mapCardContentHeights) private var heights
    @Environment(\.cardExpansion) private var expansion

    private var cardHeight: CGFloat? {
        guard isEmpty, let heights, let expansion else { return nil }
        return heights.lowerBound + (heights.upperBound - heights.lowerBound) * expansion
    }

    func body(content: Content) -> some View {
        content
            .frame(height: cardHeight, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

extension View {
    func cardPageBackground() -> some View {
        containerBackground(for: .navigation) { CardPageBackground() }
    }
}

// A transparent page exposes the shadow behind the navigation stack
// until the back animation finishes. Keep the glass on the outer card
// during resizing and give only fully expanded pages a solid backing.
private struct CardPageBackground: View {
    @Environment(\.cardExpansion) private var expansion

    var body: some View {
        (expansion == 1 ? KraxlerDesign.cardBackground : Color.clear)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

// The visible destination supplies its floating action. Only the outer card positions it.
nonisolated enum CardAction: View {
    case area(AreaActionPill)
    case route(RouteMapTarget, leaving: Binding<Bool>)
    case filters(FilterApplyButton)

    @MainActor @ViewBuilder var body: some View {
        switch self {
        case .area(let pill): pill
        case .filters(let button): button
        case .route(let target, let leaving):
            // A navigation stack retains the outgoing preference during Back.
            // Observe the route directly so its fixed pill vanishes immediately.
            if !leaving.wrappedValue { ShowOnMapButton(target: target) }
        }
    }
}

nonisolated struct CardActionPreference: PreferenceKey {
    static var defaultValue: CardAction? { nil }

    static func reduce(value: inout CardAction?, nextValue: () -> CardAction?) {
        value = nextValue() ?? value
    }
}

struct MapCardActions {
    let expand: () -> Void
    let showOnMap: (RouteMapTarget) -> Void
    let clearMapFocus: (RouteMapTarget) -> Void
}

extension EnvironmentValues {
    // Stable across a drag, including the floating card's side margins.
    @Entry var mapCardWidth: CGFloat?
    @Entry var mapCardContentHeights: ClosedRange<CGFloat>?
    @Entry var cardPageOutline: CardPageOutline?
    @Entry var mapCardBottomInset: CGFloat = 0
    @Entry var isMapCardExpanded = true
    @Entry var mapBackdropBlur: CGFloat = 0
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

// The card's safe area changes during a drag. Keep the list drawing to the
// edge and reserve the stable home indicator clearance after the last row.
private struct CardListBottomEdge: ViewModifier {
    @Environment(\.mapCardBottomInset) private var bottomInset
    let clearance: CGFloat

    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, bottomInset + clearance, for: .scrollContent)
            .ignoresSafeArea(.container, edges: .bottom)
    }
}

extension View {
    func cardListBottomEdge(clearance: CGFloat = 0) -> some View {
        modifier(CardListBottomEdge(clearance: clearance))
    }

    func cardScrolling(firstRow: String? = nil) -> some View {
        modifier(CardScrolling(firstRow: firstRow))
    }
}
