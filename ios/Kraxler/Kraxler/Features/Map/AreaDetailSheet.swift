import SwiftUI

enum AreaOrigin {
    case map, search, downloads

    var backID: String? {
        switch self {
        case .map: nil
        case .search: "search-area-back"
        case .downloads: "area-downloads-back"
        }
    }
}

struct AreaDetailSheet: View {
    let area: ClimbingArea
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let offlineDownloadsStore: OfflineDownloadsStore?

    @Binding var filters: RouteFilters
    let closeCard: () -> Void
    let origin: AreaOrigin
    var onRoutesLoaded: (([ClimbingRoute]) -> Void)?

    @State private var routeLoader = AreaRouteLoader()
    @State private var destinationVisible = false
    @State private var showsFilters = false
    @State private var isVisible = false
    @Environment(\.isMapCardExpanded) private var expanded

    var body: some View {
        navigationContent
            .task(
                id: RouteRequestKey(
                    areaID: area.id,
                    connectionRevision: climbingRepository.connectionRevision)
            ) {
                await loadRoutes()
            }
            // Tapping the pin again can request a zoom with the list already loaded.
            .onChange(of: onRoutesLoaded == nil ? .loading : routeLoader.state, initial: true) { _, state in
                if case .loading = state { return }
                onRoutesLoaded?(routeLoader.routes ?? [])
            }
            .task(id: climbingRepository.connectionRevision) {
                if !climbingRepository.isOffline { await personalRoutesStore?.load() }
            }
            .task(id: downloadNotice?.id) {
                if let downloadNotice {
                    AccessibilityNotification.Announcement(downloadNotice.issue.rawValue).post()
                }
            }
    }

    private var navigationContent: some View {
        let matches = routeLoader.routes.map { routes in
            filters.isEmpty ? routes : routes.filter { $0.matches(filters) }
        }
        let summary = AreaSummaryHeader(
            area: area, routes: matches,
            origin: origin, filters: $filters, issue: downloadNotice?.issue
        )
        return routeContent(summary: summary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(AreaHeaderScroll(summary: summary, closeCard: closeCard))
            .modifier(AreaContentFrame(isEmpty: matches?.isEmpty == true))
            .scrollEdgeEffectHidden(for: .bottom)
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
            // During Back, travel with the area behind the departing screen.
            // Once it leaves, the outer card anchors the pill through live resizes.
            .overlay(alignment: .bottomTrailing) {
                if isVisible && destinationVisible {
                    areaActions
                        .padding(.trailing, expanded ? 0 : -KraxlerDesign.halfCardInset)
                        .transition(.identity)
                }
            }
            .preference(key: CardActionPreference.self,
                        value: isVisible && !destinationVisible && !showsFilters ? .area(areaActions) : nil)
            .cardBackNavigation(enabled: origin != .map)
            .cardPageBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsFilters) {
                RouteFilterSheet(
                    filters: $filters, preview: filterPreview, retry: loadRoutes,
                    onBack: { showsFilters = false }
                )
                .onAppear(perform: hideAreaActions)
                .onDisappear { destinationVisible = false }
            }
    }

    private func hideAreaActions() {
        isVisible = false
        destinationVisible = true
    }

    private var areaActions: AreaActionPill {
        AreaActionPill(
            area: area, downloads: offlineDownloadsStore,
            filterCount: filters.activeTags.count, showFilters: { showsFilters = true }
        )
    }

    private func routeDetail(_ route: ClimbingRoute) -> some View {
        RouteDetailScreen(
            routeID: route.id,
            climbingRepository: climbingRepository,
            initialRoute: route,
            areaName: area.name,
            climbingAreaID: area.type == .climbingArea ? area.id : nil,
            area: area,
            header: RouteCardHeader(origin: "area", closeCard: closeCard),
            personalRoutesStore: personalRoutesStore
        )
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: hideAreaActions)
        .onDisappear { destinationVisible = false }
    }

    private var downloadNotice: DownloadNotice? {
        guard let notice = offlineDownloadsStore?.notice, notice.areaID == area.id else { return nil }
        return notice
    }

    private var filterPreview: RouteFilterPreview {
        switch routeLoader.state {
        case .loading: .loading
        case .loaded(let routes): .routes(routes)
        case .failed, .notAvailableOffline: .unavailable
        }
    }

    @ViewBuilder
    private func routeContent(summary: AreaSummaryHeader) -> some View {
        if let routes = summary.routes, !routes.isEmpty {
            AreaRouteList(
                summary: summary, routes: routes, personalRoutesStore: personalRoutesStore, destination: routeDetail
            )
            .id(filters)
        } else {
            VStack(spacing: 0) {
                summary.padding(.horizontal, KraxlerDesign.pagePadding)
                routeStatus
            }
        }
    }

    @ViewBuilder
    private var routeStatus: some View {
        switch routeLoader.state {
        case .loading:
            DelayedPlaceholder(enabled: origin == .search) {
                RouteListPlaceholder(label: "Loading routes…")
            }

        case .loaded:
            emptyState.padding(.bottom, AreaActionPill.bottomClearance)

        case .notAvailableOffline:
            ContentUnavailableView("Not Available Offline", systemImage: "wifi.slash")

        case .failed:
            VStack(spacing: 18) {
                ContentUnavailableView {
                    Label("Routes Unavailable", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("The routes for \(area.name) could not be loaded.")
                } actions: {
                    Button("Try Again") { Task { await loadRoutes() } }
                        .buttonStyle(KraxlerPillButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if filters.isEmpty {
            ContentUnavailableView("No Routes Yet", systemImage: "figure.climbing")
        } else {
            ContentUnavailableView("No Matching Routes", systemImage: KraxlerDesign.filterIcon)
        }
    }

    private func loadRoutes() async {
        // Filtering and its preview both need the full set, including offline.
        await routeLoader.load(areaID: area.id, isOffline: climbingRepository.isOffline) {
            try await climbingRepository.routes(for: area.id).value
        }
    }
}

// NavigationStack can settle before the card does. Read the changing height
// here so resizing the empty state doesn't rerun the route filter.
private struct AreaContentFrame: ViewModifier {
    let isEmpty: Bool
    @Environment(\.mapCardContentHeights) private var heights
    @Environment(\.cardExpansion) private var expansion

    private var cardHeight: CGFloat? {
        guard isEmpty, let heights, let expansion else { return nil }
        return heights.lowerBound + (heights.upperBound - heights.lowerBound) * expansion
    }

    func body(content: Content) -> some View {
        content
            .frame(height: cardHeight, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct RouteRequestKey: Hashable {
    let areaID: String
    let connectionRevision: Int
}
