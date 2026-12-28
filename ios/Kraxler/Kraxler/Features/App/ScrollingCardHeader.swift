import SwiftUI

extension EnvironmentValues {
    @Entry var cardTitlePosition = CardTitlePosition()
}

// Keep the title independent of the height of any accessory below it.
// In Library, for example, the picker can reappear halfway down a list.
nonisolated struct CardTitlePosition: Equatable {
    static let handoff: CGFloat = 10
    let compact: Bool
    let lift: CGFloat
    let centersTitle: Bool

    init(geometry: ScrollGeometry, centersTitle: Bool) {
        self.init(offset: geometry.contentOffset.y + geometry.contentInsets.top, centersTitle: centersTitle)
    }

    init(offset: CGFloat = 0, centersTitle: Bool = false) {
        // The large title can lift a few points before the compact bar
        // takes over. The glass and its divider belong to that compact bar.
        compact = centersTitle ? offset >= Self.handoff : offset > 1
        self.centersTitle = centersTitle
        lift = centersTitle ? min(Self.handoff, max(0, offset)) : 0
    }
}

extension View {
    func scrollingCardHeader<Header: View>(
        compact: Bool? = nil, showsMaterial: Bool = true, centersTitle: Bool = false,
        @ViewBuilder _ header: () -> Header
    ) -> some View {
        modifier(ScrollingCardHeader(header: header(), compact: compact,
                                     showsMaterial: showsMaterial, centersTitle: centersTitle))
    }
}

struct CardHeaderMaterial: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .opacity(0.9)
            .overlay(KraxlerDesign.cardBackground.opacity(reduceTransparency ? 1 : 0.1))
            .overlay(alignment: .bottom) { Divider() }
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}

private struct ScrollingCardHeader<Header: View>: ViewModifier {
    let header: Header
    let compact: Bool?
    let showsMaterial: Bool
    let centersTitle: Bool
    @State private var expandedHeight: CGFloat?
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = CardTitlePosition()

    func body(content: Content) -> some View {
        let title = expanded ? position : CardTitlePosition()
        let pinned = showsMaterial && title.compact
        content
            .onScrollGeometryChange(for: CardTitlePosition.self) { geometry in
                CardTitlePosition(geometry: geometry, centersTitle: centersTitle)
            } action: { _, next in
                position = next
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) { header }
                    .environment(\.cardTitlePosition, title)
                    .frame(maxWidth: .infinity)
                    .background {
                        // Allow drags in gaps without enlarging the close button.
                        if showsMaterial {
                            Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
                            if pinned { CardHeaderMaterial() }
                        }
                    }
                    .animation(KraxlerDesign.headerAnimation(compacting: pinned, reduceMotion: reduceMotion),
                               value: pinned)
                    // A collapsing header must keep the original list inset.
                    // Measuring the compact bar back into the list would change
                    // its offset and can repeatedly reverse the collapse.
                    .onGeometryChange(for: CGFloat?.self) { proxy in
                        compact == false ? proxy.size.height : nil
                    } action: { height in
                        if let height { expandedHeight = height }
                    }
                    .frame(height: compact == true ? expandedHeight : nil, alignment: .top)
            }
            .scrollEdgeEffectHidden(for: .top)
    }
}
