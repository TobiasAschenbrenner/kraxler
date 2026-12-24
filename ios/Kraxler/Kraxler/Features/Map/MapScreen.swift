import SwiftUI
import UIKit

struct MapScreen: View {
    let personalRoutesStore: PersonalRoutesStore
    let climbingRepository: ClimbingRepository
    let offlineDownloadsStore: OfflineDownloadsStore
    let apiClient: APIClient

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage(MapHand.storageKey) private var hand = MapHand.right
    @State private var model: MapScreenModel
    @State private var camera = MapCamera()
    @State private var locationAuthorization = LocationAuthorizationController()
    @State private var showsLocationSettingsAlert = false
    @State private var hasRequestedInitialLocation = false
    @State private var profile = ProfileStore()
    @State private var card: MapCard?
    @State private var isExpanded = false
    @State private var highlightedAreaID: String?
    @State private var mapHeight: CGFloat = 0
    @State private var searchQuery = ""
    @State private var filters = RouteFilters()

    init(
        personalRoutesStore: PersonalRoutesStore,
        climbingRepository: ClimbingRepository,
        offlineDownloadsStore: OfflineDownloadsStore,
        apiClient: APIClient
    ) {
        self.personalRoutesStore = personalRoutesStore
        self.climbingRepository = climbingRepository
        self.offlineDownloadsStore = offlineDownloadsStore
        self.apiClient = apiClient
        _model = State(initialValue: MapScreenModel(climbingRepository: climbingRepository))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                MapCanvas(
                    camera: camera,
                    model: model,
                    connectionRevision: climbingRepository.connectionRevision,
                    loadsRemoteAreas: true,
                    showsLocation: locationAuthorization.isAuthorized,
                    selectedAreaID: highlightedAreaID ?? card?.areaID,
                    selectedRouteID: card?.routeID,
                    coveredHeight: isExpanded ? 0 : geometry.size.height * (card?.heightFraction ?? 0),
                    filters: filters,
                    selectMarker: selectMarker,
                    onEmptyTap: closeCard
                )

                MapHeader(
                    hand: hand,
                    scale: camera.scale,
                    isOffline: climbingRepository.showsOfflineIndicator,
                    profile: profile.value,
                    showsProfile: card == nil,
                    filters: $filters,
                    onProfile: { present(.profile) }
                )
            }
            .overlay(alignment: hand.alignment) {
                if card == nil {
                    MapActions(
                        camera: camera,
                        locationAccess: locationAuthorization.accessAction,
                        hasFilters: !filters.isEmpty,
                        onSearch: { present(.search) },
                        onFilters: { present(.filters) },
                        onLibrary: { present(.library) },
                        onLocate: locate
                    )
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mapHeight = $0 }
        .ignoresSafeArea(.keyboard)
        .overlay(alignment: .bottom) {
            if let card {
                KraxlerCard(
                    identifier: card.identifier,
                    heightFraction: card.heightFraction,
                    isExpanded: $isExpanded,
                    onDismiss: closeCard
                ) {
                    cardContent(card)
                }
                .environment(\.mapCardActions, MapCardActions(
                    expand: { isExpanded = true },
                    showArea: { area in
                        highlightedAreaID = area.id
                        isExpanded = false
                        camera.showArea(area, coveredHeight: mapHeight * card.heightFraction)
                    }
                ))
                .id(card)
                .transition(reduceMotion ? .identity : .move(edge: .bottom))
            }
        }
        .tint(KraxlerDesign.accent)
        .task { await profile.load(using: apiClient) }
        .task(id: climbingRepository.networkRevision) { await offlineDownloadsStore.load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            locationAuthorization.refreshAuthorizationStatus()
            Task { await offlineDownloadsStore.load() }
        }
        .onAppear {
            guard !hasRequestedInitialLocation else { return }
            hasRequestedInitialLocation = true
            if locationAuthorization.accessAction != .openSettings { locate() }
        }
        .onChange(of: locationAuthorization.isAuthorized) { _, isAuthorized in
            if isAuthorized { locate() }
        }
        .alert("Location Off", isPresented: $showsLocationSettingsAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        } message: {
            Text("Allow location access in Settings.")
        }
    }

    @ViewBuilder
    private func cardContent(_ destination: MapCard) -> some View {
        switch destination {
        case .filters:
            RouteFilterSheet(
                filters: filters, preview: model.filterPreview, retry: model.retryFilterPreview,
                onBack: closeCard
            ) { filters = $0 }
        case .search:
            MapSearchSheet(
                climbingRepository: climbingRepository,
                personalRoutesStore: personalRoutesStore,
                isExpanded: $isExpanded,
                query: $searchQuery,
                closeCard: closeCard
            ) { area in
                camera.showSearchResult(area)
                present(.area(area))
            }
        case .area(let area):
            AreaDetailSheet(
                area: area,
                climbingRepository: climbingRepository,
                personalRoutesStore: personalRoutesStore,
                offlineDownloadsStore: offlineDownloadsStore,
                filters: $filters,
                closeCard: closeCard
            )
        case .markers(let marker):
            MarkerCard(
                marker: marker,
                areas: model.visibleAreas,
                climbingRepository: climbingRepository,
                personalRoutesStore: personalRoutesStore,
                openArea: { present(.area($0)) },
                closeCard: closeCard
            )
        case .library:
            LibraryScreen(
                personalRoutesStore: personalRoutesStore,
                climbingRepository: climbingRepository,
                closeCard: closeCard
            )
        case .profile:
            ProfileScreen(
                offlineDownloadsStore: offlineDownloadsStore,
                apiClient: apiClient,
                store: profile,
                closeCard: closeCard
            )
        }
    }

    private func selectMarker(_ marker: ClimbingMarker) {
        if case .areas(let areas, let nearby) = marker, nearby.isEmpty {
            if areas.count == 1 {
                present(.area(areas[0]))
                return
            }
            if camera.expand(areas, from: model.markerStore.zoom, animated: !reduceMotion) {
                closeCard()
                return
            }
        }
        present(.markers(marker))
    }

    private func present(_ destination: MapCard) {
        guard destination != card else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
            isExpanded = false
            highlightedAreaID = nil
            model.markerStore.showsFilterPreview = destination == .filters
            card = destination
        }
    }

    private func closeCard() {
        guard card != nil else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            highlightedAreaID = nil
            model.markerStore.showsFilterPreview = false
            card = nil
            isExpanded = false
        }
    }

    private func locate() {
        switch locationAuthorization.accessAction {
        case .requestAuthorization, .requestLocation:
            locationAuthorization.requestCurrentLocation(mapLocation: camera.latestLocation) { location in
                let height = isExpanded ? 0 : mapHeight * (card?.heightFraction ?? 0)
                camera.showLocation(location, coveredHeight: height)
            }
        case .openSettings:
            showsLocationSettingsAlert = true
        }
    }
}
