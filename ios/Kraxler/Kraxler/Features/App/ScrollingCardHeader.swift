import SwiftUI

extension View {
    func scrollingCardHeader<Header: View>(
        compact: Bool? = nil, showsMaterial: Bool = true, @ViewBuilder _ header: () -> Header
    ) -> some View {
        modifier(ScrollingCardHeader(header: header(), compact: compact, showsMaterial: showsMaterial))
    }
}

private struct ScrollingCardHeader<Header: View>: ViewModifier {
    let header: Header
    let compact: Bool?
    let showsMaterial: Bool
    @State private var expandedHeight: CGFloat?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isMapCardExpanded) private var expanded
    @State private var contentUnderBar = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, underBar in
                contentUnderBar = underBar
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) { header }
                    .frame(maxWidth: .infinity)
                    .background {
                        // Allow drags in gaps without enlarging the close button.
                        Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
                        if expanded && showsMaterial && contentUnderBar {
                            Rectangle()
                                .fill(.ultraThinMaterial)
                                .opacity(0.9)
                                .overlay(KraxlerDesign.cardBackground.opacity(reduceTransparency ? 1 : 0.1))
                                .overlay(alignment: .bottom) { Divider() }
                                .allowsHitTesting(false)
                                .transition(.opacity)
                        }
                    }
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
