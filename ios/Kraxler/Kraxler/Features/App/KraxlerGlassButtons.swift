import SwiftUI

struct KraxlerIconButtonStyle: ButtonStyle {
    var foregroundStyle: Color = KraxlerDesign.actionColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KraxlerDesign.controlIcon)
            .foregroundStyle(foregroundStyle)
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

struct KraxlerPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? KraxlerDesign.actionColor : Color.secondary)
            .padding(.horizontal, KraxlerDesign.sectionSpacing)
            .frame(minWidth: KraxlerDesign.pillWidth, minHeight: KraxlerDesign.controlSize)
            .contentShape(Capsule())
            .glassEffect(.regular.interactive(isEnabled), in: .capsule)
    }
}

struct CardBackButton: View {
    var action: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            if let action { action() } else { dismiss() }
        } label: {
            Image(systemName: "chevron.backward")
        }
        .buttonStyle(KraxlerIconButtonStyle())
        .accessibilityLabel("Back")
    }
}

struct CardCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
        }
        .buttonStyle(KraxlerIconButtonStyle())
        .accessibilityLabel("Close")
    }
}
