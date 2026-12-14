import Foundation
import SwiftData
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func downloadedAreaSurvivesRelaunchWhenTokenRefreshFailsOffline() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "offline-relaunch-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let maps = OfflineMapStoreSpy(downloadedAreaIDs: ["neighbor"])
        let area = Self.offlineArea
        let route = Self.offlineRoute
        let monitor = ConnectivityMonitor()
        let account = AuthenticatedAccount(id: "returning-user", email: nil)
        let authentication = AuthenticationClientSpy(account: account)
        let session = AuthSession(client: authentication.client)

        let api = makeClient(authTokenProvider: { try await session.idTokenIfAvailable() }) { request in
            let body = try JSONEncoder().encode(["data": [route]])
            return Self.response(for: request, body: String(decoding: body, as: UTF8.self))
        }

        func reopen() throws -> (ClimbingRepository, OfflineDownloadsStore) {
            let config = ModelConfiguration(url: directory.appending(path: "test.store"), cloudKitDatabase: .none)
            let container = try ModelContainer(
                for: OfflineAreaRecord.self, OfflineRouteRecord.self, configurations: config
            )
            let repository = ClimbingRepository(
                apiClient: api, offlineStore: OfflineClimbingStore(modelContainer: container),
                connectivity: monitor, topoStore: OfflineTopoStore(directory: directory.appending(path: "images"))
            )
            return (repository, OfflineDownloadsStore(climbingRepository: repository, offlineMapStore: maps))
        }

        do {
            let (_, downloads) = try reopen()
            await downloads.download(area)
            #expect(downloads.isAvailableOffline(areaID: area.id))
        }

        monitor.update(isConnected: false)
        defer { monitor.update(isConnected: true) }
        authentication.tokenError = URLError(.notConnectedToInternet)
        session.start()
        await #expect(throws: URLError.self) { try await api.personalRoutes() }
        #expect(session.isAuthenticated)
        #expect(session.account?.id == account.id)

        do {
            let (repository, downloads) = try reopen()
            await downloads.load()
            #expect(downloads.isAvailableOffline(areaID: area.id))
            let result = try await repository.routes(for: area.id)
            #expect(result.source == .offline)
            #expect(result.value == [route])
            #expect(try await repository.route(id: route.id).value == route)
            #expect(try await repository.search("Marie").value.routes == [route])
            await downloads.remove(areaID: area.id)
        }

        let (repository, downloads) = try reopen()
        await downloads.load()
        #expect(!downloads.hasAnyDownload(areaID: area.id))
        #expect(maps.downloadedAreaIDsValue == ["neighbor"])
        #expect(try await repository.search("Marie").value.isEmpty)
        await #expect(throws: ClimbingRepositoryError.notAvailableOffline) {
            try await repository.route(id: route.id)
        }
    }

    @Test
    func aLateMapInventoryCannotRestoreADeletedDownload() async throws {
        let store = try makeOfflineStore()
        let area = Self.offlineArea
        try store.save(area: area, routes: [Self.offlineRoute])
        let maps = OfflineMapStoreSpy(downloadedAreaIDs: [area.id, "neighbor"])
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(apiClient: makeFailingClient(), offlineStore: store),
            offlineMapStore: maps
        )
        await downloads.load()
        maps.beforeReturningInventory = { await downloads.remove(areaID: area.id) }
        await downloads.load()
        #expect(!downloads.hasAnyDownload(areaID: area.id))
        #expect(downloads.downloadedMapAreaIDs == ["neighbor"])
    }
}
