#if DEBUG
import Foundation
import UIKit

extension AppServices {
    private static let isUITest = ProcessInfo.processInfo.arguments.contains {
        $0 == "-ui-test-authenticated" || $0 == "-ui-test-signed-out"
    }

    static let usesLocalTestMap: Bool = {
        let token = Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String
        return isUITest && (token ?? "").isEmpty
    }()

    /// A simulated account always gets a local API and isolated downloads.
    static func forUITesting() -> AppServices? {
        guard isUITest else { return nil }
        let arguments = ProcessInfo.processInfo.arguments
        let signedIn = arguments.contains("-ui-test-authenticated")

        if arguments.contains("-ui-test-history") {
            SearchHistory.erase(for: "ui-test-account", from: .standard)
            let history = SearchHistory(accountID: "ui-test-account", defaults: .standard)
            let ids = ["cuvier", "roethelfels"] + (0..<10).map { "east-\($0)" }
            for (index, id) in ids.enumerated().reversed() {
                let area = ClimbingArea(id: id, name: id, type: .climbingArea,
                                        location: .init(type: "Point", coordinates: [0, 0]))
                history.record(area: area, fromMap: index.isMultiple(of: 2),
                               now: index < 3 ? .now : Date.now.addingTimeInterval(-8 * 86400))
            }
        }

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
        if arguments.contains("-ui-test-online-resume") {
            connectivity.update(isConnected: true)
            authSession.start()
            let returns = NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification)
            for await _ in returns.map({ _ in () }) {
                connectivity.update(isConnected: true)
            }
            return true
        }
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
