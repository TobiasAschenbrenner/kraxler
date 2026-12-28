import Foundation
import Observation

@MainActor
@Observable
final class OfflineDownloadsStore {
    enum Operation: Equatable {
        case idle, downloading, paused, removing
        case failed(String)
    }

    private(set) var manifestsByAreaID: [String: OfflineAreaManifest] = [:]
    private(set) var downloadedMapAreaIDs: Set<String> = []
    private(set) var downloadedTopoAreaIDs: Set<String> = []
    private(set) var notice: DownloadNotice?
    private enum Cleanup { case cancelTransfer, removeArea }
    private var cleanup: [String: Cleanup] = [:]
    private var removalFailures: Set<String> = []
    private let climbingRepository: ClimbingRepository
    private let offlineMapStore: OfflineMapStore
    private let defaults: UserDefaults?
    private let stallLimit: Duration
    let queue: DownloadQueue
    @ObservationIgnored private var restoredInventory = false

    @ObservationIgnored private var inventoryRequest: UUID?
    @ObservationIgnored private var active: DownloadAttempt?
    @ObservationIgnored private var clearNotice: Task<Void, Never>?

    private static let mobileKey = "offline.mobileDownloads"
    var allowsMobileDownloads: Bool {
        didSet {
            defaults?.set(allowsMobileDownloads, forKey: Self.mobileKey)
            if allowsMobileDownloads && notice?.issue == .mobileDisabled { notice = nil }
            networkChanged()
        }
    }

    var mobileBlocked: Bool { climbingRepository.usesMobileData && !allowsMobileDownloads }
    private var canTransfer: Bool {
        !climbingRepository.isOffline && !mobileBlocked
            && (allowsMobileDownloads || climbingRepository.hasNetworkPath)
    }

    var downloadedAreaCount: Int { downloadedAreas.count }

    var downloadedAreas: [ClimbingArea] {
        let additions = queue.jobs.filter { manifestsByAreaID[$0.id] == nil }.map(\.area)
        // Hide a removed area immediately. Cancelling an update keeps the
        // previous download visible. Failed removals return with their error.
        let saved = manifestsByAreaID.values.compactMap { cleanup[$0.id] == .removeArea ? nil : $0.area }
        return (additions + saved).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var downloadedManifests: [OfflineAreaManifest] {
        manifestsByAreaID.values.sorted {
            $0.area.name.localizedStandardCompare($1.area.name) == .orderedAscending
        }
    }

    init(
        climbingRepository: ClimbingRepository,
        offlineMapStore: OfflineMapStore,
        defaults: UserDefaults? = nil,
        stallLimit: Duration = .seconds(30 * 60)
    ) {
        self.climbingRepository = climbingRepository
        self.offlineMapStore = offlineMapStore
        self.defaults = defaults
        self.stallLimit = stallLimit
        self.allowsMobileDownloads = defaults?.object(forKey: Self.mobileKey) as? Bool ?? true
        queue = DownloadQueue(defaults: defaults)
        restoredInventory = queue.jobs.isEmpty
        climbingRepository.protectDownloads(queue.jobs.map(\.stagingID))
        climbingRepository.updateOfflineInventory([])
    }

    private func publishInventory() {
        let ready = manifestsByAreaID.keys.filter { isAvailableOffline(areaID: $0) }
        climbingRepository.updateOfflineInventory(Set(ready))
    }

    func load() async {
        do {
            manifestsByAreaID = Dictionary(
                uniqueKeysWithValues: try climbingRepository
                    .offlineManifests()
                    .map { ($0.area.id, $0) }
            )
        } catch {
            // A temporary read error doesn't mean the user's downloads were deleted.
            return
        }

        downloadedTopoAreaIDs = Set(downloadedManifests.filter {
            climbingRepository.hasDownloadedTopos(for: $0)
        }.map(\.id))

        // A download or deletion can finish while Mapbox reads its regions.
        let request = UUID()
        inventoryRequest = request
        let areaIDs = try? await offlineMapStore.downloadedAreaIDs()
        guard inventoryRequest == request, !Task.isCancelled else { return }
        if let areaIDs {
            downloadedMapAreaIDs = areaIDs
            // Recover a commit that finished just before app termination.
            for job in queue.jobs where areaIDs.contains(job.id) && downloadedTopoAreaIDs.contains(job.id) {
                if let started = job.started, let manifest = manifest(for: job.id), manifest.refreshedAt >= started {
                    queue.remove(job.id)
                }
            }
        }
        restoredInventory = true
        startNext()
        publishInventory()
    }

    func hasTransfer(_ id: String) -> Bool { queue[id] != nil }

    func manifest(for areaID: String) -> OfflineAreaManifest? {
        manifestsByAreaID[areaID]
    }

    func operation(for areaID: String) -> Operation {
        if cleanup[areaID] != nil { return .removing }
        if removalFailures.contains(areaID) { return .failed(DownloadIssue.removal.rawValue) }
        switch queue[areaID]?.status {
        case .pending: return .downloading
        case .paused: return .paused
        case .failed(let issue): return .failed(issue.rawValue)
        case nil: return .idle
        }
    }

    func downloadProgress(for areaID: String) -> Double? {
        queue[areaID]?.progress
    }

    func isAvailableOffline(areaID: String) -> Bool {
        // An existing data-only record must not become available just
        // because its new map finished ahead of the routes and photos.
        queue[areaID]?.keepsMap != false
            && manifestsByAreaID[areaID] != nil
            && downloadedMapAreaIDs.contains(areaID)
            && downloadedTopoAreaIDs.contains(areaID)
    }

    func hasIncompleteDownload(areaID: String) -> Bool {
        hasAnyDownload(areaID: areaID) && !isAvailableOffline(areaID: areaID)
    }

    func hasAnyDownload(areaID: String) -> Bool {
        manifestsByAreaID[areaID] != nil || downloadedMapAreaIDs.contains(areaID)
    }

    func networkChanged() {
        if !canTransfer { active?.cancel() }
        else { startNext() }
    }

    func download(_ area: ClimbingArea) async {
        guard cleanup[area.id] == nil, queue[area.id]?.status != .pending else { return }
        guard !mobileBlocked else {
            show(.mobileDisabled, for: area.id)
            return
        }
        notice = nil
        removalFailures.remove(area.id)
        if queue[area.id]?.status == .paused {
            queue.setStatus(.pending, for: area.id)
        } else {
            let keepsMap = queue[area.id]?.keepsMap ?? downloadedMapAreaIDs.contains(area.id)
            queue.enqueue(area, keepsMap: keepsMap)
        }
        startNext()
        if active?.areaID == area.id { await active?.task?.value }
    }

    func pause(_ id: String) {
        guard queue[id]?.status == .pending else { return }
        queue.setStatus(.paused, for: id)
        if active?.areaID == id { active?.cancel() }
    }

    func cancel(_ id: String) async {
        guard let job = queue[id] else { return }
        cleanup[id] = .cancelTransfer
        queue.remove(id)
        if notice?.areaID == id { notice = nil }
        if let active, active.areaID == id {
            active.cancel()
            await active.task?.value
        }
        defer { cleanup[id] = nil }
        // Never clear map caches for a queued request that hasn't run.
        guard job.started != nil else { return }
        if case .failed = job.status { return }
        await discard(job)
    }

    private func show(_ issue: DownloadIssue, for id: String) {
        clearNotice?.cancel()
        notice = DownloadNotice(areaID: id, issue: issue)
        clearNotice = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            self?.notice = nil
        }
    }

    func removeAllForAccountDeletion() async throws {
        guard cleanup.isEmpty else { throw CleanupFailure.incomplete }
        let pending = queue.jobs.map(\.id)
        for id in pending { pause(id) }
        for id in pending { await cancel(id) }

        let manifests = try climbingRepository.offlineManifests()
        let regions = try await offlineMapStore.storedAreaIDs()
        for id in Set(manifests.map(\.id)).union(regions) {
            try Task.checkCancellation()
            await remove(areaID: id)
            guard !removalFailures.contains(id), !hasAnyDownload(areaID: id) else {
                throw CleanupFailure.incomplete
            }
        }
        guard try climbingRepository.offlineManifests().isEmpty,
              try await offlineMapStore.storedAreaIDs().isEmpty else { throw CleanupFailure.incomplete }
        try climbingRepository.finishRemovingDownloads()
    }

    private enum CleanupFailure: Error { case incomplete }

    func remove(areaID: String) async {
        guard queue[areaID] == nil, cleanup[areaID] == nil else {
            return
        }

        cleanup[areaID] = .removeArea
        removalFailures.remove(areaID)
        defer { cleanup[areaID] = nil }

        do {
            try await offlineMapStore.removeMap(for: areaID)
            inventoryRequest = nil
            downloadedMapAreaIDs.remove(areaID)
            try climbingRepository.removeDownload(for: areaID)
            manifestsByAreaID[areaID] = nil
            downloadedTopoAreaIDs.remove(areaID)
            publishInventory()
        } catch {
            await load()
            removalFailures.insert(areaID)
            show(.removal, for: areaID)
        }
    }
}

// Serialize map loads. Mapbox shares a style pack across all areas.
private extension OfflineDownloadsStore {
    func startNext() {
        guard restoredInventory, active == nil, canTransfer, let job = queue.beginNext() else { return }
        let attempt = DownloadAttempt(job: job, stallLimit: stallLimit)
        active = attempt
        attempt.start {
            await self.run(job, attempt: attempt)
            self.active = nil
            self.startNext()
        }
    }

    func run(_ job: AreaTransfer, attempt: DownloadAttempt) async {
        var backoff = 2
        while !Task.isCancelled {
            do {
                let manifest = try await transfer(job, attempt: attempt)
                inventoryRequest = nil
                manifestsByAreaID[job.id] = manifest
                downloadedMapAreaIDs.insert(job.id)
                downloadedTopoAreaIDs.insert(job.id)
                queue.remove(job.id)
                publishInventory()
                return
            } catch {
                if Task.isCancelled || !canTransfer { break }
                if let issue = DownloadAttempt.issue(for: error) {
                    await fail(job, issue: issue)
                    return
                }
                // Connection loss, temporary server errors and partial map loads
                // keep the same queue entry. The watchdog also covers this wait.
                do { try await Task.sleep(for: .seconds(backoff)) } catch { break }
                backoff = min(backoff * 2, 60)
            }
        }
        if attempt.timedOut, queue[job.id]?.status == .pending {
            await fail(job, issue: .failed)
        }
    }

    func transfer(_ job: AreaTransfer, attempt: DownloadAttempt) async throws -> OfflineAreaManifest {
        let progress: @MainActor @Sendable (Double) -> Void = { [weak self, weak attempt] fraction in
            guard let self, let attempt, self.active === attempt, attempt.advanced(to: fraction) else { return }
            self.queue.record(fraction, for: job.id)
        }
        if queue[job.id]?.mapComplete != true || !downloadedMapAreaIDs.contains(job.id) {
            try await offlineMapStore.downloadMap(for: job.area, allowsCellular: allowsMobileDownloads) {
                progress($0 * 0.8)
            }
            try Task.checkCancellation()
            inventoryRequest = nil
            downloadedMapAreaIDs.insert(job.id)
            queue.markMapComplete(job.id)
            progress(0.8)
        }
        try Task.checkCancellation()
        return try await climbingRepository.download(
            job.area, stagingID: job.stagingID, allowsCellular: allowsMobileDownloads
        ) { progress(0.8 + $0 * 0.2) }
    }

    func fail(_ job: AreaTransfer, issue: DownloadIssue) async {
        queue.setStatus(.failed(issue), for: job.id)
        show(issue, for: job.id)
        await discard(job)
    }

    func discard(_ job: AreaTransfer) async {
        climbingRepository.discardStagingFolder(job.stagingID)
        guard !job.keepsMap else { return }
        try? await offlineMapStore.removeMap(for: job.id)
        inventoryRequest = nil
        downloadedMapAreaIDs.remove(job.id)
        publishInventory()
    }
}
