import Foundation
import MapboxMaps

/// One run of the queue's head. Suspending the run also suspends the
/// no-progress timer. A cancelled SDK callback can't update a later run.
@MainActor
final class DownloadAttempt {
    let areaID: String
    private let stallLimit: Duration
    private var watchdog: Task<Void, Never>?
    private var highWater: Double
    private(set) var timedOut = false
    private(set) var task: Task<Void, Never>?

    init(job: AreaTransfer, stallLimit: Duration) {
        areaID = job.id
        highWater = job.progress
        self.stallLimit = stallLimit
    }

    func start(_ work: @escaping @MainActor () async -> Void) {
        task = Task {
            await work()
            watchdog?.cancel()
            task = nil
        }
        resetTimer()
    }

    func cancel() {
        watchdog?.cancel()
        task?.cancel()
    }

    func advanced(to fraction: Double) -> Bool {
        guard task?.isCancelled == false, fraction.isFinite, fraction > highWater else { return false }
        highWater = fraction
        resetTimer()
        return true
    }

    private func resetTimer() {
        watchdog?.cancel()
        let limit = stallLimit
        watchdog = Task { [weak self] in
            do { try await Task.sleep(for: limit) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.timedOut = true
            self.task?.cancel()
        }
    }

    static func issue(for error: Error) -> DownloadIssue? {
        switch error {
        case TileRegionError.diskFull, StylePackError.diskFull:
            return .storage
        case TileRegionError.partialLoad, TileRegionError.other, StylePackError.other:
            return nil
        case APIClientError.httpStatus(let status) where [408, 429].contains(status) || (500...599).contains(status):
            return nil
        case let error as URLError:
            switch error.code {
            case .networkConnectionLost, .notConnectedToInternet, .timedOut, .cannotFindHost,
                 .dnsLookupFailed, .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff:
                return nil
            default: break
            }
        default: break
        }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteOutOfSpaceError
            || ns.domain == NSPOSIXErrorDomain && ns.code == Int(ENOSPC) {
            return .storage
        }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError, underlying !== ns {
            return issue(for: underlying)
        }
        return .failed
    }
}
