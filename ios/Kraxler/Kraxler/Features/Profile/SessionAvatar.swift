import SwiftUI

/// A protected Cloudinary URL expires, but the thumbnail can stay on screen
/// until this account signs out, replaces the photo or removes it.
@MainActor
@Observable
final class SessionAvatar {
    private var thumbnail: (id: String, image: Image)?

    static func id(for url: URL?) -> String? {
        guard let url, url.scheme == "https", url.host == "api.cloudinary.com",
              url.path.hasSuffix("/image/download"),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        return items.first { $0.name == "public_id" }?.value
    }

    func image(for id: String) -> Image? {
        thumbnail?.id == id ? thumbnail?.image : nil
    }

    func load(_ url: URL?, fetch: (URL) async throws -> Data = download) async {
        guard let url, let id = Self.id(for: url) else {
            thumbnail = nil
            return
        }
        guard thumbnail?.id != id else { return }
        thumbnail = nil
        guard let data = try? await fetch(url), !Task.isCancelled,
              let image = UIImage(data: data), image.size == CGSize(width: 256, height: 256)
        else { return }
        thumbnail = (id, Image(uiImage: image))
    }

    private static func download(_ url: URL) async throws -> Data {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.mimeType == "image/jpeg", data.count <= 256 * 1024
        else { throw URLError(.badServerResponse) }
        return data
    }
}
