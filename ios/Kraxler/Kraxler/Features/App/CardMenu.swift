import SwiftUI
import UIKit

enum CardMenuAnchor {
    case camera, area, row

    var targetSize: CGFloat {
        self == .area ? 56 : KraxlerDesign.controlSize
    }

    var diameter: CGFloat { self == .area ? targetSize : 32 }

    var iconSize: CGFloat {
        switch self {
        case .camera: 10
        case .area: 24
        case .row: 16
        }
    }
}

/// Let UIKit transition the button itself into its menu. An extra glass
/// background or a simultaneous fade leaves a second circle on dismissal.
struct CardMenu: UIViewRepresentable {
    let anchor: CardMenuAnchor
    let name: String
    let identifier: String
    var value: String?
    let actions: [UIAction]
    let symbol: String
    var tint: Color = KraxlerDesign.actionColor
    @Environment(\.isEnabled) private var isEnabled

    func makeUIView(context: Context) -> CardMenuTarget {
        CardMenuTarget(anchor: anchor)
    }

    func updateUIView(_ target: CardMenuTarget, context: Context) {
        let button = target.button
        if button.symbol != symbol || target.anchor != anchor {
            target.anchor = anchor
            // The download cloud already shares the area action pill's glass.
            var config: UIButton.Configuration = anchor == .area ? .plain() : .glass()
            config.contentInsets = .zero
            config.cornerStyle = .capsule
            // The default glass style recolors template symbols black or white.
            config.image = UIImage(systemName: symbol)?.withTintColor(UIColor(tint), renderingMode: .alwaysOriginal)
            config.preferredSymbolConfigurationForImage = .init(
                pointSize: anchor.iconSize, weight: anchor == .area ? .medium : .semibold
            )
            button.configuration = config
            button.symbol = symbol
        }
        button.accessibilityLabel = name
        button.accessibilityValue = value
        button.accessibilityIdentifier = identifier
        button.isEnabled = isEnabled
        if !button.isHeld {
            button.menu = UIMenu(children: actions)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CardMenuTarget, context: Context) -> CGSize? {
        CGSize(width: anchor.targetSize, height: anchor.targetSize)
    }
}

/// Keep a 48 pt touch target around a 32 pt circle without stretching
/// the glass that the system uses as the transition source.
final class CardMenuTarget: UIView {
    let button = CardMenuButton(frame: .zero)

    var anchor: CardMenuAnchor {
        didSet { setNeedsLayout() }
    }

    init(anchor: CardMenuAnchor) {
        self.anchor = anchor
        super.init(frame: .zero)
        button.showsMenuAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed
        addSubview(button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let diameter = min(anchor.diameter, bounds.width, bounds.height)
        button.frame = CGRect(x: bounds.midX - diameter / 2, y: bounds.midY - diameter / 2,
                              width: diameter, height: diameter)
    }
}

final class CardMenuButton: UIButton {
    var symbol: String?

    // Aim the photo menu below the camera in both card positions.
    override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
        guard let target = superview as? CardMenuTarget, target.anchor == .camera else {
            return super.menuAttachmentPoint(for: configuration)
        }
        return CGPoint(x: bounds.midX, y: bounds.maxY)
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        let config = super.contextMenuInteraction(interaction, configurationForMenuAtLocation: location)
        if config != nil, let target = superview as? CardMenuTarget, target.anchor == .camera {
            // The camera overlaps the portrait by its diameter. Move the menu
            // source only, leaving the full-size image and touch target in place.
            let clearance = bounds.height + 10
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18) {
                self.center.y = target.bounds.midY + clearance
            }
        }
        return config
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?
    ) {
        if let target = superview as? CardMenuTarget, target.anchor == .camera {
            center.y = target.bounds.midY
        }
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
    }

    override var accessibilityFrame: CGRect {
        get {
            guard let superview else { return super.accessibilityFrame }
            return UIAccessibility.convertToScreenCoordinates(superview.bounds, in: superview)
        }
        set { super.accessibilityFrame = newValue }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let superview else { return super.point(inside: point, with: event) }
        return superview.bounds.contains(convert(point, to: superview))
    }
}
