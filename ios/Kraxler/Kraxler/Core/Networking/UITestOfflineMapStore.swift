#if DEBUG
import Foundation

// UI tests exercise the real inventory and SwiftData store without
// touching Mapbox packages on the device.
@MainActor
final class UITestOfflineMapStore: OfflineMapStore {
    private var ids: Set<String> = ProcessInfo.processInfo.arguments.contains("-ui-test-offline") ? ["cuvier"] : []

    init(database: OfflineClimbingStore) {
        let arguments = ProcessInfo.processInfo.arguments
        let count = arguments.contains("-ui-test-download-menu-list") ? 14
            : UserDefaults.standard.integer(forKey: "ui-test-offline-count")
        guard count > 0 else { return }
        do {
            for number in 1...count {
                let area = ClimbingArea(
                    id: "sample-\(number)",
                    name: number == 14 ? "Schäferwand am südlichen Schlosshang" : "Area \(number)",
                    type: .climbingArea,
                    location: GeoJSONPoint(type: "Point", coordinates: [2.64, 48.45])
                )
                try database.save(area: area, routes: [])
                ids.insert(area.id)
            }
        } catch {
            assertionFailure("Cannot prepare the downloads list: \(error)")
        }
    }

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
        if ProcessInfo.processInfo.arguments.contains("-ui-test-slow-map-removal") {
            try await Task.sleep(for: .seconds(5))
        }
        ids.remove(areaID)
    }
}
#endif
