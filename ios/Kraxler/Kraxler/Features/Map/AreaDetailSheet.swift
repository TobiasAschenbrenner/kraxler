import SwiftUI

struct AreaDetailSheet: View {
    private enum SheetDestination: String, Identifiable {
        case filters
        var id: String { rawValue }
    }

    private enum RouteState {
        case loading
        case loaded([ClimbingRoute], ClimbingContentSource)
        case failed(String)
        case notAvailableOffline
    }

    let area: ClimbingArea
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let offlineDownloadsStore: OfflineDownloadsStore?

    @Binding var filters: RouteFilters
    let closeCard: () -> Void

    @ScaledMetric(relativeTo: .headline) private var routesHeadingSize: CGFloat = 19
    @State private var routeState: RouteState = .loading
    @State private var sheetDestination: SheetDestination?

    var body: some View {
        navigationContent
            .task(
                id: RouteRequestKey(
                    areaID: area.id,
                    connectionRevision: climbingRepository.connectionRevision)
            ) {
                await loadRoutes()
            }
            .sheet(item: $sheetDestination) { destination in
                switch destination {
                case .filters:
                    RouteFilterSheet(filters: filters, preview: filterPreview, retry: loadRoutes) {
                        filters = $0
                    }
                }
            }
    }

    private var navigationContent: some View {
        let matches = loadedRoutes.map { routes in
            filters.isEmpty ? routes : routes.filter { $0.matches(filters) }
        }
        return NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    areaControlsHeader(routes: matches)
                    routesHeader
                }
                .cardResizeArea()
                if !filters.isEmpty {
                    AppliedRouteFilters(filters: $filters)
                        .padding(.horizontal, KraxlerDesign.pagePadding)
                        .padding(.bottom, 8)
                }
                routeContent(routes: matches ?? [])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, KraxlerDesign.grabberHeight)
            .toolbar(.hidden, for: .navigationBar)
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

    private func areaControlsHeader(routes: [ClimbingRoute]?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            CardHeader {
                OfflineDownloadControl(area: area, offlineDownloadsStore: offlineDownloadsStore)
                Spacer()
                CardCloseButton(action: closeCard)
                    .accessibilityIdentifier("area-detail-close")
            }
            AreaSummaryHeader(area: area, routes: routes, totalCount: filters.isEmpty ? nil : loadedRoutes?.count)
                .padding(.horizontal, KraxlerDesign.pagePadding)
        }
        .padding(.bottom, 8)
    }

    private var routesHeader: some View {
        HStack {
            Text("Routes")
                .font(.system(size: routesHeadingSize, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-routes-heading")
            Spacer()
            Button {
                sheetDestination = .filters
            } label: {
                Image(systemName: filterSymbolName)
            }
            .buttonStyle(KraxlerIconButtonStyle())
            .accessibilityLabel("Filter")
            .accessibilityIdentifier("route-filter-button")
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }

    private var filterPreview: RouteFilterPreview {
        switch routeState {
        case .loading: .loading
        case .loaded(let routes, _): .routes(routes)
        case .failed, .notAvailableOffline: .unavailable
        }
    }

    private var loadedRoutes: [ClimbingRoute]? {
        guard case .loaded(let routes, _) = routeState else {
            return nil
        }
        return routes
    }

    @ViewBuilder
    private func routeContent(routes: [ClimbingRoute]) -> some View {
        switch routeState {
        case .loading:
            RouteListPlaceholder(label: "Loading routes…")

        case .loaded where routes.isEmpty && filters.isEmpty:
            VStack(spacing: 18) {
                ContentUnavailableView(
                    "No routes yet",
                    systemImage: "figure.climbing",
                    description: nil
                )
            }

        case .loaded(_, let source):
            List {
                OfflineDownloadStatus(areaID: area.id, offlineDownloadsStore: offlineDownloadsStore)

                if source == .offline {
                    Label("Showing downloaded routes", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("offline-routes-indicator")
                }

                if routes.isEmpty {
                    ContentUnavailableView {
                        Label(
                            "No matching routes", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("Clear filters") { filters = RouteFilters() }
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(routes) { route in
                            NavigationLink(value: route) {
                                RouteSummaryRow(route: route)
                            }
                            .accessibilityIdentifier("route-link-\(route.id)")
                        }
                    }
                    .listRowBackground(KraxlerDesign.sectionBackground)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)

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
            routeState = .loaded(response.value, response.source)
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

    private var filterSymbolName: String {
        filters.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill"
    }
}

private struct RouteRequestKey: Hashable {
    let areaID: String
    let connectionRevision: Int
}
