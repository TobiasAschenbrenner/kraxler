import SwiftUI

extension View {
    /// Reserve the header once. Content can soften underneath it without
    /// changing the title, button positions or scroll insets as it moves.
    func scrollingCardHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        let bar = VStack(spacing: 0, content: header)
            // Blank space must accept drags without enlarging Close's hit area.
            .background { Color.clear.contentShape(Rectangle()).accessibilityHidden(true) }
        return safeAreaBar(edge: .top, spacing: 0) { bar }
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}
