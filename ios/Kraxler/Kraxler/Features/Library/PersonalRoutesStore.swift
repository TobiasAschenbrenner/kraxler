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
    private var queue = LibrarySyncQueue()
    private var editRevision = 0

    var pendingCount: Int { queue.edits.count }
    var syncFailed: Bool { queue.failed && !queue.isSyncing && connectivity?.isOffline != true }

    // A complete response with no routes is still a valid library, including
    // when it was restored from this account's cache.
    private var hasLibraryContent: Bool { hasCompleteSnapshot || !routes.isEmpty }

    func hasPendingEdit(for routeID: String) -> Bool {
        queue.edits[routeID] != nil
    }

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

        let requestID = UUID()
        // A tab switch or reconnect can start a refresh before the old task finishes.
        loadingRequestID = requestID
        changedDuringLoad = pendingUpdates.union(queue.edits.keys)
        if !hasLibraryContent {
            loadState = .loading
        }

        defer {
            if loadingRequestID == requestID { loadingRequestID = nil }
        }

        do {
            let personalRoutes = try await apiClient.forAccount(accountID).personalRoutes()
            try Task.checkCancellation()
            guard loadingRequestID == requestID else { return }
            // A refresh may finish after a tick. Keep edits made since this
            // request began, including removals and writes still in flight.
            routes = routes.filter { changedDuringLoad.contains($0.id) }
                + personalRoutes.filter { !changedDuringLoad.contains($0.id) }
            rebuildStates()
            hasLoadedLibrary = true
            hasCompleteSnapshot = true
            persist()
            loadState = .loaded
        } catch {
            guard loadingRequestID == requestID else { return }
            if hasLibraryContent {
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
        if connectivity?.isOffline == true || hasPendingEdit(for: routeID) {
            return statesByRouteID[routeID] ?? .empty(routeID: routeID)
        }
        if !force || pendingUpdates.contains(routeID) {
            if let state = statesByRouteID[routeID] { return state }
            if hasLoadedLibrary { return .empty(routeID: routeID) }
        }

        let currentSession = sessionID
        let revision = editRevision
        let state = try await apiClient.forAccount(accountID).personalRouteState(routeID: routeID)
        try Task.checkCancellation()
        guard sessionID == currentSession else { throw CancellationError() }
        if revision != editRevision, let newer = statesByRouteID[routeID] { return newer }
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
        if cache != nil && accountID == nil { throw APIClientError.authenticationRequired }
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
            tickedAt: isTicked ? (previousState.tickedAt ?? Date().ISO8601Format()) : nil
        )
        apply(optimisticState, to: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID)

        if cache != nil {
            let priorEdit = queue.edits[route.id]
            let edit = PendingRouteEdit(
                route: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID,
                from: previousState, to: optimisticState, replacing: priorEdit
            )
            queue.replace(edit, for: route.id)
            guard persist() else {
                queue.replace(priorEdit, for: route.id)
                apply(previousState, to: route, areaName: resolvedAreaName, climbingAreaID: resolvedClimbingAreaID)
                throw LibraryWriteError.storageUnavailable
            }
            loadState = .loaded
            if connectivity?.isOffline != true { Task { await syncPending() } }
            return optimisticState
        }

        // Without durable storage the server must confirm the write before success.
        do {
            let confirmedState = try await apiClient.forAccount(accountID).updatePersonalRouteState(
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

    func eraseLibrary(for id: String) throws {
        if accountID == id { selectAccount(nil) }
        try cache?.remove(for: id)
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
            queue = LibrarySyncQueue(edits: snapshot.pending ?? [:])
            rebuildStates()
            loadState = .loaded
        } catch {
            cacheFailed = true
        }
    }

    func syncPending() async {
        let session = sessionID
        await queue.sync(using: apiClient.forAccount(accountID)) {
            self.sessionID == session && self.connectivity?.isOffline != true
        } confirm: { edit, result in
            self.apply(result, to: edit.route, areaName: edit.areaName, climbingAreaID: edit.climbingAreaID)
            return self.persist()
        }
    }

    @discardableResult
    private func persist() -> Bool {
        guard let accountID, let cache else { return false }
        do {
            let snapshot = LibrarySnapshot(routes: routes, hasCompleteList: hasCompleteSnapshot, pending: queue.edits)
            try cache.write(snapshot, for: accountID)
            cacheFailed = false
            return true
        } catch {
            cacheFailed = true
            return false
        }
    }

    func reset() {
        sessionID = UUID()
        queue = LibrarySyncQueue()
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

    private func rebuildStates() {
        statesByRouteID = Dictionary(routes.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        for id in queue.edits.keys where statesByRouteID[id] == nil {
            statesByRouteID[id] = .empty(routeID: id)
        }
    }

    private func apply(
        _ state: PersonalRouteState,
        to route: ClimbingRoute,
        areaName: String?,
        climbingAreaID: String?
    ) {
        editRevision &+= 1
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

private enum LibraryWriteError: Error { case storageUnavailable }
