import SwiftUI

extension View {
    func scrollingCardHeader<Header: View>(
        reserving height: CGFloat? = nil, @ViewBuilder _ header: () -> Header
    ) -> some View {
        modifier(ScrollingCardHeader(header: header(), reservedHeight: height))
    }
}

private struct ScrollingCardHeader<Header: View>: ViewModifier {
    let header: Header
    let reservedHeight: CGFloat?
    @State private var contentUnderBar = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, underBar in
                contentUnderBar = underBar
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0) { header }
                    .frame(maxWidth: .infinity)
                    .background {
                        // Allow drags in gaps without enlarging the close button.
                        Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
                        if contentUnderBar {
                            Rectangle()
                                .fill(.ultraThinMaterial)
                                .overlay(KraxlerDesign.cardBackground.opacity(0.35))
                                .overlay(alignment: .bottom) { Divider() }
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: reservedHeight, alignment: .top)
            }
            .scrollEdgeEffectHidden(for: .top)
    }
}
