#if DEBUG
import Foundation
import SwiftData
import UIKit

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
            // The test backgrounds and reopens the app after checking its offline state.
            let returns = NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification)
            for await _ in returns.map({ _ in () }) {
                connectivity.update(isConnected: true)
                return
            }
        } catch is CancellationError {
            return
        } catch {
            assertionFailure("Offline UI scenario failed: \(error)")
        }
    }
}
#endif
