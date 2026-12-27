import SwiftUI

struct ProfileAvatar: View {
    var data: Data?
    var photoURL: URL?
    var size: CGFloat = 58

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let photoURL, photoURL.scheme == "https" {
                RemoteProfileImage(url: photoURL) { image in
                    if let image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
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

/// Map and profile share one in-memory thumbnail across card changes and link renewal.
struct RemoteProfileImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (Image?) -> Content
    @Environment(SessionAvatar.self) private var avatar: SessionAvatar?

    var body: some View {
        if let id = SessionAvatar.id(for: url) {
            content(avatar?.image(for: id))
        } else {
            AsyncImage(url: url) { phase in content(phase.image) }
        }
    }
}
