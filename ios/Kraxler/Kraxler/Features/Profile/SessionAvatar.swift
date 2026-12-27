import CryptoKit
import SwiftUI

/// The signed link is only needed to fetch the photo. The map and profile
/// share one decoded thumbnail, including on an offline cold start.
@MainActor
@Observable
final class SessionAvatar {
    private let store: OfflineAvatarStore?
    private var accountID: String?
    private var photo: Data?
    private var revision = 0
    private(set) var image: Image?

    init(directory: URL? = nil) {
        store = directory.map { OfflineAvatarStore(directory: $0) }
    }

    func selectAccount(_ id: String?) {
        guard id != accountID || id == nil else { return }
        revision += 1
        accountID = id
        image = nil
        photo = nil
        guard let id else {
            store?.remove()
            return
        }
        guard let record = store?.read(for: id) else { return }
        if let decoded = Self.decode(record.jpeg) {
            image = decoded
            photo = record.photo
        } else {
            store?.remove()
        }
    }

    static func id(for url: URL?) -> String? {
        guard let url, url.scheme == "https", url.host == "api.cloudinary.com",
              url.path.hasSuffix("/image/download"),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        return items.first { $0.name == "public_id" }?.value
    }

    private static func key(for url: URL) -> Data {
        // A renewed signature still refers to the same immutable Cloudinary asset.
        let source = id(for: url).map { "cloudinary:" + $0 } ?? url.absoluteString
        return Data(SHA256.hash(data: Data(source.utf8)))
    }

    func load(profile: UserProfile?, account: AuthenticatedAccount,
              fetch: (URL) async throws -> Data = download) async {
        guard account.id == accountID, !Task.isCancelled else { return }
        // No server response yet (including offline) is different from a confirmed removal.
        if profile == nil, image != nil || account.photoURL == nil { return }
        let resolved = profile ?? UserProfile(usesDefaultAvatar: false)
        let inline = resolved.usesDefaultAvatar ? nil : resolved.avatarData
        let url = resolved.photoURL(providerURL: account.photoURL)
        guard let key = inline.map({ Data(SHA256.hash(data: $0)) }) ?? url.map(Self.key) else {
            clear()
            return
        }
        guard key != photo else { return }
        clear()
        let request = revision
        let data: Data
        if let inline {
            data = inline
        } else if let url, url.scheme == "https", url.user == nil, url.password == nil,
                  let downloaded = try? await fetch(url) {
            data = downloaded
        } else {
            return
        }
        guard !Task.isCancelled, request == revision,
              let jpeg = await ProfilePhoto.jpegThumbnail(from: data),
              !Task.isCancelled, request == revision else { return }
        show(jpeg, key: key, accountID: account.id)
    }

    // Use the already resized selection only after the server accepts the change.
    func didSave(_ profile: UserProfile, upload: Data?, accountID id: String) {
        guard accountID == id else { return }
        if profile.usesDefaultAvatar {
            clear()
        } else if let upload, let url = profile.avatarURL {
            clear()
            show(upload, key: Self.key(for: url), accountID: id)
        }
    }

    private func clear() {
        revision += 1
        image = nil
        photo = nil
        store?.remove()
    }

    private func show(_ jpeg: Data, key: Data, accountID: String) {
        guard let decoded = Self.decode(jpeg) else { return }
        photo = key
        image = decoded
        store?.write(jpeg, photo: key, for: accountID)
    }

    private static func decode(_ jpeg: Data) -> Image? {
        guard jpeg.count <= ProfilePhoto.maximumBytes, let decoded = UIImage(data: jpeg),
              decoded.size == CGSize(width: 256, height: 256) else { return nil }
        return Image(uiImage: decoded)
    }

    private static func download(_ url: URL) async throws -> Data {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        let protected = id(for: url) != nil
        guard response.url?.scheme == "https", (response as? HTTPURLResponse)?.statusCode == 200,
              response.mimeType?.hasPrefix("image/") == true,
              !protected || response.mimeType == "image/jpeg",
              data.count <= (protected ? 256 * 1024 : 5_000_000)
        else { throw URLError(.badServerResponse) }
        return data
    }
}
