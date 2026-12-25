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
        let session = AuthSession(client: .uiTest(account: account))
        let directory = FileManager.default.temporaryDirectory.appending(path: "ui-test-topos-\(UUID().uuidString)")
        return AppServices(
            authSession: session,
            apiClient: .uiTestCapture { try await session.idTokenIfAvailable() },
            modelContainer: makeContainer(inMemory: true),
            offlineTopoStore: OfflineTopoStore(directory: directory, session: APIClient.uiTestCaptureSession()),
            offlineMapStore: UITestOfflineMapStore()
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
