import Foundation
import MapboxMaps

@MainActor
protocol OfflineMapStore: AnyObject {
    func downloadedAreaIDs() async throws -> Set<String>
    func storedAreaIDs() async throws -> Set<String>

    func downloadMap(
        for area: ClimbingArea,
        allowsCellular: Bool,
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws

    func removeMap(for areaID: String) async throws
}

extension OfflineMapStore {
    func storedAreaIDs() async throws -> Set<String> { try await downloadedAreaIDs() }
}

enum MapboxOfflineMapStoreError: Error {
    case invalidStylePackOptions
    case invalidTileRegionOptions
}

@MainActor
final class MapboxOfflineMapStore: OfflineMapStore {
    private static let tileRegionPrefix = "kraxler-area-"
    private static let downloadRadius: CLLocationDistance = 5_000
    private static let styleProgressShare = 0.15

    private let offlineManager: OfflineManager
    private let tileStore: TileStore

    init(
        offlineManager: OfflineManager = OfflineManager(),
        tileStore: TileStore = .default
    ) {
        self.offlineManager = offlineManager
        self.tileStore = tileStore
    }

    // Explicit cleanup also covers unfinished Kraxler tile regions after a crash.
    func storedAreaIDs() async throws -> Set<String> {
        let regions = try await allTileRegions()
        return Set(regions.compactMap { Self.areaID(from: $0.id) })
    }

    func downloadedAreaIDs() async throws -> Set<String> {
        let regions = try await allTileRegions()
        let completeRegions = regions.filter {
            $0.requiredResourceCount > 0 && $0.completedResourceCount == $0.requiredResourceCount
        }
        return Set(completeRegions.compactMap { Self.areaID(from: $0.id) })
    }

    func downloadMap(
        for area: ClimbingArea,
        allowsCellular: Bool,
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws {
        try await loadStylePack() { styleProgress in
            progress(styleProgress * Self.styleProgressShare)
        }

        try Task.checkCancellation()

        try await loadTileRegion(for: area, allowsCellular: allowsCellular) { tileProgress in
            progress(
                Self.styleProgressShare
                    + tileProgress * (1 - Self.styleProgressShare)
            )
        }

        progress(1)
    }

    func removeMap(for areaID: String) async throws {
        do {
            try await withCheckedThrowingContinuation { continuation in
                tileStore.removeRegion(forId: Self.tileRegionID(for: areaID)) { result in
                    continuation.resume(with: result.map { _ in () })
                }
            }
        } catch TileRegionError.doesNotExist(_) {
            // A previous attempt may have removed the region before cleanup failed.
        }

        // Removing a region releases its tiles into the cache. Reclaim them while
        // preserving resources still required by other offline regions and styles.
        try await withCheckedThrowingContinuation { continuation in
            tileStore.clearAmbientCache { result in
                continuation.resume(with: result.map { _ in () })
            }
        }
    }

    private func loadStylePack(
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws {
        guard let options = StylePackLoadOptions(
            glyphsRasterizationMode: .ideographsRasterizedLocally,
            metadata: ["owner": "kraxler"]
        ) else {
            throw MapboxOfflineMapStoreError.invalidStylePackOptions
        }

        try await MapLoad().run { completion in
            offlineManager.loadStylePack(
                for: .standard,
                loadOptions: options
            ) { update in
                let fraction = Self.fraction(
                    completed: update.completedResourceCount,
                    required: update.requiredResourceCount
                )
                Task { @MainActor in
                    progress(fraction)
                }
            } completion: { result in
                completion(result.map { _ in () })
            }
        }
    }

    private func loadTileRegion(
        for area: ClimbingArea,
        allowsCellular: Bool,
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws {
        let descriptor = offlineManager.createTilesetDescriptor(
            for: TilesetDescriptorOptions(
                styleURI: .standard,
                // Recenter lands at 14. Going higher downloads an additional
                // set of building-detail packs across the full 5 km radius.
                zoomRange: 9...14,
                tilesets: nil
            )
        )
        let geometry = Geometry.polygon(
            Polygon(
                center: area.location.coordinate,
                radius: Self.downloadRadius,
                vertices: 64
            )
        )

        guard let options = TileRegionLoadOptions(
            geometry: geometry,
            descriptors: [descriptor],
            metadata: ["areaID": area.id],
            acceptExpired: false,
            networkRestriction: allowsCellular ? .none : .disallowExpensive
        ) else {
            throw MapboxOfflineMapStoreError.invalidTileRegionOptions
        }

        try await MapLoad().run { completion in
            tileStore.loadTileRegion(
                forId: Self.tileRegionID(for: area.id),
                loadOptions: options
            ) { update in
                let fraction = Self.fraction(
                    completed: update.completedResourceCount,
                    required: update.requiredResourceCount
                )
                Task { @MainActor in
                    progress(fraction)
                }
            } completion: { result in
                completion(result.flatMap { region in
                    guard region.requiredResourceCount > 0,
                          region.completedResourceCount == region.requiredResourceCount else {
                        return .failure(TileRegionError.partialLoad("Incomplete offline region"))
                    }
                    return .success(())
                })
            }
        }
    }

    private func allTileRegions() async throws -> [TileRegion] {
        try await withCheckedThrowingContinuation { continuation in
            tileStore.allTileRegions { result in
                continuation.resume(with: result)
            }
        }
    }

    private static func tileRegionID(for areaID: String) -> String {
        tileRegionPrefix + areaID
    }

    private static func areaID(from tileRegionID: String) -> String? {
        guard tileRegionID.hasPrefix(tileRegionPrefix) else {
            return nil
        }
        return String(tileRegionID.dropFirst(tileRegionPrefix.count))
    }

    nonisolated private static func fraction(
        completed: UInt64,
        required: UInt64
    ) -> Double {
        guard required > 0 else {
            return 0
        }
        return min(max(Double(completed) / Double(required), 0), 1)
    }
}

/// A cancellation can arrive after a retry has started. Keep each SDK
/// handle local to the task that owns it, even for the same area.
@MainActor
private final class MapLoad {
    private var handle: Cancelable?

    func run<Failure: Error>(
        _ start: (@escaping @Sendable (Result<Void, Failure>) -> Void) -> Cancelable
    ) async throws {
        defer { handle = nil }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                handle = start { result in continuation.resume(with: result) }
            }
            try Task.checkCancellation()
        } onCancel: {
            Task { @MainActor in self.handle?.cancel() }
        }
    }
}
