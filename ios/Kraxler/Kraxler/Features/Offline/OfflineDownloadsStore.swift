import Foundation
import Observation

@MainActor
@Observable
final class OfflineDownloadsStore {
    enum Operation: Equatable {
        case idle
        case downloading
        case removing
        case failed(String)

        var isInProgress: Bool {
            self == .downloading || self == .removing
        }
    }

    private(set) var manifestsByAreaID: [String: OfflineAreaManifest] = [:]
    private(set) var operationsByAreaID: [String: Operation] = [:]
    private(set) var downloadedMapAreaIDs: Set<String> = []
    private(set) var downloadedTopoAreaIDs: Set<String> = []
    private(set) var downloadProgressByAreaID: [String: Double] = [:]

    private let climbingRepository: ClimbingRepository
    private let offlineMapStore: OfflineMapStore
    @ObservationIgnored private var inventoryRequest: UUID?

    var downloadedAreaCount: Int { manifestsByAreaID.count }

    var downloadedManifests: [OfflineAreaManifest] {
        manifestsByAreaID.values.sorted {
            $0.area.name.localizedStandardCompare($1.area.name) == .orderedAscending
        }
    }

    init(
        climbingRepository: ClimbingRepository,
        offlineMapStore: OfflineMapStore
    ) {
        self.climbingRepository = climbingRepository
        self.offlineMapStore = offlineMapStore
        climbingRepository.updateOfflineInventory([])
    }

    private func publishInventory() {
        let ready = downloadedMapAreaIDs.intersection(downloadedTopoAreaIDs).intersection(manifestsByAreaID.keys)
        climbingRepository.updateOfflineInventory(ready)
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
        if let areaIDs { downloadedMapAreaIDs = areaIDs }
        publishInventory()
    }

    func manifest(for areaID: String) -> OfflineAreaManifest? {
        manifestsByAreaID[areaID]
    }

    func operation(for areaID: String) -> Operation {
        operationsByAreaID[areaID] ?? .idle
    }

    func downloadProgress(for areaID: String) -> Double? {
        downloadProgressByAreaID[areaID]
    }

    func isAvailableOffline(areaID: String) -> Bool {
        manifestsByAreaID[areaID] != nil
            && downloadedMapAreaIDs.contains(areaID)
            && downloadedTopoAreaIDs.contains(areaID)
    }

    func hasIncompleteDownload(areaID: String) -> Bool {
        hasAnyDownload(areaID: areaID) && !isAvailableOffline(areaID: areaID)
    }

    func hasAnyDownload(areaID: String) -> Bool {
        manifestsByAreaID[areaID] != nil || downloadedMapAreaIDs.contains(areaID)
    }

    func download(_ area: ClimbingArea) async {
        guard !operation(for: area.id).isInProgress else {
            return
        }

        operationsByAreaID[area.id] = .downloading
        downloadProgressByAreaID[area.id] = 0
        defer { downloadProgressByAreaID[area.id] = nil }
        let hadMapBeforeDownload = downloadedMapAreaIDs.contains(area.id)

        do {
            try await offlineMapStore.downloadMap(for: area, allowsCellular: true) { [weak self] progress in
                self?.downloadProgressByAreaID[area.id] = progress * 0.8
            }

            try Task.checkCancellation()
            let manifest = try await climbingRepository.download(area) { [weak self] progress in
                self?.downloadProgressByAreaID[area.id] = 0.8 + progress * 0.2
            }
            // The repository has committed this package. Publish it even if
            // the calling view disappeared just as the save completed.
            inventoryRequest = nil
            downloadedMapAreaIDs.insert(area.id)
            manifestsByAreaID[area.id] = manifest
            downloadedTopoAreaIDs.insert(area.id)
            publishInventory()
            operationsByAreaID[area.id] = .idle
        } catch {
            if !hadMapBeforeDownload {
                try? await offlineMapStore.removeMap(for: area.id)
                inventoryRequest = nil
                downloadedMapAreaIDs.remove(area.id)
            }
            if error is CancellationError || Task.isCancelled {
                operationsByAreaID[area.id] = .idle
            } else {
                operationsByAreaID[area.id] = .failed(
                    "The area could not be downloaded. Check your connection and try again."
                )
            }
        }
    }

    func remove(areaID: String) async {
        guard !operation(for: areaID).isInProgress else {
            return
        }

        operationsByAreaID[areaID] = .removing

        do {
            try await offlineMapStore.removeMap(for: areaID)
            inventoryRequest = nil
            downloadedMapAreaIDs.remove(areaID)
            try climbingRepository.removeDownload(for: areaID)
            manifestsByAreaID[areaID] = nil
            downloadedTopoAreaIDs.remove(areaID)
            publishInventory()
            operationsByAreaID[areaID] = .idle
        } catch {
            await load()
            operationsByAreaID[areaID] = .failed(
                "The downloaded area could not be removed. Please try again."
            )
        }
    }
}
