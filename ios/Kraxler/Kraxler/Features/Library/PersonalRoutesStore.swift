import Foundation
import Observation

@MainActor
@Observable
final class PersonalRoutesStore {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    private(set) var routes: [PersonalRoute] = []
    private(set) var loadState: LoadState = .idle

    private let apiClient: APIClient
    private let cache: LibraryCache?
    private let connectivity: ConnectivityMonitor?
    private var hasCompleteSnapshot = false
    private(set) var cacheFailed = false
    private var statesByRouteID: [String: PersonalRouteState] = [:]
    private var loadingRequestID: UUID?
    private var sessionID = UUID()
    private var accountID: String?
    private var hasLoadedLibrary = false
    private var pendingUpdates = Set<String>()
    private var changedDuringLoad = Set<String>()

    init(apiClient: APIClient, cache: LibraryCache? = nil, connectivity: ConnectivityMonitor? = nil) {
        self.apiClient = apiClient
        self.cache = cache
        self.connectivity = connectivity
    }

    func load(force: Bool = false) async {
        if connectivity?.isOffline == true {
            loadingRequestID = nil
            loadState = .loaded
            return
        }
        if !force && (loadingRequestID != nil || hasLoadedLibrary) {
            return
        }

        let hasExistingContent = !routes.isEmpty
        let requestID = UUID()
        // A tab switch or reconnect can start a refresh before the old task finishes.
        loadingRequestID = requestID
        changedDuringLoad = pendingUpdates
        if !hasExistingContent {
            loadState = .loading
        }

        defer {
            if loadingRequestID == requestID { loadingRequestID = nil }
        }

        do {
            let personalRoutes = try await apiClient.personalRoutes()
            try Task.checkCancellation()
            guard loadingRequestID == requestID else { return }
            // A refresh may finish after a tick. Keep edits made since this
            // request began, including removals and writes still in flight.
            routes = routes.filter { changedDuringLoad.contains($0.id) }
                + personalRoutes.filter { !changedDuringLoad.contains($0.id) }
            statesByRouteID = Dictionary(uniqueKeysWithValues: routes.map { ($0.routeId, $0.state) })
            hasLoadedLibrary = true
            hasCompleteSnapshot = true
            persist()
            loadState = .loaded
        } catch {
            guard loadingRequestID == requestID else { return }
            if !routes.isEmpty || hasCompleteSnapshot {
                loadState = .loaded
            } else if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                loadState = .idle
            } else {
                loadState = .failed("Your routes could not be loaded.")
            }
        }
    }

    func cachedState(for routeID: String) -> PersonalRouteState? {
        statesByRouteID[routeID]
    }

    func state(for routeID: String, force: Bool = false) async throws -> PersonalRouteState {
        if connectivity?.isOffline == true {
            return statesByRouteID[routeID] ?? .empty(routeID: routeID)
        }
        if !force || pendingUpdates.contains(routeID) {
            if let state = statesByRouteID[routeID] { return state }
            if hasLoadedLibrary { return .empty(routeID: routeID) }
        }

        let currentSession = sessionID
        let state = try await apiClient.personalRouteState(routeID: routeID)
        try Task.checkCancellation()
        guard sessionID == currentSession else { throw CancellationError() }
        statesByRouteID[routeID] = state
        return state
    }

    func update(
        route: ClimbingRoute,
        areaName: String? = nil,
        climbingAreaID: String? = nil,
        isSaved: Bool,
        isTicked: Bool
    ) async throws -> PersonalRouteState {
        let currentSession = sessionID
        guard pendingUpdates.insert(route.id).inserted else { throw CancellationError() }
        defer {
            if sessionID == currentSession { pendingUpdates.remove(route.id) }
        }
        let previousState = statesByRouteID[route.id] ?? .empty(routeID: route.id)
        let previousRoute = routes.first(where: { $0.routeId == route.id })
        let resolvedAreaName = areaName ?? previousRoute?.areaName
        let resolvedClimbingAreaID = climbingAreaID ?? previousRoute?.climbingAreaId
        let optimisticState = PersonalRouteState(
            routeId: route.id,
            isSaved: isSaved,
            isTicked: isTicked,
            tickedAt: isTicked ? previousState.tickedAt : nil
        )
        apply(optimisticState, to: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID)

        do {
            let confirmedState = try await apiClient.updatePersonalRouteState(
                routeID: route.id,
                isSaved: isSaved,
                isTicked: isTicked
            )
            try Task.checkCancellation()
            guard sessionID == currentSession else { throw CancellationError() }
            apply(confirmedState, to: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID)
            loadState = .loaded
            persist()
            return confirmedState
        } catch {
            guard sessionID == currentSession else { throw CancellationError() }
            apply(previousState, to: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID)
            throw error
        }
    }

    func selectAccount(_ accountID: String?) {
        guard self.accountID != accountID else { return }
        self.accountID = accountID
        reset()
        guard let accountID else { return }
        do {
            guard let snapshot = try cache?.read(for: accountID) else { return }
            routes = snapshot.routes
            hasCompleteSnapshot = snapshot.hasCompleteList
            statesByRouteID = Dictionary(routes.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
            loadState = .loaded
        } catch {
            cacheFailed = true
        }
    }

    private func persist() {
        guard let accountID, let cache else { return }
        do {
            try cache.write(LibrarySnapshot(routes: routes, hasCompleteList: hasCompleteSnapshot), for: accountID)
            cacheFailed = false
        } catch {
            cacheFailed = true
        }
    }

    func reset() {
        sessionID = UUID()
        loadingRequestID = nil
        routes = []
        statesByRouteID = [:]
        pendingUpdates.removeAll()
        changedDuringLoad.removeAll()
        hasLoadedLibrary = false
        hasCompleteSnapshot = false
        cacheFailed = false
        loadState = .idle
    }

    private func apply(
        _ state: PersonalRouteState,
        to route: ClimbingRoute,
        areaName: String?,
        climbingAreaID: String?
    ) {
        if loadingRequestID != nil { changedDuringLoad.insert(route.id) }
        statesByRouteID[route.id] = state

        guard state.isSaved || state.isTicked else {
            routes.removeAll { $0.routeId == route.id }
            return
        }

        let existingRoute = routes.first(where: { $0.routeId == route.id })
        let knownAreaName = areaName ?? existingRoute?.areaName
        let personalRoute = PersonalRoute(
            route: route,
            areaName: knownAreaName,
            climbingAreaId: climbingAreaID ?? existingRoute?.climbingAreaId,
            routeId: route.id,
            isSaved: state.isSaved,
            isTicked: state.isTicked,
            tickedAt: state.tickedAt
        )

        if let index = routes.firstIndex(where: { $0.routeId == route.id }) {
            routes[index] = personalRoute
        } else {
            routes.insert(personalRoute, at: 0)
        }
    }
}
