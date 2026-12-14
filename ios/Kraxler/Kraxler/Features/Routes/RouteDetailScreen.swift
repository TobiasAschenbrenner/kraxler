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
    private let isInCard: Bool

    @State private var routeState: RouteState

    init(
        routeID: String,
        apiClient: APIClient = APIClient(),
        climbingRepository: ClimbingRepository? = nil,
        initialRoute: ClimbingRoute? = nil,
        areaName: String? = nil,
        climbingAreaID: String? = nil,
        isInCard: Bool = false,
        loadsRemoteRoute: Bool = true,
        personalRoutesStore: PersonalRoutesStore? = nil
    ) {
        self.routeID = routeID
        self.climbingRepository = climbingRepository ?? ClimbingRepository(apiClient: apiClient)
        self.loadsRemoteRoute = loadsRemoteRoute
        self.personalRoutesStore = personalRoutesStore
        self.areaName = areaName
        self.climbingAreaID = climbingAreaID
        self.isInCard = isInCard
        _routeState = State(
            initialValue: initialRoute.map { RouteState.loaded($0, .remote) } ?? .loading
        )
    }

    var body: some View {
        content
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

    @ViewBuilder
    private var content: some View {
        switch routeState {
        case .loading:
            RouteDetailPlaceholder()

        case .loaded(let route, let source):
            let images = climbingRepository.localTopoURLs(for: route)
            RouteDetailContent(
                route: route, source: source, localTopoURLs: images, isInCard: isInCard
            ) {
                if let personalRoutesStore {
                    RouteLogControls(
                        route: route, store: personalRoutesStore, areaName: areaName,
                        climbingAreaID: climbingAreaID, localTopo: route.topos?.first.flatMap { images[$0.id] }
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
                .buttonStyle(.borderedProminent)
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
