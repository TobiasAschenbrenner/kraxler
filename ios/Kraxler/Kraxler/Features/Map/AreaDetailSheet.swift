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
    @State private var showsFilters = false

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
    }

    private var navigationContent: some View {
        let matches = routeLoader.routes.map { routes in
            filters.isEmpty ? routes : routes.filter { $0.matches(filters) }
        }
        let summary = AreaSummaryHeader(
            area: area, routes: matches, totalCount: filters.isEmpty ? nil : routeLoader.routes?.count,
            filters: $filters, issue: downloadNotice?.issue
        )
        return routeContent(routes: matches ?? [], summary: summary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollingCardHeader { inline in
                CardHeader {
                    if let onBack {
                        CardBackButton(action: onBack)
                            .accessibilityLabel("Back to Downloads")
                            .accessibilityIdentifier("area-downloads-back")
                    }
                    if inline {
                        summary.inlineTitle.transition(.blurReplace)
                    } else {
                        Spacer()
                    }
                    CardCloseButton(action: closeCard)
                        .accessibilityLabel("Close area")
                        .accessibilityIdentifier("area-detail-close")
                }
                .padding(.top, KraxlerDesign.grabberHeight)
                .padding(.bottom, 12)
            }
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
    }

    // Downloads also pushes this area inside Profile. Keep the route on that
    // same view-based stack so Back can retrace the entire path.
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
    private func routeContent(routes: [ClimbingRoute], summary: AreaSummaryHeader) -> some View {
        switch routeLoader.state {
        case .loaded:
            AreaRouteList(
                routes: routes, personalRoutesStore: personalRoutesStore, filters: $filters,
                summary: summary, destination: routeDetail
            )
            .id(filters)
        case .loading:
            summaryWithStatus(summary) { RouteListPlaceholder(label: "Loading routes…") }
        case .notAvailableOffline:
            summaryWithStatus(summary) {
                ContentUnavailableView("Not available offline", systemImage: "wifi.slash")
            }
        case .failed:
            summaryWithStatus(summary) {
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

    private func summaryWithStatus(
        _ summary: AreaSummaryHeader, @ViewBuilder status: () -> some View
    ) -> some View {
        VStack(spacing: 0) {
            summary.padding(.horizontal, KraxlerDesign.pagePadding)
            status().frame(maxHeight: .infinity)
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
