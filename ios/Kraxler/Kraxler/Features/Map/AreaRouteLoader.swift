import Foundation
import Observation

@MainActor
@Observable
final class AreaRouteLoader {
    enum State: Equatable {
        case loading
        case loaded([ClimbingRoute])
        case failed
        case notAvailableOffline
    }

    private(set) var state: State = .loading
    private var areaID: String?
    private var requestID = UUID()

    var routes: [ClimbingRoute]? {
        guard case .loaded(let routes) = state else { return nil }
        return routes
    }

    func load(
        areaID: String, isOffline: Bool = false, fetch: () async throws -> [ClimbingRoute]
    ) async {
        let request = UUID()
        requestID = request
        // Network handovers can restart a request while the card is visible.
        // Leave the list (including an empty result) mounted for the same area.
        if self.areaID != areaID || routes == nil {
            self.areaID = areaID
            state = .loading
        }
        do {
            let result = try await fetch()
            guard request == requestID, !Task.isCancelled else { return }
            if result != routes { state = .loaded(result) }
        } catch is CancellationError {
            return
        } catch ClimbingRepositoryError.notAvailableOffline {
            // A dropped request during an online handover can also throw this
            // error. Only clear existing rows when the app has gone offline.
            guard request == requestID, !Task.isCancelled, isOffline || routes == nil else { return }
            state = .notAvailableOffline
        } catch {
            guard request == requestID, !Task.isCancelled, routes == nil else { return }
            state = .failed
        }
    }
}
