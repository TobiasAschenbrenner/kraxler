#if DEBUG
import Foundation

extension AppServices {
    /// A simulated account always gets a local API and isolated downloads.
    static func forUITesting() -> AppServices? {
        let arguments = ProcessInfo.processInfo.arguments
        let signedIn = arguments.contains("-ui-test-authenticated")
        guard signedIn || arguments.contains("-ui-test-signed-out") else { return nil }

        let account = signedIn
            ? AuthenticatedAccount(id: "ui-test-account", email: "climber@example.com")
            : nil
        let defaults = arguments.contains("-ui-test-setup-relaunch")
            ? UserDefaults(suiteName: "KraxlerUITests.Setup") : nil
        let profileDirectory = ProcessInfo.processInfo.environment["KRAXLER_TEST_AVATAR"]
            .flatMap(UUID.init(uuidString:))
            .map { FileManager.default.temporaryDirectory.appending(path: "ui-test-avatar-" + $0.uuidString) }
        let session = AuthSession(client: .uiTest(account: account), defaults: defaults, profileDirectory: profileDirectory)
        let directory = FileManager.default.temporaryDirectory.appending(path: "ui-test-topos-\(UUID().uuidString)")
        let container = makeContainer(inMemory: true)
        return AppServices(
            authSession: session,
            apiClient: .uiTestCapture {
                if arguments.contains("-ui-test-slow-profile"), session.needsOnboarding {
                    try await Task.sleep(for: .seconds(5))
                }
                return try await session.idTokenIfAvailable()
            },
            modelContainer: container,
            offlineTopoStore: OfflineTopoStore(directory: directory, session: APIClient.uiTestCaptureSession()),
            offlineMapStore: UITestOfflineMapStore(database: OfflineClimbingStore(modelContainer: container))
        )
    }

    func startOfflineScenarioIfRequested() async -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-ui-test-authenticated") else { return false }
        if arguments.contains("-ui-test-cellular") {
            connectivity.update(isConnected: true, usesMobileData: true)
            authSession.start()
            return true
        }
        guard arguments.contains("-ui-test-offline") else { return false }

        await UITestOfflineScenario.run(
            connectivity: connectivity, modelContainer: modelContainer, topoStore: offlineTopoStore,
            authSession: authSession
        )
        return true
    }
}
#endif
