import SwiftUI
import UIKit

enum CardMenuAnchor {
    case camera, area, row, lastRow

    // Measure from the visible circle or pill, independent of the hit area.
    var diameter: CGFloat {
        switch self {
        case .camera, .row, .lastRow: 32
        case .area: 62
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

/// The visible label is the source of the system menu transition. A transparent
/// control over a separate glass button leaves both visible during dismissal.
struct CardMenu<Label: View>: UIViewRepresentable {
    let anchor: CardMenuAnchor
    let name: String
    let identifier: String
    var value: String?
    let actions: [UIAction]
    @ViewBuilder let label: () -> Label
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
        button.setLabel(UIHostingConfiguration { label() }.margins(.all, 0))
        button.accessibilityLabel = name
        button.accessibilityValue = value
        button.accessibilityIdentifier = identifier
        button.isEnabled = isEnabled
        button.menu = UIMenu(children: actions)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CardMenuButton, context: Context) -> CGSize? {
        let side = anchor == .area ? 56 : KraxlerDesign.controlSize
        return CGSize(width: side, height: side)
    }
}

// UIButton's primary menu covers its label on iOS 26. A direct UIControl
// retains the system interaction and honors the custom attachment point.
final class CardMenuButton: UIControl {
    var anchor: CardMenuAnchor = .row
    var menu: UIMenu?
    private var source: (UIView & UIContentView)?

    func setLabel(_ configuration: some UIContentConfiguration) {
        if let source {
            source.configuration = configuration
            return
        }
        let view = configuration.makeContentView()
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        addSubview(view)
        source = view
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?
    ) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        setSourceVisible(false, with: animator)
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?
    ) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        setSourceVisible(true, with: animator)
    }

    private func setSourceVisible(_ visible: Bool, with animator: UIContextMenuInteractionAnimating?) {
        guard let source else { return }
        let alpha: CGFloat = visible ? 1 : 0
        if let animator {
            animator.addAnimations { source.alpha = alpha }
        } else {
            source.alpha = alpha
        }
    }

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
