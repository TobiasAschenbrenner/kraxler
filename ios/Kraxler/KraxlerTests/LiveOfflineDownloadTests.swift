#if targetEnvironment(simulator)
import Foundation
import MapboxMaps
import Testing
@testable import Kraxler

extension KraxlerTests {
    /// Opt in with TEST_RUNNER_KRAXLER_LIVE_DOWNLOADS=1. Uses public route data,
    /// Mapbox and a real topo. Keep the queue, tiles and images out of app storage.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KRAXLER_LIVE_DOWNLOADS"] == "1"))
    func retryAndReadLiveDownloadsOffline() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = try makeOfflineStore()
        let paths = ConnectivityMonitor()
        paths.update(isConnected: true)
        let api = APIClient()
        let images = root.appending(path: "Topos")
        let tiles = TileStore.shared(for: root.appending(path: "Tiles"))
        let maps = MapboxOfflineMapStore(tileStore: tiles)
        let repository = ClimbingRepository(
            apiClient: api, offlineStore: database, connectivity: paths,
            topoStore: OfflineTopoStore(directory: images)
        )
        let downloads = OfflineDownloadsStore(
            climbingRepository: repository, offlineMapStore: maps, stallLimit: .seconds(90)
        )
        downloads.allowsMobileDownloads = false

        let springtime = try #require(try await api.search("Springtime").areas.first { $0.name == "Springtime" })
        let peilstein = try #require(try await api.search("Peilstein").areas.first { $0.name == "Peilstein" })
        await downloads.download(springtime)
        try #require(downloads.isAvailableOffline(areaID: springtime.id))
        downloads.queue.enqueue(peilstein, keepsMap: false)
        downloads.queue.setStatus(.failed(.failed), for: peilstein.id)
        await downloads.download(peilstein)
        try #require(downloads.isAvailableOffline(areaID: peilstein.id))

        paths.update(isConnected: false)
        let offline = ClimbingRepository(
            apiClient: makeFailingClient(), offlineStore: database, connectivity: paths,
            topoStore: OfflineTopoStore(directory: images)
        )
        let reopened = OfflineDownloadsStore(climbingRepository: offline, offlineMapStore: maps)
        await reopened.load()
        for area in [springtime, peilstein] {
            #expect(reopened.isAvailableOffline(areaID: area.id))
            let routes = try await offline.routes(for: area.id)
            #expect(routes.source == .offline)
            #expect(!routes.value.isEmpty)
            if area.id == springtime.id {
                let route = try #require(routes.value.first { $0.topos?.isEmpty == false })
                let urls = offline.localTopoURLs(for: route)
                #expect(!urls.isEmpty)
                #expect(urls.values.allSatisfy { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) })
            }
            try await maps.removeMap(for: area.id)
        }
    }
}
#endif
