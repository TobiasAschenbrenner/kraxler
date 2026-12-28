import Foundation
import Observation

enum DownloadIssue: String, Codable {
    case mobileDisabled = "Please enable mobile downloads"
    case storage = "Not enough storage"
    case mapLimit = "Offline map limit reached"
    case mapUnavailable = "Offline map unavailable"
    case invalidTopo = "Topo image unavailable"
    case failed = "Download failed"
    case removal = "Removal failed"
}

struct DownloadNotice: Identifiable, Equatable {
    let id = UUID()
    let areaID: String
    let issue: DownloadIssue
}

struct AreaTransfer: Codable, Identifiable {
    enum Status: Codable, Equatable {
        case pending, paused, failed(DownloadIssue)
    }

    let area: ClimbingArea
    let stagingID: UUID
    var started: Date?
    let keepsMap: Bool
    var status: Status = .pending
    var progress = 0.0
    var mapComplete = false
    var id: String { area.id }
}

/// Only small resumable checkpoints live here. The authoritative offline
/// inventory still comes from SwiftData, validated images and Mapbox.
@Observable
final class DownloadQueue {
    private static let key = "offline.areaTransfers.v1"
    private let defaults: UserDefaults?
    private(set) var jobs: [AreaTransfer] = []

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        if let data = defaults?.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([AreaTransfer].self, from: data) {
            jobs = saved
        }
    }

    subscript(id: String) -> AreaTransfer? {
        jobs.first { $0.id == id }
    }

    func enqueue(_ area: ClimbingArea, keepsMap: Bool) {
        jobs.removeAll { $0.id == area.id }
        jobs.append(AreaTransfer(area: area, stagingID: UUID(), keepsMap: keepsMap))
        save()
    }

    func beginNext() -> AreaTransfer? {
        guard let index = jobs.firstIndex(where: { $0.status == .pending }) else { return nil }
        if jobs[index].started == nil {
            jobs[index].started = .now
            save()
        }
        return jobs[index]
    }

    func remove(_ id: String) {
        jobs.removeAll { $0.id == id }
        save()
    }

    func setStatus(_ status: AreaTransfer.Status, for id: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].status = status
        save()
    }

    func markMapComplete(_ id: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].mapComplete = true
        save()
    }

    func record(_ progress: Double, for id: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        // Never show 100% before the content transaction commits. Avoid a
        // defaults write and a view update for each individual tile.
        let percentage = min(99, (progress * 100).rounded(.down)) / 100
        guard percentage > jobs[index].progress else { return }
        jobs[index].progress = percentage
        save()
    }

    private func save() {
        guard let defaults else { return }
        defaults.set(try? JSONEncoder().encode(jobs), forKey: Self.key)
    }
}
