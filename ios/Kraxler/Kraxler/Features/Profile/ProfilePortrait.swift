import SwiftUI

struct ProfilePortrait<Control: View>: View {
    let data: Data?
    let photoURL: URL?
    var showingPhotoMenu = false
    @ViewBuilder let control: Control
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ProfileAvatar(data: data, photoURL: photoURL, size: 84)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(data == nil && photoURL == nil ? "Default profile photo" : "Profile photo")
            // UIKit expands the menu around the camera. Keep the source stationary
            // and fit a preview in the space above it without moving the form.
            .scaleEffect(showingPhotoMenu ? 0.60 : 1, anchor: .top)
            .offset(y: showingPhotoMenu ? -8 : 0)
            .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: showingPhotoMenu)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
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
