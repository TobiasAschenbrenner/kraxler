import SwiftUI
import UIKit

struct MapScreen: View {
    let profile: ProfileStore
    let personalRoutesStore: PersonalRoutesStore
    let climbingRepository: ClimbingRepository
    let offlineDownloadsStore: OfflineDownloadsStore
    let apiClient: APIClient

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mapBackdropBlur) private var backdropBlur

    @AppStorage(MapHand.storageKey) private var hand = MapHand.right
    @State private var model: MapScreenModel
    @State private var camera = MapCamera()
    @State private var locationAuthorization = LocationAuthorizationController()
    @State private var showsLocationSettingsAlert = false
    @State private var hasRequestedInitialLocation = false
    @State private var card: MapCard?
    @State private var isExpanded = false
    @State private var cardDrag: CGFloat = 0
    @State private var areaAwaitingZoom: String?
    @State private var downloadedArea: ClimbingArea?
    @State private var settingsStackID = UUID()
    @State private var searchRoute: SearchRoute?
    // Only Search reveals the map automatically and restores its list height on Back.
    @State private var searchListWasExpanded: Bool?
    @State private var mapHeight: CGFloat = 0
    @State private var searchQuery = ""
    @State private var filters = RouteFilters()

    init(
        profile: ProfileStore,
        personalRoutesStore: PersonalRoutesStore,
        climbingRepository: ClimbingRepository,
        offlineDownloadsStore: OfflineDownloadsStore,
        apiClient: APIClient
    ) {
        self.profile = profile
        self.personalRoutesStore = personalRoutesStore
        self.climbingRepository = climbingRepository
        self.offlineDownloadsStore = offlineDownloadsStore
        self.apiClient = apiClient
        _model = State(initialValue: MapScreenModel(climbingRepository: climbingRepository))
    }

    var body: some View {
        // A drag only repositions the controls and panel. Build Mapbox's
        // annotations and the current navigation stack outside that update.
        let canvas = mapCanvas
        let panel = card.map { cardPanel($0) }
        return MapCardDragReader(translation: $cardDrag) { drag in
            mapWithControls(canvas, drag: drag)
                .overlay(alignment: .bottom) {
                    if let card, let panel {
                        let exit = card.dismissal(mapHeight: mapHeight, expanded: isExpanded, drag: drag)
                        // A swipe must clear the grabber as well as the card.
                        let distance = exit.distance + (drag > 0 ? KraxlerDesign.grabberHeight : 0)
                        // A destination can publish its bottom action mid-slide.
                        // Move the entire panel so late controls inherit its current position.
                        panel
                            .geometryGroup()
                            .transition(reduceMotion ? .identity : .offset(y: distance))
                    }
                }
        }
        .overlayPreferenceValue(SummitStampPreference.self) { ticket in
            if let ticket { ticket.id(ticket.stamp.id) }
        }
        .tint(KraxlerDesign.accent)
        .task(id: climbingRepository.networkRevision) {
            guard !climbingRepository.isOffline else { return }
            await profile.load(using: apiClient)
        }
        .task(id: climbingRepository.networkRevision) { await offlineDownloadsStore.load() }
        .onChange(of: downloadedArea) { _, area in
            guard card == .profile else { return }
            model.markerStore.target = nil
            // Move the map behind Downloads without resizing the navigation stack.
            if let area { recenter(area.location, in: .profile) }
        }
        .onChange(of: searchRoute) { _, route in
            guard card == .search else { return }
            model.markerStore.target = nil
            if let point = route?.mapLocation {
                searchListWasExpanded = isExpanded
                isExpanded = false
                recenter(point, in: .search)
            } else if let searchListWasExpanded {
                isExpanded = searchListWasExpanded
                self.searchListWasExpanded = nil
            }
        }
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

    private var mapCanvas: MapCanvas {
        MapCanvas(
            camera: camera,
            model: model,
            connectionRevision: climbingRepository.connectionRevision,
            loadsRemoteAreas: true,
            showsLocation: locationAuthorization.isAuthorized,
            selectedAreaID: model.markerStore.target?.start == nil
                ? model.markerStore.target?.areaID ?? downloadedArea?.id ?? card?.areaID : nil,
            selectedRouteID: searchRoute?.id ?? card?.routeID,
            hand: hand,
            filters: filters,
            selectMarker: selectMarker,
            onEmptyTap: closeCard
        )
    }

    private func mapWithControls(_ canvas: MapCanvas, drag: CGFloat) -> some View {
        GeometryReader { geometry in
            // Downloads keeps the Settings stack for Back, but its area and
            // route pages use the same map controls as any other climb.
            let visibleCard = downloadedArea.map(MapCard.area) ?? card
            let layout = MapControlsLayout(
                card: visibleCard, expanded: isExpanded, drag: drag,
                height: geometry.size.height, bottomInset: geometry.safeAreaInsets.bottom
            )
            // Restore the controls together as soon as the return drag begins.
            let showsControls = layout.interactive || drag > 0
            ZStack(alignment: .top) {
                canvas
                    .overlay(alignment: .top) {
                        let inset = geometry.safeAreaInsets.top
                        if inset > 0 {
                            Rectangle()
                                .fill(.ultraThinMaterial)
                                .mask(LinearGradient(stops: [
                                    .init(color: .black.opacity(0.82), location: 0.55),
                                    .init(color: .clear, location: 1)
                                ], startPoint: .top, endPoint: .bottom))
                                .frame(height: inset)
                                .offset(y: -inset)
                                .allowsHitTesting(false)
                                .accessibilityRepresentation { EmptyView() }
                        }
                    }

                MapHeader(
                    hand: hand,
                    scale: camera.scale,
                    isOffline: climbingRepository.showsOfflineIndicator,
                    showsProfile: showsControls && visibleCard != .profile,
                    profileOpacity: layout.buttonOpacity,
                    onProfile: { present(.profile) }
                )
                // Closing reveals the header immediately. When resizing, keep
                // the same drag-driven fade as the other map controls.
                .transaction(value: card == nil) { transaction in
                    if card == nil { transaction.animation = nil }
                }
            }
            .overlay(alignment: hand.alignment) {
                if showsControls {
                    MapActions(
                        camera: camera,
                        card: visibleCard,
                        hand: hand,
                        availableHeight: layout.availableHeight,
                        locationAccess: locationAuthorization.accessAction,
                        hasFilters: !filters.isEmpty,
                        onSearch: { present(.search) },
                        onFilters: { present(.filters) },
                        onLibrary: { present(.library) },
                        onLocate: { locate(animated: !reduceMotion) }
                    )
                    .offset(y: -layout.bottom)
                    .opacity(layout.buttonOpacity)
                    .allowsHitTesting(layout.buttonOpacity > 0)
                    .accessibilityHidden(layout.buttonOpacity == 0)
                    .transition(.opacity)
                }
            }
            .allowsHitTesting(layout.interactive)
            .accessibilityHidden(!layout.interactive)
            .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: isExpanded)
            .onChange(of: layout.mapHeight, initial: true) { _, value in mapHeight = value }
        }
        .ignoresSafeArea(.keyboard)
        .blur(radius: backdropBlur)
    }

    private func cardPanel(_ card: MapCard) -> some View {
        let rootControls = CardNavigationControls.root(for: card, dismiss: closeCard)
        return KraxlerCard(
            identifier: card.identifier,
            heightFraction: card.heightFraction,
            isExpanded: $isExpanded,
            translation: $cardDrag,
            onDismiss: closeCard
        ) {
            cardContent(card)
                .id(card)
                .transition(.identity)
                // A new navigation stack can take a layout pass to publish its
                // header. Keep the root button in the same slot during that gap.
                .transformPreference(CardNavigationControls.self) { controls in
                    if controls == nil { controls = rootControls }
                }
        }
        .environment(\.mapCardActions, MapCardActions(
            expand: { isExpanded = true },
            showOnMap: { target in
                model.markerStore.target = target
                isExpanded = false
                switch target {
                case .start(let start):
                    recenter(start.route.location, in: card, minimumZoom: MarkerLayout.startZoom)
                case .area(let area):
                    recenter(area.location, in: card)
                }
            },
            clearMapFocus: { target in
                if model.markerStore.target == target { model.markerStore.target = nil }
            }
        ))
    }

    @ViewBuilder
    private func cardContent(_ destination: MapCard) -> some View {
        switch destination {
        case .filters:
            // Match the hosting boundary of filters opened inside an area.
            // Map gestures and changing map controls stay outside the form.
            NavigationStack {
                RouteFilterSheet(
                    filters: filters, preview: model.filterPreview, retry: model.retryFilterPreview,
                    isMapFilter: true, onBack: closeCard
                ) { filters = $0 }
            }
            .containerBackground(.clear, for: .navigation)
        case .search:
            MapSearchSheet(
                climbingRepository: climbingRepository,
                personalRoutesStore: personalRoutesStore,
                history: profile.searchHistory,
                preferences: profile.preferences,
                location: locationAuthorization.searchLocation(mapLocation: camera.latestLocation),
                query: $searchQuery,
                selectedRoute: $searchRoute,
                listExpanded: searchListWasExpanded ?? isExpanded,
                closeCard: closeCard
            ) { area in
                present(.area(area))
                recenter(area.location, in: .area(area))
            }
        case .area(let area):
            NavigationStack { areaDetail(area) }
                .containerBackground(.clear, for: .navigation)
        case .markers(let marker):
            MarkerCard(
                marker: marker,
                areas: model.visibleAreas,
                climbingRepository: climbingRepository,
                personalRoutesStore: personalRoutesStore,
                openArea: openMapArea,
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
                isOffline: climbingRepository.isOffline,
                offlineDownloadsStore: offlineDownloadsStore,
                apiClient: apiClient,
                store: profile,
                closeCard: closeCard
            ) {
                DownloadedAreasScreen(offlineDownloadsStore: offlineDownloadsStore, selectedArea: $downloadedArea)
                    .navigationDestination(item: $downloadedArea) { area in
                        areaDetail(area, onBack: { downloadedArea = nil })
                    }
            }
            .id(settingsStackID)
        }
    }

    private func areaDetail(_ area: ClimbingArea, onBack: (() -> Void)? = nil) -> some View {
        AreaDetailSheet(
            area: area, climbingRepository: climbingRepository,
            personalRoutesStore: personalRoutesStore, offlineDownloadsStore: offlineDownloadsStore,
            filters: $filters, closeCard: closeCard, onBack: onBack,
            onRoutesLoaded: areaAwaitingZoom == area.id ? { routes in
                guard areaAwaitingZoom == area.id, card?.areaID == area.id else { return }
                areaAwaitingZoom = nil
                let zoom = max(model.markerStore.zoom, MarkerLayout.areaDetailZoom)
                let point = MarkerLayout.areaCenter(area, routes: routes, filters: filters, zoom: zoom)
                recenter(point, in: .area(area), minimumZoom: zoom)
            } : nil
        )
    }

    private func recenter(_ point: GeoJSONPoint, in destination: MapCard, minimumZoom: CGFloat? = nil) {
        camera.recenter(
            on: point.coordinate, coveredHeight: mapHeight * destination.heightFraction,
            animated: !reduceMotion, minimumZoom: minimumZoom
        )
    }

    private func openMapArea(_ area: ClimbingArea) {
        profile.searchHistory.record(area: area, fromMap: true)
        present(.area(area))
        // Reuse the card's first route response for one camera move. Search,
        // Downloads, returning from a route and later reloads keep their own zoom.
        areaAwaitingZoom = area.id
    }

    private func selectMarker(_ marker: ClimbingMarker) {
        if case .areas(let areas, let nearby) = marker, nearby.isEmpty {
            if areas.count == 1 {
                openMapArea(areas[0])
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
        if destination == card {
            // The avatar is a shortcut to Settings. Only this shortcut
            // resets the stack. Ordinary Back keeps the Downloads position.
            guard destination == .profile, downloadedArea != nil else { return }
            settingsStackID = UUID()
        }
        // Animate the sheet entering the map. A pin switch replaces only its
        // contents, so the two navigation stacks never animate over each other.
        let opening = card == nil
        withAnimation(opening && !reduceMotion ? .easeOut(duration: 0.28) : nil) {
            isExpanded = false
            cardDrag = 0
            model.markerStore.target = nil
            areaAwaitingZoom = nil
            downloadedArea = nil
            searchRoute = nil
            searchListWasExpanded = nil
            model.markerStore.showsFilterPreview = destination == .filters
            card = destination
        }
    }

    private func closeCard() {
        guard let current = card else { return }
        let exit = current.dismissal(mapHeight: mapHeight, expanded: isExpanded, drag: cardDrag)
        withAnimation(reduceMotion ? nil : .easeOut(duration: exit.duration)) {
            model.markerStore.target = nil
            areaAwaitingZoom = nil
            downloadedArea = nil
            searchRoute = nil
            searchListWasExpanded = nil
            model.markerStore.showsFilterPreview = false
            // Keep the outgoing panel at its current height. present resets it.
            card = nil
        }
    }

    private func locate(animated: Bool = false) {
        switch locationAuthorization.accessAction {
        case .requestAuthorization, .requestLocation:
            locationAuthorization.requestCurrentLocation(mapLocation: camera.latestLocation) { location in
                let height = isExpanded ? 0 : mapHeight * (card?.heightFraction ?? 0)
                camera.recenter(on: location.coordinate, coveredHeight: height, animated: animated)
            }
        case .openSettings:
            showsLocationSettingsAlert = true
        }
    }
}

private struct MapCardDragReader<Content: View>: View {
    @Binding var translation: CGFloat
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View { content(translation) }
}
