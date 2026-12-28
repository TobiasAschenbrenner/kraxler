import CryptoKit
import SwiftUI

/// The name and photo are available before a profile request succeeds.
/// Keep this display-only copy separate from the editable server profile.
@MainActor
@Observable
final class SessionProfileIdentity {
    private let store: OfflineProfileStore?
    private var accountID: String?
    struct SignInPhoto {
        fileprivate let owner: String
        fileprivate let thumbnail: (key: Data, jpeg: Data)
    }

    private var thumbnail: (key: Data, jpeg: Data)?
    private var awaitingConfirmation = false
    private(set) var displayName: String?
    private var revision = 0
    private(set) var image: Image?

    init(directory: URL? = nil) {
        store = directory.map { OfflineProfileStore(directory: $0) }
    }

    var signInPhoto: SignInPhoto? {
        guard let accountID, let thumbnail, !awaitingConfirmation else { return nil }
        return SignInPhoto(owner: accountID, thumbnail: thumbnail)
    }

    func selectAccount(_ id: String?, preview: SignInPhoto? = nil) {
        guard id != accountID || id == nil else { return }
        revision += 1
        accountID = id
        image = nil
        thumbnail = nil
        displayName = nil
        awaitingConfirmation = false
        guard let id else {
            store?.remove()
            return
        }
        if let preview, preview.owner == id, let decoded = Self.decode(preview.thumbnail.jpeg) {
            // Display immediately, but only cache it offline after the server confirms the photo.
            image = decoded
            thumbnail = preview.thumbnail
            awaitingConfirmation = true
            return
        }
        guard let record = store?.read(for: id) else { return }
        displayName = record.displayName
        if let key = record.photo, let jpeg = record.jpeg, let decoded = Self.decode(jpeg) {
            image = decoded
            thumbnail = (key, jpeg)
        } else if record.photo != nil || record.jpeg != nil {
            persist()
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
        if let profile {
            updateName(profile.displayName ?? account.displayName)
        } else if image != nil || account.photoURL == nil {
            return
        }
        let resolved = profile ?? UserProfile(usesDefaultAvatar: false)
        let inline = resolved.usesDefaultAvatar ? nil : resolved.avatarData
        let url = resolved.photoURL(providerURL: account.photoURL)
        guard let key = inline.map({ Data(SHA256.hash(data: $0)) }) ?? url.map(Self.key) else {
            clearPhoto()
            return
        }
        if key == thumbnail?.key {
            if awaitingConfirmation {
                awaitingConfirmation = false
                persist()
            }
            return
        }
        clearPhoto()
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
        show(jpeg, key: key)
    }

    // Use the already resized selection only after the server accepts the change.
    func didSave(_ profile: UserProfile, upload: Data?, accountID id: String) {
        guard accountID == id else { return }
        updateName(profile.displayName)
        if profile.usesDefaultAvatar {
            clearPhoto()
        } else if let upload, let url = profile.avatarURL {
            clearPhoto()
            show(upload, key: Self.key(for: url))
        }
    }

    private func updateName(_ name: String?) {
        guard name != displayName else { return }
        displayName = name
        persist()
    }

    private func clearPhoto() {
        revision += 1
        awaitingConfirmation = false
        guard thumbnail != nil else { return }
        image = nil
        thumbnail = nil
        persist()
    }

    private func show(_ jpeg: Data, key: Data) {
        guard let decoded = Self.decode(jpeg) else { return }
        thumbnail = (key, jpeg)
        image = decoded
        persist()
    }

    private func persist() {
        guard let accountID else { return }
        store?.write(displayName: displayName, thumbnail: awaitingConfirmation ? nil : thumbnail, for: accountID)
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
