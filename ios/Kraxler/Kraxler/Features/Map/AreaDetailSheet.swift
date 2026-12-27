import SwiftUI

struct AreaDetailSheet: View {
    let area: ClimbingArea
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let offlineDownloadsStore: OfflineDownloadsStore?

    @Binding var filters: RouteFilters
    let closeCard: () -> Void
    var onBack: (() -> Void)?

    @State private var routeLoader = AreaRouteLoader()
    @State private var destinationVisible = false
    @State private var showsFilters = false
    @State private var isVisible = false
    @State private var headerScroll = AreaHeaderScroll()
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
            .task(id: climbingRepository.connectionRevision) {
                if !climbingRepository.isOffline { await personalRoutesStore?.load() }
            }
            .task(id: downloadNotice?.id) {
                if let downloadNotice {
                    AccessibilityNotification.Announcement(downloadNotice.issue.rawValue).post()
                }
            }
            .onChange(of: expanded) { if !expanded { headerScroll.reset() } }
            .onChange(of: filters) { headerScroll.reset() }
            .onChange(of: routeLoader.routes?.count) { headerScroll.reset() }
    }

    private var navigationContent: some View {
        let matches = routeLoader.routes.map { routes in
            filters.isEmpty ? routes : routes.filter { $0.matches(filters) }
        }
        let compact = expanded && headerScroll.compact
        return routeContent(routes: matches ?? [])
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollingCardHeader(compact: compact, showsMaterial: compact || !headerScroll.canCollapse) {
                AreaSummaryHeader(
                    area: area, routes: matches, totalCount: filters.isEmpty ? nil : routeLoader.routes?.count,
                    compact: compact, scroll: headerScroll, closeCard: closeCard,
                    filters: $filters, issue: downloadNotice?.issue
                )
            }
            .fadeBehindCardActions()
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
            .cardBackNavigation(enabled: onBack != nil, action: onBack)
            .containerBackground(.clear, for: .navigation)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsFilters) {
                RouteFilterSheet(
                    filters: filters, preview: filterPreview, retry: loadRoutes,
                    onBack: { showsFilters = false }
                ) { filters = $0 }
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
    private func routeContent(routes: [ClimbingRoute]) -> some View {
        switch routeLoader.state {
        case .loading:
            RouteListPlaceholder(label: "Loading routes…")

        case .loaded:
            AreaRouteList(
                routes: routes, personalRoutesStore: personalRoutesStore, filters: $filters,
                headerScroll: headerScroll, destination: routeDetail
            )
            .id(filters)

        case .notAvailableOffline:
            ContentUnavailableView("Not available offline", systemImage: "wifi.slash")

        case .failed:
            VStack(spacing: 18) {
                ContentUnavailableView {
                    Label("Routes unavailable", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("The routes for \(area.name) could not be loaded.")
                } actions: {
                    Button("Try again") { Task { await loadRoutes() } }
                        .buttonStyle(KraxlerPillButtonStyle())
                }
            }
        }
    }

    private func loadRoutes() async {
        // Filtering and its preview both need the full set, including offline.
        await routeLoader.load(areaID: area.id, isOffline: climbingRepository.isOffline) {
            try await climbingRepository.routes(for: area.id).value
        }
    }
}

private struct RouteRequestKey: Hashable {
    let areaID: String
    let connectionRevision: Int
}
