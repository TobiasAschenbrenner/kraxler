import SwiftUI

struct AreaDetailSheet: View {
    let area: ClimbingArea
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let offlineDownloadsStore: OfflineDownloadsStore?

    @Binding var filters: RouteFilters
    let closeCard: () -> Void

    @State private var routeLoader = AreaRouteLoader()
    @State private var showsFilters = false
    @State private var compactHeader = false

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
            .onChange(of: filters) { compactHeader = false }
            .onChange(of: routeLoader.routes?.count) { compactHeader = false }
    }

    private var navigationContent: some View {
        let matches = routeLoader.routes.map { routes in
            filters.isEmpty ? routes : routes.filter { $0.matches(filters) }
        }
        return NavigationStack {
            VStack(spacing: 0) {
                header(routes: matches)
                if let offlineDownloadsStore {
                    OfflineDownloadWarning(areaID: area.id, store: offlineDownloadsStore)
                }
                routeContent(routes: matches ?? [])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, KraxlerDesign.grabberHeight)
            .fadeBehindCardActions()
            .overlay(alignment: .bottomTrailing) {
                AreaActionPill(
                    area: area, downloads: offlineDownloadsStore,
                    filterCount: filters.activeTags.count, showFilters: { showsFilters = true }
                )
            }
            .containerBackground(.clear, for: .navigation)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsFilters) {
                RouteFilterSheet(
                    filters: filters, preview: filterPreview, retry: loadRoutes,
                    onBack: { showsFilters = false }
                ) { filters = $0 }
            }
            .navigationDestination(for: ClimbingRoute.self) { route in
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
            }
        }
        .containerBackground(.clear, for: .navigation)
    }

    @ViewBuilder
    private func header(routes: [ClimbingRoute]?) -> some View {
        AreaSummaryHeader(
            area: area, routes: routes, totalCount: filters.isEmpty ? nil : routeLoader.routes?.count,
            compact: compactHeader, closeCard: closeCard
        )

        if !filters.isEmpty {
            AppliedRouteFilters(filters: $filters)
                .padding(.horizontal, KraxlerDesign.pagePadding)
                .padding(.bottom, 8)
        }

        if !compactHeader {
            HStack {
                Text("Routes")
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("area-routes-heading")
                Spacer()
            }
            .padding(.bottom, 12)
            .padding(.horizontal, KraxlerDesign.pagePadding)
        }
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
                compactHeader: $compactHeader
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
