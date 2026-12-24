import Foundation
import Observation

@Observable
@MainActor
final class MapScreenModel {
    enum LoadStatus: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    private let climbingRepository: ClimbingRepository
    private var lastLoadedBounds: MapBounds?
    private var requestID = UUID()
    private var downloadedAreaIDs: Set<String> = []

    private(set) var areas: [ClimbingArea]
    private(set) var loadStatus: LoadStatus
    private(set) var contentSource: ClimbingContentSource?

    let markerStore = MapMarkerStore()

    var visibleAreas: [ClimbingArea] {
        // A sector can also be downloaded independently through Search.
        areas.filter { $0.type == .climbingArea || downloadedAreaIDs.contains($0.id) }
    }

    convenience init(
        apiClient: APIClient,
        initialAreas: [ClimbingArea] = [],
        initialErrorMessage: String? = nil
    ) {
        self.init(
            climbingRepository: ClimbingRepository(apiClient: apiClient),
            initialAreas: initialAreas, initialErrorMessage: initialErrorMessage
        )
    }

    init(
        climbingRepository: ClimbingRepository,
        initialAreas: [ClimbingArea] = [],
        initialErrorMessage: String? = nil
    ) {
        self.climbingRepository = climbingRepository
        areas = initialAreas
        contentSource = initialAreas.isEmpty ? nil : .remote

        if let initialErrorMessage {
            loadStatus = .failed(initialErrorMessage)
        } else if initialAreas.isEmpty {
            loadStatus = .idle
        } else {
            loadStatus = .loaded
        }
        markerStore.updateAreas(visibleAreas)
    }

    var filterPreview: RouteFilterPreview {
        switch loadStatus {
        case .failed: .unavailable
        case .idle, .loading: .loading
        case .loaded: markerStore.filterPreview
        }
    }

    func retryFilterPreview() async {
        if case .failed = loadStatus, let bounds = markerStore.areaBounds {
            await loadAreas(in: bounds, force: true)
        }
        if case .failed = markerStore.routeStatus, let bounds = markerStore.routeBounds {
            await loadMapRoutes(in: bounds)
        }
    }

    func prepareForOfflineWindow() {
        guard climbingRepository.isOffline else { return }
        requestID = UUID()
        areas = []
        lastLoadedBounds = nil
        markerStore.discardRemoteContent()
        loadStatus = .idle
    }

    func loadMapRoutes(in bounds: MapBounds) async {
        await markerStore.loadRoutes(in: bounds, fetch: climbingRepository.mapRoutes(in:))
    }

    func loadAreas(in bounds: MapBounds, force: Bool = false) async {
        guard !bounds.queryRegions.isEmpty, force || bounds != lastLoadedBounds else {
            return
        }

        let currentRequest = UUID()
        requestID = currentRequest
        if areas.isEmpty { loadStatus = .loading }
        defer {
            if currentRequest == requestID && loadStatus == .loading {
                loadStatus = .idle
            }
        }

        do {
            let response = try await climbingRepository.areas(in: bounds)
            guard !Task.isCancelled, requestID == currentRequest else {
                return
            }

            if response.source == .offline {
                downloadedAreaIDs = Set(response.value.map(\.id))
                if climbingRepository.isOffline {
                    areas = response.value
                } else {
                    // A single transport error does not mean the phone lost its connection.
                    areas = areas.filter { !downloadedAreaIDs.contains($0.id) } + response.value
                }
            } else {
                downloadedAreaIDs.removeAll()
                areas = response.value
            }
            markerStore.updateAreas(visibleAreas)
            contentSource = response.source
            lastLoadedBounds = bounds
            loadStatus = .loaded
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, requestID == currentRequest,
                  (error as? URLError)?.code != .cancelled else { return }
            loadStatus = areas.isEmpty ? .failed("Couldn’t load climbing areas.") : .loaded
        }
    }
}
