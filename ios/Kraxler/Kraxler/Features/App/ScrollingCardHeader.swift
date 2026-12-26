import SwiftUI

extension EnvironmentValues {
    @Entry var cardTitleIsInline = false
}

extension View {
    func scrollingCardHeader<Header: View>(
        @ViewBuilder _ header: @escaping (_ inline: Bool) -> Header
    ) -> some View {
        modifier(ScrollingCardHeader(header: header))
    }
}

/// Keep the controls at a stable height. As the large title scrolls under
/// the bar, the system softens the rows and the inline title takes over.
private struct ScrollingCardHeader<Header: View>: ViewModifier {
    let header: (Bool) -> Header

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var titleTravel: CGFloat = 34
    @State private var inline = false

    func body(content: Content) -> some View {
        content
            .environment(\.cardTitleIsInline, inline)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > titleTravel
            } action: { _, value in
                inline = value
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0) { header(inline) }
                    // Keep the empty bar draggable without expanding a lone
                    // Close button's accessibility frame to the entire header.
                    .background { Color.clear.contentShape(Rectangle()).accessibilityHidden(true) }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: inline)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}
