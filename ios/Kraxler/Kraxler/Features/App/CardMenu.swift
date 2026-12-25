import SwiftUI
import UIKit

/// Keep the glass, symbol and tap size of the SwiftUI label. UIKit owns
/// presentation, dismissal, action ordering and the opening animation.
struct CardMenu<Label: View>: View {
    let anchor: CardMenuAnchor
    let name: String
    let identifier: String
    var value: String?
    let actions: [UIAction]
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .accessibilityHidden(true)
            .overlay {
                NativeMenu(anchor: anchor, name: name, identifier: identifier, value: value, actions: actions)
            }
    }
}

enum CardMenuAnchor {
    case camera, area, row, lastRow

    // Measure from the visible circle or pill, independent of the hit area.
    var diameter: CGFloat {
        switch self {
        case .camera: 32
        case .area: 62
        case .row, .lastRow: 24
        }
    }
}

enum MenuPlacement {
    static let spacing: CGFloat = 8

    static func attachment(
        in bounds: CGRect, diameter: CGFloat, below: CGFloat, above: CGFloat,
        preferAbove: Bool, menuHeight: CGFloat
    ) -> CGPoint {
        let inset = diameter / 2 + spacing
        let needed = menuHeight + inset
        let opensAbove = above >= needed ? (preferAbove || below < needed)
            : below < needed && above > below
        return CGPoint(x: bounds.midX, y: bounds.midY + (opensAbove ? -inset : inset))
    }
}

private struct NativeMenu: UIViewRepresentable {
    let anchor: CardMenuAnchor
    let name: String
    let identifier: String
    let value: String?
    let actions: [UIAction]
    @Environment(\.isEnabled) private var isEnabled

    func makeUIView(context: Context) -> CardMenuButton {
        let button = CardMenuButton(frame: .zero)
        button.showsMenuAsPrimaryAction = true
        button.isContextMenuInteractionEnabled = true
        button.accessibilityTraits = .button
        button.isAccessibilityElement = true
        return button
    }

    func updateUIView(_ button: CardMenuButton, context: Context) {
        button.anchor = anchor
        button.accessibilityLabel = name
        button.accessibilityValue = value
        button.accessibilityIdentifier = identifier
        button.isEnabled = isEnabled
        button.menu = UIMenu(children: actions)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CardMenuButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

// UIButton's primary menu covers its label on iOS 26. A direct UIControl
// retains the system interaction and honors the custom attachment point.
private final class CardMenuButton: UIControl {
    var anchor: CardMenuAnchor = .row
    var menu: UIMenu?

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let menu else { return nil }
        let configuration = UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
        configuration.preferredMenuElementOrder = .fixed
        return configuration
    }

    override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
        guard let window else { return super.menuAttachmentPoint(for: configuration) }
        let visible = window.bounds.inset(by: window.safeAreaInsets)
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
        let line = max(44, UIFont.preferredFont(forTextStyle: .body).lineHeight + 20)
        let lowRow = anchor == .lastRow && center.y > visible.midY
        return MenuPlacement.attachment(
            in: bounds, diameter: anchor.diameter,
            below: visible.maxY - center.y, above: center.y - visible.minY,
            preferAbove: anchor == .area || lowRow,
            menuHeight: CGFloat(menu?.children.count ?? 2) * line + 24
        )
    }
}
