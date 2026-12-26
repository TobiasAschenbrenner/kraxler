import SwiftUI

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
        .buttonStyle(KraxlerIconButtonStyle(inCard: true))
        .accessibilityLabel("Back")
    }
}

struct CardCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
        }
        .buttonStyle(KraxlerIconButtonStyle(inCard: true))
        .accessibilityLabel("Close")
    }
}
