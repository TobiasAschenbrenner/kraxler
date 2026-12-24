import Foundation
import SwiftData
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func diskBackedEditsCoalesceAndSurviveRestartAndAccountSwitch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let monitor = ConnectivityMonitor()
        monitor.update(isConnected: false)
        let requests = ThreadSafeCounter()
        let client = makeClient(authTokenProvider: { "test" }) { request in
            let count = requests.incrementAndGet()
            if count == 1 {
                #expect(request.httpMethod == "GET")
                return Self.response(for: request, body: Self.routeResponse(saved: false, ticked: false))
            }
            #expect(request.httpMethod == "PUT")
            try Self.expectFlags(request, saved: true, ticked: true)
            return Self.response(for: request, body: Self.routeResponse(saved: true, ticked: true))
        }
        func launch() throws -> PersonalRoutesStore {
            let config = ModelConfiguration(url: directory.appending(path: "library.store"), cloudKitDatabase: .none)
            let container = try ModelContainer(for: LibraryRecord.self, configurations: config)
            return PersonalRoutesStore(apiClient: client, cache: LibraryCache(container: container), connectivity: monitor)
        }
        let route = Self.offlineRoute
        do {
            let store = try launch()
            store.selectAccount("alice")
            for tick in [false, true, false, true] {
                let state = try await store.update(route: route, areaName: "Cuvier", isSaved: true, isTicked: tick)
                #expect(state.isTicked == tick)
                #expect(store.pendingCount == 1)
            }
        }
        let store = try launch()
        store.selectAccount("bob")
        monitor.update(isConnected: true)
        await store.syncPending()
        #expect(store.routes.isEmpty)
        #expect(requests.value == 0)
        store.selectAccount("alice")
        #expect(store.routes.first?.isTicked == true)
        #expect(store.routes.first?.areaName == "Cuvier")
        await store.syncPending()
        await store.syncPending()
        #expect(requests.value == 2)
        #expect(store.pendingCount == 0)
        let clean = try launch()
        clean.selectAccount("alice")
        #expect(clean.pendingCount == 0)
        #expect(clean.routes.first?.isSaved == true)
    }

    @Test
    func failedTokenAndLostConfirmationDoNotDuplicateTickOrClearRemoteBookmark() async throws {
        let monitor = ConnectivityMonitor()
        monitor.update(isConnected: false)
        let tokenRequests = ThreadSafeCounter()
        let requests = ThreadSafeCounter()
        let client = makeClient(authTokenProvider: {
            tokenRequests.incrementAndGet() == 1 ? nil : "refreshed"
        }) { request in
            let count = requests.incrementAndGet()
            if count == 2 {
                try Self.expectFlags(request, saved: true, ticked: true)
                throw URLError(.networkConnectionLost)
            }
            #expect(request.httpMethod == "GET")
            return Self.response(for: request, body: Self.routeResponse(saved: true, ticked: count > 2))
        }
        let cache = LibraryCache(container: AppServices.makeContainer(inMemory: true))
        let store = PersonalRoutesStore(apiClient: client, cache: cache, connectivity: monitor)
        store.selectAccount("alice")
        _ = try await store.update(route: Self.offlineRoute, isSaved: false, isTicked: true)
        monitor.update(isConnected: true)
        await store.syncPending()
        #expect(store.syncFailed)
        #expect(requests.value == 0)
        await store.syncPending()
        #expect(store.pendingCount == 1)
        #expect(store.syncFailed)
        await store.syncPending()
        #expect(requests.value == 3)
        #expect(store.pendingCount == 0)
        #expect(!store.syncFailed)
        #expect(store.routes.first?.isSaved == true)
        #expect(store.routes.first?.isTicked == true)
    }

    @Test
    func offlineRemovalSurvivesRefreshAndClearsTheServer() async throws {
        let monitor = ConnectivityMonitor()
        monitor.update(isConnected: false)
        let cache = LibraryCache(container: AppServices.makeContainer(inMemory: true))
        let route = Self.offlineRoute
        let entry = PersonalRoute(route: route, routeId: route.id, isSaved: true, isTicked: true, tickedAt: nil)
        let oldList = String(decoding: try JSONEncoder().encode(["data": [entry]]), as: UTF8.self)
        try cache.write(LibrarySnapshot(routes: [entry], hasCompleteList: true), for: "alice")
        let requests = ThreadSafeCounter()
        let client = makeClient(authTokenProvider: { "test" }) { request in
            switch requests.incrementAndGet() {
            case 1: return Self.response(for: request, body: oldList)
            case 2: return Self.response(for: request, body: Self.routeResponse(saved: true, ticked: true))
            default:
                try Self.expectFlags(request, saved: false, ticked: false)
                return Self.response(for: request, body: Self.routeResponse(saved: false, ticked: false))
            }
        }
        let store = PersonalRoutesStore(apiClient: client, cache: cache, connectivity: monitor)
        store.selectAccount("alice")
        _ = try await store.update(route: route, isSaved: false, isTicked: true)
        _ = try await store.update(route: route, isSaved: false, isTicked: false)
        store.selectAccount(nil)
        store.selectAccount("alice")
        monitor.update(isConnected: true)
        await store.load(force: true)
        #expect(store.routes.isEmpty)
        #expect(try await store.state(for: route.id, force: true) == .empty(routeID: route.id))
        await store.syncPending()
        #expect(requests.value == 3)
        #expect(store.routes.isEmpty)
        #expect(store.pendingCount == 0)
    }

    @Test
    func libraryRejectsCredentialsAfterTheActiveAccountChanges() async {
        let ids = ThreadSafeCounter()
        let client = APIClient(
            baseURL: URL(string: "https://library-test.invalid")!,
            accountIDProvider: { ids.incrementAndGet() == 1 ? "alice" : "bob" },
            authTokenProvider: { "test-credential" }
        ).forAccount("alice")
        await #expect(throws: CancellationError.self) { try await client.personalRoutes() }
        #expect(ids.value == 2)
    }

    nonisolated private static func routeResponse(saved: Bool, ticked: Bool) -> String {
        #"{"data":{"routeId":"route-1","isSaved":\#(saved),"isTicked":\#(ticked)}}"#
    }

    nonisolated private static func expectFlags(_ request: URLRequest, saved: Bool, ticked: Bool) throws {
        #expect(request.httpMethod == "PUT")
        let data = try #require(bodyData(from: request))
        let flags = try JSONDecoder().decode([String: Bool].self, from: data)
        #expect(flags == ["isSaved": saved, "isTicked": ticked])
    }
}
