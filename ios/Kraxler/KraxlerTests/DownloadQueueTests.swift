import Foundation
import MapboxMaps
import Testing
@testable import Kraxler

extension KraxlerTests {
    private func localDownloadClient() -> APIClient {
        makeClient { request in
            Self.response(for: request, body: #"{"data":[]}"#)
        }
    }

    private func waitForDownload(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    @Test
    func disallowedMobileRequestNeverCreatesAnEntryAndWiFiStillWorks() async throws {
        let area = Self.offlineArea
        let paths = ConnectivityMonitor()
        paths.update(isConnected: true, usesMobileData: true)
        let maps = OfflineMapStoreSpy()
        let store = try makeOfflineStore()
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(
                apiClient: localDownloadClient(), offlineStore: store, connectivity: paths
            ), offlineMapStore: maps
        )
        #expect(downloads.allowsMobileDownloads)
        downloads.allowsMobileDownloads = false
        await downloads.download(area)
        #expect(downloads.notice?.issue == .mobileDisabled)
        #expect(downloads.downloadedAreas.isEmpty)
        #expect(maps.mobilePolicies.isEmpty)
        paths.update(isConnected: true)
        await downloads.download(area)
        #expect(downloads.notice == nil)
        #expect(maps.mobilePolicies == [false])
        #expect(downloads.isAvailableOffline(areaID: area.id))
    }

    @Test
    func pausedAndQueuedDownloadsSurviveRelaunchAndCancellation() async throws {
        let area = Self.offlineArea
        let second = ClimbingArea(id: "other", name: "Other", type: area.type, location: area.location)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let paths = ConnectivityMonitor()
        paths.update(isConnected: false)
        let maps = OfflineMapStoreSpy()
        let repository = ClimbingRepository(
            apiClient: localDownloadClient(), offlineStore: try makeOfflineStore(), connectivity: paths
        )
        func reopen() -> OfflineDownloadsStore {
            OfflineDownloadsStore(climbingRepository: repository, offlineMapStore: maps, defaults: defaults)
        }
        do {
            let downloads = reopen()
            downloads.allowsMobileDownloads = false
            await downloads.download(area)
            await downloads.download(area)
            await downloads.download(second)
            #expect(downloads.downloadedAreaCount == 2)
            #expect(downloads.downloadProgress(for: second.id) == 0)
            downloads.pause(area.id)
            #expect(maps.mobilePolicies.isEmpty)
        }
        let restored = reopen()
        await restored.load()
        #expect(!restored.allowsMobileDownloads)
        #expect(restored.operation(for: area.id) == .paused)
        #expect(restored.operation(for: second.id) == .downloading)
        await restored.cancel(second.id)
        #expect(maps.removedAreaIDs.isEmpty)
        paths.update(isConnected: true)
        restored.networkChanged()
        #expect(maps.mobilePolicies.isEmpty)
        await restored.download(area)
        #expect(restored.isAvailableOffline(areaID: area.id))
        #expect(maps.mobilePolicies == [false])
        #expect(reopen().queue.jobs.isEmpty)
    }

    @Test
    func runningJobPausesAndSurvivesAHandoverWithoutRestartingTwice() async throws {
        let area = Self.offlineArea
        let paths = ConnectivityMonitor()
        paths.update(isConnected: true)
        let maps = OfflineMapStoreSpy()
        maps.onDownload = { try await Task.sleep(for: .seconds(60)) }
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(
                apiClient: localDownloadClient(), offlineStore: try makeOfflineStore(), connectivity: paths
            ), offlineMapStore: maps
        )
        downloads.allowsMobileDownloads = false
        let first = Task { await downloads.download(area) }
        try await waitForDownload { maps.mobilePolicies.count == 1 }
        await downloads.download(area)
        #expect(downloads.downloadProgress(for: area.id) == 0.4)
        paths.update(isConnected: true, usesMobileData: true)
        downloads.networkChanged()
        await first.value
        #expect(downloads.downloadProgress(for: area.id) == 0.4)
        #expect(downloads.notice == nil)
        #expect(!downloads.isAvailableOffline(areaID: area.id))
        maps.onDownload = nil
        paths.update(isConnected: true)
        downloads.networkChanged()
        downloads.networkChanged()
        try await waitForDownload { downloads.isAvailableOffline(areaID: area.id) }
        #expect(maps.mobilePolicies == [false, false])
    }

    @Test
    func cancellingAnUpdateKeepsTheOriginalAndReleasesTheNextRequest() async throws {
        let area = Self.offlineArea
        let other = ClimbingArea(id: "next", name: "Next", type: area.type, location: area.location)
        let store = try makeOfflineStore()
        try store.save(area: area, routes: [Self.offlineRoute])
        let maps = OfflineMapStoreSpy(downloadedAreaIDs: [area.id])
        maps.onDownload = { try await Task.sleep(for: .seconds(60)) }
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(apiClient: localDownloadClient(), offlineStore: store),
            offlineMapStore: maps
        )
        await downloads.load()
        let first = Task { await downloads.download(area) }
        try await waitForDownload { !maps.mobilePolicies.isEmpty }
        await downloads.download(other)
        #expect(downloads.downloadProgress(for: other.id) == 0)
        maps.onDownload = nil
        await downloads.cancel(area.id)
        await first.value
        try await waitForDownload { downloads.isAvailableOffline(areaID: other.id) }
        #expect(downloads.isAvailableOffline(areaID: area.id))
        #expect(try store.routes(for: area.id) == [Self.offlineRoute])
        #expect(maps.removedAreaIDs.isEmpty)
    }

    @Test
    func interruptedTransfersWaitForConnectivityAndCanBePausedOrCancelled() async throws {
        let area = Self.offlineArea
        let maps = OfflineMapStoreSpy()
        let paths = ConnectivityMonitor()
        paths.update(isConnected: true, usesMobileData: true)
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(
                apiClient: makeFailingClient(), offlineStore: try makeOfflineStore(), connectivity: paths
            ), offlineMapStore: maps
        )
        let task = Task { await downloads.download(area) }
        try await waitForDownload { downloads.queue[area.id]?.mapComplete == true }
        paths.update(isConnected: false)
        downloads.networkChanged()
        await task.value
        #expect(maps.mobilePolicies == [true])
        #expect(downloads.downloadProgress(for: area.id) == 0.8)
        #expect(downloads.notice == nil)
        downloads.pause(area.id)
        #expect(downloads.operation(for: area.id) == .paused)
        paths.update(isConnected: true)
        downloads.networkChanged()
        await downloads.cancel(area.id)
        #expect(maps.downloadedAreaIDsValue.isEmpty)
        #expect(downloads.downloadedAreas.isEmpty)
        #expect(downloads.operation(for: area.id) == .idle)
    }

    @Test
    func transientMapFailureRetriesWithoutASecondTap() async throws {
        let maps = OfflineMapStoreSpy()
        maps.onDownload = { [weak maps] in
            maps?.onDownload = nil
            throw URLError(.networkConnectionLost)
        }
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(apiClient: localDownloadClient(), offlineStore: try makeOfflineStore()),
            offlineMapStore: maps
        )
        await downloads.download(Self.offlineArea)
        #expect(maps.mobilePolicies == [true, true])
        #expect(maps.removedAreaIDs.isEmpty)
        #expect(downloads.isAvailableOffline(areaID: Self.offlineArea.id))
        #expect(downloads.notice == nil)
        #expect(DownloadAttempt.issue(for: APIClientError.httpStatus(503)) == nil)
        #expect(DownloadAttempt.issue(for: APIClientError.httpStatus(404)) == .failed)
    }

    @Test
    func resumesCompletedMapAfterRelaunchWithoutPublishingStaleRoutes() async throws {
        let area = Self.offlineArea
        let paths = ConnectivityMonitor()
        paths.update(isConnected: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let database = try makeOfflineStore()
        try database.save(area: area, routes: [Self.offlineRoute])
        let maps = OfflineMapStoreSpy()
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(
                apiClient: makeFailingClient(), offlineStore: database, connectivity: paths
            ), offlineMapStore: maps, defaults: defaults
        )
        await downloads.load()
        let first = Task { await downloads.download(area) }
        try await waitForDownload { downloads.queue[area.id]?.mapComplete == true }
        paths.update(isConnected: false)
        downloads.networkChanged()
        await first.value
        #expect(!downloads.isAvailableOffline(areaID: area.id))

        let reopened = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(
                apiClient: localDownloadClient(), offlineStore: database, connectivity: paths
            ), offlineMapStore: maps, defaults: defaults
        )
        await reopened.load()
        #expect(!reopened.isAvailableOffline(areaID: area.id))
        #expect(reopened.downloadProgress(for: area.id) == 0.8)
        paths.update(isConnected: true)
        reopened.networkChanged()
        try await waitForDownload { reopened.isAvailableOffline(areaID: area.id) }
        #expect(reopened.queue.jobs.isEmpty)
        #expect(maps.mobilePolicies == [true])
        #expect(try database.routes(for: area.id).isEmpty)
    }

    @Test
    func retryAfterMapLimitSurvivesRelaunchAndPreservesOtherDownloads() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let area = Self.offlineArea
        let other = ClimbingArea(id: "existing", name: "Other", type: .climbingArea, location: area.location)
        let maps = OfflineMapStoreSpy(downloadedAreaIDs: [other.id])
        let database = try makeOfflineStore()
        try database.save(area: other, routes: [])
        func reopen() -> OfflineDownloadsStore {
            OfflineDownloadsStore(
                climbingRepository: ClimbingRepository(apiClient: localDownloadClient(), offlineStore: database),
                offlineMapStore: maps, defaults: defaults
            )
        }

        let first = reopen()
        first.allowsMobileDownloads = false
        await first.load()
        maps.downloadError = TileRegionError.tileCountExceeded("Limit")
        await first.download(area)
        #expect(first.notice?.issue == .mapLimit)
        #expect(!first.isAvailableOffline(areaID: area.id))
        #expect(first.isAvailableOffline(areaID: other.id))
        #expect(maps.removedAreaIDs == [area.id])

        let retry = reopen()
        await retry.load()
        #expect(retry.operation(for: area.id) == .failed(DownloadIssue.mapLimit.rawValue))
        maps.downloadError = nil
        await retry.download(area)
        #expect(maps.mobilePolicies == [false, false])
        #expect(retry.notice == nil)
        let restored = reopen()
        await restored.load()
        #expect(restored.queue.jobs.isEmpty)
        #expect(restored.isAvailableOffline(areaID: area.id))
        #expect(restored.isAvailableOffline(areaID: other.id))
    }

    @Test
    func stalledAndFullStorageFailuresHaveDistinctRetryableStates() async throws {
        let area = Self.offlineArea
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = ClimbingRepository(apiClient: localDownloadClient(), offlineStore: try makeOfflineStore())
        let maps = OfflineMapStoreSpy()
        maps.downloadError = URLError(.networkConnectionLost)
        let stalled = OfflineDownloadsStore(
            climbingRepository: repository, offlineMapStore: maps, defaults: defaults, stallLimit: .milliseconds(60)
        )
        await stalled.download(area)
        #expect(stalled.notice?.issue == .failed)
        #expect(stalled.operation(for: area.id) == .failed("Download failed"))
        #expect(stalled.downloadedAreas == [area])
        #expect(!stalled.isAvailableOffline(areaID: area.id))

        // Only the simulated connection loss should use the accelerated watchdog.
        let downloads = OfflineDownloadsStore(
            climbingRepository: repository, offlineMapStore: maps, defaults: defaults
        )
        await downloads.load()
        #expect(downloads.operation(for: area.id) == .failed("Download failed"))
        #expect(downloads.queue[area.id]?.stagingID == stalled.queue[area.id]?.stagingID)
        maps.downloadError = TileRegionError.diskFull("Disk full")
        await downloads.download(area)
        #expect(downloads.notice?.issue == .storage)
        #expect(downloads.operation(for: area.id) == .failed("Not enough storage"))
        #expect(DownloadAttempt.issue(for: CocoaError(.fileWriteOutOfSpace)) == .storage)
        #expect(DownloadAttempt.issue(for: TileRegionError.tilesetDescriptor("Map")) == .mapUnavailable)
        #expect(DownloadAttempt.issue(for: OfflineTopoStore.StorageError.invalidImage) == .invalidTopo)
        maps.downloadError = nil
        await downloads.download(area)
        #expect(downloads.queue.jobs.isEmpty)
        #expect(downloads.isAvailableOffline(areaID: area.id))
    }
}
