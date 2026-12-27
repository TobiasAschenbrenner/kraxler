import SwiftUI

struct ProfilePortrait<Control: View>: View {
    let image: Image?
    @ViewBuilder let control: Control

    var body: some View {
        ProfileAvatar(image: image, size: 84)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(image == nil ? "Default profile photo" : "Profile photo")
            .accessibilityIdentifier("profile-portrait")
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .overlay(alignment: .bottomTrailing) {
                control.buttonStyle(.plain)
            }
            .accessibilityElement(children: .contain)
            .frame(maxWidth: .infinity)
    }
}

struct PortraitIcon: View {
    let symbol: String
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(KraxlerDesign.actionColor)
            .frame(width: CardMenuAnchor.camera.diameter, height: CardMenuAnchor.camera.diameter)
            .glassEffect(.regular, in: .circle)
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            .contentShape(Circle())
    }
}
