import CoreLocation
import Foundation
import Observation

nonisolated enum ClimbingContentSource: Equatable, Sendable {
    case remote
    case offline
}

nonisolated struct ClimbingContentResponse<Value: Sendable>: Sendable {
    let value: Value
    let source: ClimbingContentSource
}

enum ClimbingRepositoryError: Error, Equatable {
    case offlineStoreUnavailable
    case downloadedContentUnavailable
    case notAvailableOffline
}

@MainActor
@Observable
final class ClimbingRepository {
    private let apiClient: APIClient
    private let offlineStore: OfflineClimbingStore?
    private let connectivity: ConnectivityMonitor?
    private let topoStore: OfflineTopoStore

    var isOffline: Bool { connectivity?.isOffline ?? false }
    var hasNetworkPath: Bool { connectivity == nil || networkRevision > 0 }
    var usesMobileData: Bool { connectivity?.usesMobileData ?? false }
    var networkRevision: Int { connectivity?.revision ?? 0 }
    var connectionRevision: Int { networkRevision &+ inventoryRevision }
    // A handover can restart a request without invalidating the visible catalog.
    enum SearchScope: Equatable {
        case online
        case downloads(inventory: Int)
    }

    var searchScope: SearchScope {
        isOffline ? .downloads(inventory: inventoryRevision) : .online
    }

    private var inventoryRevision = 0
    private let discoveryCache = DiscoveryCache()
    private var usableAreaIDs: Set<String>?

    // Keep only the locally bundled asset name. Opening a tick never loads a
    // topo or requests an entire crag just to determine its dominant style.
    @ObservationIgnored private var areaIllustrations: [String: String] = [:]

    func illustration(for route: ClimbingRoute, parentID: String?) -> String {
        let id = parentID ?? route.climbingArea?.id ?? route.areaId
        return areaIllustrations[id] ?? ClimbingArea.illustration(id: id, discipline: route.discipline)
    }

    func updateOfflineInventory(_ areaIDs: Set<String>) {
        guard usableAreaIDs != areaIDs else { return }
        usableAreaIDs = areaIDs
        if isOffline { inventoryRevision &+= 1 }
    }

    func downloadedArea(for routeID: String) -> ClimbingArea? {
        try? offlineStore?.area(containing: routeID, allowed: usableAreaIDs)
    }

    private func isUsable(_ areaID: String) -> Bool {
        usableAreaIDs?.contains(areaID) ?? true
    }

    var showsOfflineIndicator: Bool { connectivity?.showsOfflineIndicator ?? false }

    init(
        apiClient: APIClient,
        offlineStore: OfflineClimbingStore? = nil,
        connectivity: ConnectivityMonitor? = nil,
        topoStore: OfflineTopoStore? = nil
    ) {
        self.apiClient = apiClient
        self.offlineStore = offlineStore
        self.connectivity = connectivity
        self.topoStore = topoStore ?? OfflineTopoStore()
    }

    func areas(in bounds: MapBounds) async throws -> ClimbingContentResponse<[ClimbingArea]> {
        try Task.checkCancellation()
        if isOffline { return try downloadedAreas(in: bounds) }
        do {
            return ClimbingContentResponse(value: try await apiClient.areas(in: bounds), source: .remote)
        } catch {
            try Self.checkCancellation(error)
            let cached = try downloadedAreas(in: bounds)
            guard !cached.value.isEmpty || isOffline || Self.isConnectionLoss(error) else { throw error }
            return cached
        }
    }

    func mapRoutes(in bounds: MapBounds) async throws -> [MapRoute] {
        try Task.checkCancellation()
        if isOffline { return try offlineStore?.mapRoutes(in: bounds, allowed: usableAreaIDs) ?? [] }
        do {
            return try await apiClient.mapRoutes(in: bounds)
        } catch {
            try Self.checkCancellation(error)
            guard isOffline || Self.isConnectionLoss(error) else { throw error }
            return try offlineStore?.mapRoutes(in: bounds, allowed: usableAreaIDs) ?? []
        }
    }

    func routes(
        for areaID: String,
        filters: RouteFilters = RouteFilters()
    ) async throws -> ClimbingContentResponse<[ClimbingRoute]> {
        let response = try await fetchRoutes(for: areaID, filters: filters)
        if filters.isEmpty, !response.value.isEmpty {
            let style = ClimbingRoute.Discipline.dominant(in: response.value.lazy.map(\.discipline))
            areaIllustrations[areaID] = ClimbingArea.illustration(id: areaID, discipline: style)
        }
        return response
    }

    private func fetchRoutes(
        for areaID: String, filters: RouteFilters
    ) async throws -> ClimbingContentResponse<[ClimbingRoute]> {
        try Task.checkCancellation()
        if isOffline { return try downloadedRoutes(for: areaID, filters: filters) }
        do {
            // The server compares ranks within a single system. Match bounded
            // grade filters locally so converted grades survive the request.
            if filters.gradeMin != nil || filters.gradeMax != nil {
                let routes = try await apiClient.routes(for: areaID)
                return ClimbingContentResponse(value: routes.filter { $0.matches(filters) }, source: .remote)
            }
            return ClimbingContentResponse(
                value: try await apiClient.routes(for: areaID, filters: filters), source: .remote
            )
        } catch {
            try Self.checkCancellation(error)
            if let offlineStore, try offlineStore.manifest(for: areaID) != nil {
                return try downloadedRoutes(for: areaID, filters: filters)
            }
            if isOffline || Self.isConnectionLoss(error) { throw ClimbingRepositoryError.notAvailableOffline }
            throw error
        }
    }

    func route(id routeID: String) async throws -> ClimbingContentResponse<ClimbingRoute> {
        try Task.checkCancellation()
        if isOffline { return try downloadedRoute(id: routeID) }
        do {
            return ClimbingContentResponse(value: try await apiClient.route(id: routeID), source: .remote)
        } catch {
            try Self.checkCancellation(error)
            if let route = try offlineStore?.route(id: routeID, allowed: usableAreaIDs) {
                return ClimbingContentResponse(value: route, source: .offline)
            }
            if isOffline || Self.isConnectionLoss(error) { throw ClimbingRepositoryError.notAvailableOffline }
            throw error
        }
    }

    // Older servers omit the parent on route details. Match by ID only, never
    // use an arbitrary nearby marker or pretend the route is the area's centre.
    func areaForRoute(_ route: ClimbingRoute, parentID: String?) async -> ClimbingArea? {
        let id = parentID ?? route.areaId
        if let local = downloadedArea(for: route.id) { return local }
        guard !isOffline else { return nil }
        let point = route.location.coordinate
        let bounds = MapBounds(
            west: point.longitude - 0.1, south: point.latitude - 0.1,
            east: point.longitude + 0.1, north: point.latitude + 0.1
        )
        return try? await apiClient.areas(in: bounds).first { $0.id == id }
    }

    func prepareSearchAreas() async {
        guard hasNetworkPath, !isOffline, !Task.isCancelled else { return }
        _ = try? await discoveryCache.index(revision: connectionRevision, client: apiClient)
    }

    func discovery(near location: CLLocation?, preferences: ProfilePreferences = .init(styles: []),
                   excluding ticked: Set<String> = [],
                   onPreview: (@MainActor (SearchDiscovery) -> Void)? = nil) async throws -> SearchDiscovery {
        let revision = connectionRevision
        let catalog = try await loadDiscovery(near: location, preferences: preferences, excluding: ticked,
                                              onPreview: onPreview)
        try Task.checkCancellation()
        guard revision == connectionRevision else { throw CancellationError() }
        for area in catalog.areas where area.routeCount != nil {
            areaIllustrations[area.id] = area.rock
        }
        return catalog
    }

    private func loadDiscovery(near location: CLLocation?, preferences: ProfilePreferences,
                               excluding ticked: Set<String>,
                               onPreview: (@MainActor (SearchDiscovery) -> Void)?) async throws -> SearchDiscovery {
        let revision = connectionRevision
        if !isOffline {
            do {
                let index = try await discoveryCache.index(revision: revision, client: apiClient)
                try Task.checkCancellation()
                guard revision == connectionRevision else { throw CancellationError() }
                let ordered = await SearchDiscovery.orderForDisplay(index.areas, near: location)
                guard let requested = SearchDiscovery.routeWindow(for: ordered) else {
                    return SearchDiscovery(ordered: ordered, entries: [], source: .remote)
                }

                func prepare(_ snapshot: DiscoveryCache.Snapshot) async throws -> SearchDiscovery {
                    let result = await SearchDiscovery.prepare(
                        ordered: ordered, entries: snapshot.entries, source: .remote, window: snapshot.window,
                        preferences: preferences, excluding: ticked
                    )
                    try Task.checkCancellation()
                    guard revision == connectionRevision else { throw CancellationError() }
                    return result
                }

                // Area names and recent visits can be used before the heavier route request.
                if let onPreview, !index.covers(requested) {
                    onPreview(try await prepare(index))
                }
                let snapshot = try await discoveryCache.summaries(in: requested, for: index, client: apiClient)
                let nearby = try await prepare(snapshot)
                guard nearby.needsMoreMatches(nearby.suggestions, for: preferences),
                      let wider = SearchDiscovery.routeWindow(for: ordered, limit: ordered.count),
                      !snapshot.covers(wider) else { return nearby }

                onPreview?(nearby)
                do {
                    let expanded = try await discoveryCache.summaries(in: wider, for: snapshot, client: apiClient)
                    return try await prepare(expanded)
                } catch {
                    try Self.checkCancellation(error)
                    if isOffline || Self.isConnectionLoss(error) { throw error }
                    return nearby
                }
            } catch {
                try Self.checkCancellation(error)
                guard isOffline || Self.isConnectionLoss(error) else { throw error }
            }
        }
        // Never mix cached online IDs with the usable download inventory.
        let local = try downloadedAreas(in: .world)
        let entries = try offlineStore?.mapRoutes(in: .world, allowed: usableAreaIDs) ?? []
        let ordered = await SearchDiscovery.orderForDisplay(local.value, near: location)
        return await SearchDiscovery.prepare(ordered: ordered, entries: entries, source: .offline, window: .world,
                                             preferences: preferences, excluding: ticked)
    }

    func searchRoutes(in response: ClimbingContentResponse<SearchResults>) -> [SearchRoute] {
        response.value.routes.map { route in
            let parent = response.source == .remote
                ? discoveryCache.area(for: route)
                : response.value.downloadedParents[route.id]
            let area = route.climbingArea ?? parent ?? response.value.areas.first { $0.id == route.areaId }
            return SearchRoute(route: route, area: area)
        }
    }

    func search(_ query: String) async throws -> ClimbingContentResponse<SearchResults> {
        try Task.checkCancellation()
        if isOffline { return try downloadedSearch(query) }
        do {
            return ClimbingContentResponse(value: try await apiClient.search(query), source: .remote)
        } catch {
            try Self.checkCancellation(error)
            let local = try downloadedSearch(query)
            // Don't present an empty local search as a successful online result.
            guard isOffline || Self.isConnectionLoss(error) || !local.value.isEmpty else {
                throw error
            }
            return local
        }
    }

    private func downloadedAreas(in bounds: MapBounds) throws -> ClimbingContentResponse<[ClimbingArea]> {
        ClimbingContentResponse(value: try offlineStore?.areas(in: bounds).filter { isUsable($0.id) } ?? [], source: .offline)
    }

    private func downloadedRoutes(
        for areaID: String, filters: RouteFilters
    ) throws -> ClimbingContentResponse<[ClimbingRoute]> {
        guard isUsable(areaID), let offlineStore, try offlineStore.manifest(for: areaID) != nil else {
            throw ClimbingRepositoryError.notAvailableOffline
        }
        return ClimbingContentResponse(
            value: try offlineStore.routes(for: areaID).filter { $0.matches(filters) }, source: .offline
        )
    }

    private func downloadedRoute(id routeID: String) throws -> ClimbingContentResponse<ClimbingRoute> {
        guard let route = try offlineStore?.route(id: routeID, allowed: usableAreaIDs) else {
            throw ClimbingRepositoryError.notAvailableOffline
        }
        return ClimbingContentResponse(value: route, source: .offline)
    }

    private func downloadedSearch(_ query: String) throws -> ClimbingContentResponse<SearchResults> {
        ClimbingContentResponse(
            value: try offlineStore?.search(query, allowed: usableAreaIDs) ?? SearchResults(areas: [], routes: []), source: .offline
        )
    }

    private static func checkCancellation(_ error: Error) throws {
        if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
            throw CancellationError()
        }
    }

    private static func isConnectionLoss(_ error: Error) -> Bool {
        guard let error = error as? URLError else { return false }
        return [.notConnectedToInternet, .networkConnectionLost].contains(error.code)
    }

    @discardableResult
    func download(
        _ area: ClimbingArea,
        stagingID: UUID? = nil,
        allowsCellular: Bool = true,
        imageProgress: (Double) -> Void = { _ in }
    ) async throws -> OfflineAreaManifest {
        guard let offlineStore else {
            throw ClimbingRepositoryError.offlineStoreUnavailable
        }

        let routes = try await apiClient.routes(for: area.id, allowsCellular: allowsCellular)
        try Task.checkCancellation()
        let downloadID = try await topoStore.prepareDownload(
            routes: routes, stagingID: stagingID, allowsCellular: allowsCellular, progress: imageProgress
        )
        do {
            try Task.checkCancellation()
            try offlineStore.save(area: area, routes: routes, topoDownloadID: downloadID)
        } catch {
            if stagingID == nil, let downloadID { try? topoStore.remove(downloadID: downloadID) }
            throw error
        }
        topoStore.finishDownload(downloadID ?? stagingID?.uuidString)
        topoStore.pruneDownloads(retaining: Set(try offlineStore.manifests().compactMap(\.topoDownloadID)))

        guard let manifest = try offlineStore.manifest(for: area.id) else {
            throw ClimbingRepositoryError.downloadedContentUnavailable
        }
        return manifest
    }

    func protectDownloads(_ ids: [UUID]) {
        topoStore.protectStagingFolders(ids)
    }

    func discardStagingFolder(_ id: UUID) {
        topoStore.finishDownload(id.uuidString)
        // The app can quit between committing SwiftData and retiring a job.
        // Never discard a folder that is now part of a published download.
        guard let manifests = try? offlineStore?.manifests(),
              !manifests.contains(where: { $0.topoDownloadID == id.uuidString }) else { return }
        try? topoStore.remove(downloadID: id.uuidString)
    }

    func finishRemovingDownloads() throws {
        guard let offlineStore, try offlineStore.manifests().isEmpty else {
            throw ClimbingRepositoryError.downloadedContentUnavailable
        }
        try topoStore.removeUnusedDownloads(retaining: [])
    }

    func removeDownload(for areaID: String) throws {
        guard let offlineStore else {
            throw ClimbingRepositoryError.offlineStoreUnavailable
        }
        try offlineStore.remove(areaID: areaID)
        topoStore.pruneDownloads(retaining: Set(try offlineStore.manifests().compactMap(\.topoDownloadID)))
    }

    func hasDownloadedTopos(for manifest: OfflineAreaManifest) -> Bool {
        guard manifest.dataVersion >= OfflineAreaManifest.currentDataVersion,
              let routes = try? offlineStore?.routes(for: manifest.id) else { return false }
        return topoStore.containsImages(for: routes, downloadID: manifest.topoDownloadID)
    }

    func localTopoURLs(for route: ClimbingRoute) -> [String: URL] {
        guard let ids = try? offlineStore?.topoDownloadIDs(for: route.id, allowed: usableAreaIDs) else { return [:] }
        var urls: [String: URL] = [:]
        for topo in route.topos ?? [] {
            urls[topo.id] = ids.lazy.compactMap { self.topoStore.localURL(for: topo.imageUrl, downloadID: $0) }.first
        }
        return urls
    }

    func offlineManifests() throws -> [OfflineAreaManifest] {
        guard let offlineStore else {
            return []
        }
        let manifests = try offlineStore.manifests()
        topoStore.pruneDownloads(retaining: Set(manifests.compactMap(\.topoDownloadID)))
        return manifests
    }
}
