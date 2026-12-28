import SwiftUI

// Both forms start below the same card header. Keep the image centers
// aligned even though the editor leaves room for the camera control.
enum AccountPortrait: CGFloat {
    case account = 100
    case editor = 84

    var topInset: CGFloat {
        KraxlerDesign.sectionSpacing + (Self.account.rawValue - rawValue) / 2
    }
}

struct ProfilePortrait<Control: View>: View {
    let image: Image?
    var layout: AccountPortrait = .editor
    @ViewBuilder let control: Control

    var body: some View {
        ProfileAvatar(image: image, size: layout.rawValue)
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
