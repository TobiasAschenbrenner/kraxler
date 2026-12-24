import Foundation
import SwiftData
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func offlineLibraryPersistsAcrossRelaunchAndIsIsolatedFromOtherAccountsAndDownloads() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func reopen() throws -> ModelContainer {
            let config = ModelConfiguration(url: directory.appending(path: "library.store"), cloudKitDatabase: .none)
            return try ModelContainer(for: LibraryRecord.self, OfflineAreaRecord.self,
                                      OfflineRouteRecord.self, configurations: config)
        }
        let route = Self.offlineRoute
        let entry = PersonalRoute(route: route, areaName: Self.offlineArea.name, routeId: route.id,
                                  isSaved: true, isTicked: true, tickedAt: nil)
        do {
            let container = try reopen()
            let downloads = OfflineClimbingStore(modelContainer: container)
            try downloads.save(area: Self.offlineArea, routes: [route])
            let cache = LibraryCache(container: container)
            try cache.write(LibrarySnapshot(routes: [entry], hasCompleteList: true), for: "anna")
            try downloads.remove(areaID: Self.offlineArea.id)
        }
        let connectivity = ConnectivityMonitor()
        connectivity.update(isConnected: false)
        let store = PersonalRoutesStore(
            apiClient: makeFailingClient(), cache: LibraryCache(container: try reopen()), connectivity: connectivity
        )
        store.selectAccount("anna")
        await store.load(force: true)
        #expect(store.routes == [entry])
        #expect(try await store.state(for: route.id) == entry.state)
        store.selectAccount(nil)
        #expect(store.routes.isEmpty)
        store.selectAccount("ben")
        #expect(store.routes.isEmpty)
        #expect(store.cachedState(for: route.id) == nil)
        store.selectAccount("anna")
        #expect(store.routes == [entry])
    }

    @Test
    func addingTheLibraryToAnExistingDatabaseKeepsTheDownloads() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "offline.store")
        do {
            let previous = try ModelContainer(
                for: OfflineAreaRecord.self, OfflineRouteRecord.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
            let downloads = OfflineClimbingStore(modelContainer: previous)
            try downloads.save(area: Self.offlineArea, routes: [Self.offlineRoute])
        }
        let upgraded = try ModelContainer(
            for: OfflineAreaRecord.self, OfflineRouteRecord.self, LibraryRecord.self,
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
        let downloads = OfflineClimbingStore(modelContainer: upgraded)
        #expect(try downloads.route(id: Self.offlineRoute.id) == Self.offlineRoute)
        #expect(try LibraryCache(container: upgraded).read(for: "anna") == nil)
    }

    @Test
    func offlinePinsAndSearchRequireCompletePackages() async throws {
        let monitor = ConnectivityMonitor()
        monitor.update(isConnected: false)
        let store = try makeOfflineStore()
        let area = Self.offlineArea
        try store.save(area: area, routes: [Self.offlineRoute])
        let repository = ClimbingRepository(apiClient: makeFailingClient(), offlineStore: store, connectivity: monitor)
        repository.updateOfflineInventory([])
        #expect(try await repository.areas(in: .world).value.isEmpty)
        #expect(try await repository.mapRoutes(in: .world).isEmpty)
        #expect(try await repository.search("Marie").value.isEmpty)
        #expect(repository.downloadedArea(for: Self.offlineRoute.id) == nil)
        repository.updateOfflineInventory([area.id])
        #expect(try await repository.areas(in: .world).value == [area])
        #expect(try await repository.mapRoutes(in: .world).count == 1)
        #expect(repository.downloadedArea(for: Self.offlineRoute.id) == area)
    }
}
