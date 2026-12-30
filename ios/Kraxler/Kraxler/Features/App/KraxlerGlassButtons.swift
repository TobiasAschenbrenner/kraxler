import SwiftUI

extension View {
    func cardActionLabel() -> some View {
        font(.headline)
            .frame(maxWidth: .infinity, minHeight: KraxlerDesign.cardPillHeight)
            .contentShape(Capsule())
    }
}

struct CardPrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label.cardActionLabel()
        if isEnabled {
            label
                .foregroundStyle(KraxlerDesign.cardActionLabel)
                .background {
                    if reduceTransparency {
                        Capsule().fill(KraxlerDesign.cardActionFill)
                    } else {
                        softGlass
                    }
                }
        } else {
            // Keep underlying content from showing through a disabled action.
            label
                .foregroundStyle(KraxlerDesign.inactiveCardActionLabel)
                .background(KraxlerDesign.inactiveCardActionFill, in: .capsule)
        }
    }

    // Stretch only the paint. Scaling the views would also enlarge the button's
    // accessibility frame beyond the visible capsule.
    private var softGlass: some View {
        GeometryReader { proxy in
            let highlights = CGRect(origin: .zero, size: proxy.size)
                .insetBy(dx: 0, dy: -proxy.size.height / 2)
            Capsule()
                .fill(LinearGradient(stops: [
                    .init(color: .white.opacity(0.16), location: 0),
                    .init(color: .clear, location: 0.24),
                    .init(color: .clear, location: 0.58),
                    .init(color: .blue.opacity(0.16), location: 0.84),
                    .init(color: .cyan.opacity(0.18), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                .fill(EllipticalGradient(
                    colors: [.white.opacity(0.62), .white.opacity(0.18), .clear],
                    center: UnitPoint(x: 0.13, y: 0.21),
                    endRadiusFraction: 0.32
                ).in(highlights))
                .fill(EllipticalGradient(
                    colors: [.white.opacity(0.68), Color(red: 0.58, green: 0.95, blue: 1).opacity(0.32), .clear],
                    center: UnitPoint(x: 0.93, y: 0.81),
                    endRadiusFraction: 0.34
                ).in(highlights))
        }
        .glassEffect(.regular.tint(KraxlerDesign.cardActionFill.opacity(0.78)).interactive(),
                     in: .capsule)
    }
}

struct KraxlerIconButtonStyle: ButtonStyle {
    var foregroundStyle: Color = KraxlerDesign.actionColor
    var inCard = false

    func makeBody(configuration: Configuration) -> some View {
        let diameter = inCard ? KraxlerDesign.cardButtonDiameter : KraxlerDesign.controlSize
        configuration.label
            .font(inCard ? .system(size: KraxlerDesign.cardIconSize, weight: .medium) : KraxlerDesign.controlIcon)
            .foregroundStyle(foregroundStyle)
            .frame(width: diameter, height: diameter)
            .glassEffect(.regular.interactive(), in: .circle)
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            .contentShape(Circle())
    }
}

struct KraxlerPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? KraxlerDesign.actionColor : Color.secondary)
            .padding(.horizontal, KraxlerDesign.sectionSpacing)
            .frame(minWidth: KraxlerDesign.pillWidth, minHeight: KraxlerDesign.cardButtonDiameter)
            .glassEffect(.regular.interactive(isEnabled), in: .capsule)
            .frame(minHeight: KraxlerDesign.controlSize)
            .contentShape(Capsule())
    }
}

/// Text actions inside a row or form. Keep the whole row height tappable.
struct KraxlerLinkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isEnabled ? KraxlerDesign.actionColor : Color.secondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct CardBackButton: View {
    @Environment(\.cardBackAction) private var back

    var body: some View {
        Button { back?() } label: {
            Image(systemName: "chevron.backward")
        }
        .buttonStyle(KraxlerIconButtonStyle(foregroundStyle: .primary, inCard: true))
        .accessibilityLabel("Back")
    }
}

struct CardCloseButton: View {
    var identifier = "Close"
    var label: LocalizedStringKey = "Close"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
        }
        .buttonStyle(KraxlerIconButtonStyle(foregroundStyle: .primary, inCard: true))
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}
