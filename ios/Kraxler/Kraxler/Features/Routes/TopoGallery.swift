import UIKit
import Observation

nonisolated struct TopoPhoto: Hashable, Sendable {
    let topo: ClimbingRoute.Topo
    let localURL: URL?

    var url: URL { localURL ?? topo.imageUrl }
    var aspectRatio: CGFloat {
        guard topo.pixelWidth > 0, topo.pixelHeight > 0 else { return 4.0 / 3 }
        return CGFloat(topo.pixelWidth) / CGFloat(topo.pixelHeight)
    }
}

@Observable final class TopoGallery {
    let photos: [TopoPhoto]
    private(set) var index = 0
    private(set) var images: [Int: UIImage] = [:]
    private(set) var failures: Set<Int> = []
    @ObservationIgnored private(set) var preparation: Task<Void, Never>?
    private let store: TopoImageStore

    init(photos: [TopoPhoto], store: TopoImageStore = .shared) {
        self.photos = photos
        self.store = store
    }

    func select(_ position: Int) {
        guard position != index, photos.indices.contains(position) else { return }
        index = position
        prepare()
    }

    // The card leaves the view hierarchy while the full-screen viewer is open.
    func prepare() {
        preparation?.cancel()
        preparation = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await self?.loadSelection()
        }
    }

    private func loadSelection() async {
        let current = index
        let nearby = photos.indices.filter { abs($0 - current) == 1 }
        images = images.filter { abs($0.key - current) <= 1 }
        await load(current, priority: .userInitiated)
        guard !Task.isCancelled, index == current else { return }
        await withTaskGroup(of: Void.self) { tasks in
            for neighbor in nearby {
                tasks.addTask(priority: .utility) { await self.load(neighbor, priority: .utility) }
            }
        }
    }

    private func load(_ position: Int, priority: TaskPriority) async {
        guard photos.indices.contains(position), images[position] == nil else { return }
        failures.remove(position)
        do {
            let image = try await store.image(for: photos[position], priority: priority)
            guard !Task.isCancelled, abs(position - index) <= 1 else { return }
            images[position] = image
        } catch {
            if !Task.isCancelled { failures.insert(position) }
        }
    }
}

actor TopoImageStore {
    static let shared = TopoImageStore()
    typealias Loader = @Sendable (TopoPhoto) async throws -> UIImage
    private let loader: Loader
    private let cache = NSCache<NSURL, UIImage>()
    private var pending: [URL: Task<UIImage, Error>] = [:]

    init(loader: @escaping Loader = { try await TopoImageStore.read($0) }) {
        self.loader = loader
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 18
    }

    func image(for photo: TopoPhoto, priority: TaskPriority) async throws -> UIImage {
        let url = photo.url
        guard photo.localURL != nil || !url.isFileURL else { throw URLError(.unsupportedURL) }
        if let image = cache.object(forKey: url as NSURL) { return image }
        if let task = pending[url] { return try await task.value }

        let request = Task(priority: priority) { [loader] in try await loader(photo) }
        pending[url] = request
        defer { pending[url] = nil }
        let image = try await request.value
        if let pixels = image.cgImage {
            cache.setObject(image, forKey: url as NSURL, cost: pixels.bytesPerRow * pixels.height)
        }
        return image
    }

    @concurrent static func read(_ photo: TopoPhoto) async throws -> UIImage {
        let data: Data
        if let url = photo.localURL {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } else {
            let (bytes, response) = try await URLSession.shared.data(from: photo.url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            data = bytes
        }
        try Task.checkCancellation()
        guard let image = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
        return image.preparingForDisplay() ?? image
    }
}
