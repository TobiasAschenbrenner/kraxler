import SwiftUI

struct ProfilePortrait<Control: View>: View {
    let data: Data?
    let photoURL: URL?
    @ViewBuilder let control: Control

    var body: some View {
        ProfileAvatar(data: data, photoURL: photoURL, size: 84)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(data == nil && photoURL == nil ? "Default profile photo" : "Profile photo")
            .overlay(alignment: .bottomTrailing) { control }
            .accessibilityElement(children: .contain)
            .frame(maxWidth: .infinity)
    }
}

/// Keep the glass small and the tap target as large as other card actions.
struct PortraitIcon: View {
    let symbol: String
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(KraxlerDesign.actionColor)
            .frame(width: 32, height: 32)
            .glassEffect(.regular.interactive(), in: .circle)
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            .contentShape(Circle())
    }
}
