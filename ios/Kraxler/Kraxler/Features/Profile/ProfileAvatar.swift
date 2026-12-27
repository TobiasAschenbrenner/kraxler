import SwiftUI

struct ProfileAvatar: View {
    let image: Image?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            Color(.tertiarySystemFill)
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.46))
                .foregroundStyle(.secondary)
        }
    }
}
