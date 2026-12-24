#if DEBUG
import Foundation
import SwiftData

enum UITestOfflineScenario {
    static func run(
        connectivity: ConnectivityMonitor,
        modelContainer: ModelContainer,
        topoStore: OfflineTopoStore,
        authSession: AuthSession
    ) async {
        do {
            // Simulate a previous online visit, then launch with no network.
            let api = APIClient.uiTestCapture { "ui-test-token" }
            let entries = try await api.personalRoutes()
            let cache = LibraryCache(container: modelContainer)
            try cache.write(LibrarySnapshot(routes: entries, hasCompleteList: true), for: "ui-test-account")
            let areas = try await api.areas(in: MapBounds(west: -180, south: -90, east: 180, north: 90))
            if let area = areas.first {
                let repository = ClimbingRepository(apiClient: api,
                    offlineStore: OfflineClimbingStore(modelContainer: modelContainer), topoStore: topoStore)
                try await repository.download(area)
            }
            connectivity.update(isConnected: false)
            authSession.start()
            try await Task.sleep(for: .seconds(40))
            connectivity.update(isConnected: true)
        } catch is CancellationError {
            return
        } catch {
            assertionFailure("Offline UI scenario failed: \(error)")
        }
    }
}
#endif
