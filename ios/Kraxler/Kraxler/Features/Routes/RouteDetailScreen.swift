import SwiftUI

struct RouteDetailScreen: View {
    private enum RouteState {
        case loading
        case loaded(ClimbingRoute, ClimbingContentSource)
        case failed(String)
        case notAvailableOffline
    }

    private let routeID: String
    private let climbingRepository: ClimbingRepository
    private let loadsRemoteRoute: Bool
    private let personalRoutesStore: PersonalRoutesStore?
    private let areaName: String?
    private let climbingAreaID: String?
    @Environment(\.isMapCardExpanded) private var expanded
    private let header: RouteCardHeader?
    @State private var area: ClimbingArea?

    @State private var routeState: RouteState
    @State private var titleUnderHeader = false
    @State private var leaving = false
    @Environment(\.dismiss) private var dismiss

    init(
        routeID: String,
        apiClient: APIClient = APIClient(),
        climbingRepository: ClimbingRepository? = nil,
        initialRoute: ClimbingRoute? = nil,
        areaName: String? = nil,
        climbingAreaID: String? = nil,
        area: ClimbingArea? = nil,
        header: RouteCardHeader? = nil,
        loadsRemoteRoute: Bool = true,
        personalRoutesStore: PersonalRoutesStore? = nil
    ) {
        self.routeID = routeID
        self.climbingRepository = climbingRepository ?? ClimbingRepository(apiClient: apiClient)
        self.loadsRemoteRoute = loadsRemoteRoute
        self.personalRoutesStore = personalRoutesStore
        self.areaName = areaName
        self.climbingAreaID = climbingAreaID
        self.header = header
        _area = State(initialValue: area ?? initialRoute?.climbingArea)
        _routeState = State(
            initialValue: initialRoute.map { RouteState.loaded($0, .remote) } ?? .loading
        )
    }

    var body: some View {
        Group {
            if let header {
                content
                    .scrollingCardHeader(showsMaterial: titleUnderHeader) {
                        namedHeader(header)
                            // Fade each line through the lower edge of the bar.
                            // The area name and logo need an opaque backing until
                            // the last line hands off to the compact title.
                            .background {
                                if expanded && !titleUnderHeader {
                                    VStack(spacing: 0) {
                                        KraxlerDesign.cardBackground
                                        LinearGradient(colors: [KraxlerDesign.cardBackground, .clear],
                                                       startPoint: .top, endPoint: .bottom)
                                            .frame(height: KraxlerDesign.sectionSpacing)
                                    }
                                    .allowsHitTesting(false)
                                }
                            }
                    }
                    .scrollEdgeEffectHidden(for: .bottom)
                    .cardPageBackground()
                    .preference(key: CardActionPreference.self,
                                value: mapTarget.map { .route($0, leaving: $leaving) })
                    .onAppear { leaving = false }
                    .cardBackNavigation(enabled: header.showsBack, leaving: $leaving) {
                        leaving = true
                        dismiss()
                    }
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(
            id: RouteContentRequestKey(
                routeID: routeID, connectionRevision: climbingRepository.connectionRevision)
        ) {
            guard loadsRemoteRoute else {
                return
            }

            await loadRoute()
        }
    }

    private var missingDownload: Bool {
        climbingRepository.isOffline && climbingRepository.downloadedArea(for: routeID) == nil
    }

    private var mapTarget: RouteMapTarget? {
        guard case .loaded(let route, _) = routeState, !missingDownload else { return nil }
        return RouteMapTarget(route: route, area: area, climbingAreaID: climbingAreaID)
    }

    private func namedHeader(_ header: RouteCardHeader) -> RouteCardHeader {
        var result = header
        result.areaName = area?.name ?? areaName
        if case .loaded(let route, _) = routeState {
            result.routeName = route.name
            result.compact = expanded && titleUnderHeader
        }
        return result
    }

    @ViewBuilder
    private var content: some View {
        switch routeState {
        case .loading:
            RouteDetailPlaceholder()

        case .loaded(let route, _):
            let parentID = area?.id ?? climbingAreaID
            let images = missingDownload ? [:] : climbingRepository.localTopoURLs(for: route)
            RouteDetailContent(
                route: route, localTopoURLs: images, isInCard: header != nil,
                missingDownload: missingDownload, titleUnderHeader: $titleUnderHeader
            ) {
                if let personalRoutesStore {
                    RouteLogControls(
                        route: route, store: personalRoutesStore, areaName: area?.name ?? areaName,
                        climbingAreaID: parentID,
                        illustration: climbingRepository.illustration(for: route, parentID: parentID)
                    )
                    .id(route.id)
                }
            }

        case .notAvailableOffline:
            ContentUnavailableView("Not available offline", systemImage: "wifi.slash")

        case .failed(let message):
            ContentUnavailableView {
                Label("Route unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") {
                    Task {
                        await loadRoute()
                    }
                }
                .buttonStyle(KraxlerPillButtonStyle())
            }
        }
    }

    private func loadRoute() async {
        let previousState = routeState
        if case .loaded = routeState {} else { routeState = .loading }

        do {
            let response = try await climbingRepository.route(id: routeID)
            guard !Task.isCancelled else {
                return
            }
            routeState = .loaded(response.value, response.source)
            if let parent = response.value.climbingArea {
                area = parent
            } else if area == nil || response.source == .offline {
                let parent = await climbingRepository.areaForRoute(response.value, parentID: climbingAreaID)
                guard !Task.isCancelled else { return }
                area = parent
            }
        } catch is CancellationError {
            return
        } catch ClimbingRepositoryError.notAvailableOffline {
            guard !Task.isCancelled else { return }
            if case .loaded = previousState {
                routeState = previousState
            } else {
                routeState = .notAvailableOffline
            }
        } catch {
            guard !Task.isCancelled else { return }
            if case .loaded = previousState {
                routeState = previousState
            } else {
                routeState = .failed("The route details could not be loaded.")
            }
        }
    }
}

private struct RouteContentRequestKey: Hashable {
    let routeID: String
    let connectionRevision: Int
}
