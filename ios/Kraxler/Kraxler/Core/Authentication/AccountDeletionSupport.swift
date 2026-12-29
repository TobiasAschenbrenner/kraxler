import Foundation
import UIKit

/// Retry only the interrupted, repeatable step. Never replay a provider prompt,
/// one-use code, local cleanup or the complete sequence.
@MainActor
enum DeletionRetry {
    static func run(_ operation: () async throws -> Void) async throws {
        for delay in [650, 1_500] {
            try Task.checkCancellation()
            do {
                try await operation()
                return
            } catch where isTransient(error) {
                try await Task.sleep(for: .milliseconds(delay))
            }
        }
        try Task.checkCancellation()
        try await operation()
    }

    private static func isTransient(_ error: Error) -> Bool {
        switch error {
        case let APIClientError.httpStatus(code):
            [408, 409, 500, 502, 503, 504].contains(code)
        case VerificationFailure.offline: true
        case let error as URLError:
            [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost,
             .cannotFindHost, .dnsLookupFailed].contains(error.code)
        default: false
        }
    }
}

/// Give a confirmed deletion time to finish if the user switches apps.
/// Expiration leaves the existing per-account recovery marker intact.
@MainActor
final class DeletionBackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Delete Kraxler account") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
