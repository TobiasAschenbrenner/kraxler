import SwiftUI

struct AreaDetailSheet: View {
    private enum RouteState {
        case loading
        case loaded([ClimbingRoute])
        case failed(String)
        case notAvailableOffline
    }

    let area: ClimbingArea
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let offlineDownloadsStore: OfflineDownloadsStore?

    @Binding var filters: RouteFilters
    let closeCard: () -> Void

    @State private var routeState: RouteState = .loading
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
            .onChange(of: loadedRoutes?.count) { compactHeader = false }
    }

    private var navigationContent: some View {
        let matches = loadedRoutes.map { routes in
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
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, Color(.systemBackground).opacity(0.94)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: AreaActionPill.bottomClearance)
                .allowsHitTesting(false)
            }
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
                    isInCard: true,
                    personalRoutesStore: personalRoutesStore
                )
                .toolbar(.hidden, for: .navigationBar)
                .overlay(alignment: .top) {
                    RouteCardHeader(origin: "area", closeCard: closeCard)
                }
            }
        }
        .containerBackground(.clear, for: .navigation)
    }

    @ViewBuilder
    private func header(routes: [ClimbingRoute]?) -> some View {
        AreaSummaryHeader(
            area: area, routes: routes, totalCount: filters.isEmpty ? nil : loadedRoutes?.count,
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
        switch routeState {
        case .loading: .loading
        case .loaded(let routes): .routes(routes)
        case .failed, .notAvailableOffline: .unavailable
        }
    }

    private var loadedRoutes: [ClimbingRoute]? {
        guard case .loaded(let routes) = routeState else {
            return nil
        }
        return routes
    }

    @ViewBuilder
    private func routeContent(routes: [ClimbingRoute]) -> some View {
        switch routeState {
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

        case .failed(let message):
            VStack(spacing: 18) {
                ContentUnavailableView {
                    Label("Routes unavailable", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") { Task { await loadRoutes() } }
                }
            }
        }
    }

    private func loadRoutes() async {
        routeState = .loading
        do {
            // Keep the full set so the preview, applied list and Clear use
            // the same data, even if the connection drops while filtering.
            let response = try await climbingRepository.routes(for: area.id)
            guard !Task.isCancelled else { return }
            routeState = .loaded(response.value)
        } catch is CancellationError {
            return
        } catch ClimbingRepositoryError.notAvailableOffline {
            guard !Task.isCancelled else { return }
            routeState = .notAvailableOffline
        } catch {
            guard !Task.isCancelled else { return }
            routeState = .failed("The routes for \(area.name) could not be loaded.")
        }
    }
}

private struct RouteRequestKey: Hashable {
    let areaID: String
    let connectionRevision: Int
}
