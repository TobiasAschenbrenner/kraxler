#if DEBUG
import Foundation

// UI tests exercise the real inventory and SwiftData store without
// touching Mapbox packages on the device.
@MainActor
final class UITestOfflineMapStore: OfflineMapStore {
    private var ids: Set<String> = ProcessInfo.processInfo.arguments.contains("-ui-test-offline") ? ["cuvier"] : []

    func downloadedAreaIDs() async throws -> Set<String> { ids }

    func downloadMap(
        for area: ClimbingArea,
        allowsCellular: Bool,
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws {
        if ProcessInfo.processInfo.arguments.contains("-ui-test-storage-full") {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        if ProcessInfo.processInfo.arguments.contains("-ui-test-download-failed") {
            throw URLError(.badServerResponse)
        }
        progress(0.5)
        if ProcessInfo.processInfo.arguments.contains("-ui-test-slow-map") {
            try await Task.sleep(for: .seconds(90))
        }
        // Let the system menu finish dismissing before the ring disappears.
        try await Task.sleep(for: .seconds(4))
        ids.insert(area.id)
        progress(1)
    }

    func removeMap(for areaID: String) async throws {
        ids.remove(areaID)
    }
}
#endif
