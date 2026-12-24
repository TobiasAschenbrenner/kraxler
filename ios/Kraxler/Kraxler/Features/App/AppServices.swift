import SwiftData

/// Dependencies shared by every screen for the lifetime of the app.
@MainActor
struct AppServices {
    let authSession: AuthSession
    let apiClient: APIClient
    let modelContainer: ModelContainer
    let offlineTopoStore: OfflineTopoStore
    let offlineMapStore: OfflineMapStore
    let connectivity = ConnectivityMonitor()

    static func forLaunch() -> AppServices {
#if DEBUG
        if let services = forUITesting() { return services }
#endif
        let session = AuthSession()
        return AppServices(
            authSession: session,
            apiClient: APIClient(
                accountIDProvider: { session.account?.id },
                authTokenProvider: { try await session.idTokenIfAvailable() }
            ),
            modelContainer: makeContainer(inMemory: false),
            offlineTopoStore: OfflineTopoStore(),
            offlineMapStore: MapboxOfflineMapStore()
        )
    }

    func start() async {
#if DEBUG
        if await startOfflineScenarioIfRequested() { return }
#endif
        authSession.start()
        connectivity.start()
    }

    static func makeContainer(inMemory: Bool) -> ModelContainer {
        do {
            return try ModelContainer(
                for: OfflineAreaRecord.self, OfflineRouteRecord.self, LibraryRecord.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory)
            )
        } catch {
            fatalError("The offline database could not be created: \(error)")
        }
    }
}
