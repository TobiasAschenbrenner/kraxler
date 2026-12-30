import CoreLocation
import SwiftUI

enum SearchSelection: Hashable {
    case area(ClimbingArea)
    case route(SearchRoute)

    var location: GeoJSONPoint? {
        switch self {
        case .area(let area): area.location
        case .route(let route): route.mapLocation
        }
    }

    var selectedArea: ClimbingArea? {
        if case .area(let area) = self { return area }
        return nil
    }

    var routeID: String? {
        if case .route(let route) = self { return route.id }
        return nil
    }
}

struct SearchNavigation {
    var path = NavigationPath() {
        didSet {
            if path.count < oldValue.count { selection = nil }
        }
    }
    private(set) var selection: SearchSelection?

    mutating func open(_ result: SearchSelection) {
        guard selection == nil else { return }
        selection = result
        path.append(result)
    }
}

struct MapSearchSheet: View {
    private struct SearchKey: Equatable {
        let query: String
        let scope: ClimbingRepository.SearchScope
    }

    private struct SearchRequest: Equatable {
        let key: SearchKey
        let connectionRevision: Int
        let retry: Int
    }

    private enum SearchState {
        case loading
        case loaded([ClimbingArea], [SearchRoute], ClimbingContentSource)
        case failed(String)

        var hasResults: Bool {
            if case .loaded = self { return true }
            return false
        }
    }

    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let history: SearchHistory
    let preferences: ClimbingPreferences
    let location: CLLocation?
    @Binding var query: String
    @Binding var navigation: SearchNavigation
    let closeCard: () -> Void
    let areaDetail: (ClimbingArea) -> AreaDetailSheet

    @Environment(\.cardSections) private var sections
    @State private var retry = 0
    @State private var searchKey: SearchKey?
    @State private var searchState: SearchState = .loading
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var request: SearchRequest {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = SearchKey(query: text, scope: climbingRepository.searchScope)
        return SearchRequest(key: key, connectionRevision: climbingRepository.connectionRevision, retry: retry)
    }

    var body: some View {
        let current = request
        NavigationStack(path: $navigation.path) {
            ZStack { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .top, spacing: 0) { searchHeader }
                .scrollEdgeEffectHidden(for: .top)
                .cardPageBackground()
                .searchPageControls()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: SearchSelection.self) { result in
                    detail(result)
                        .searchPageControls()
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
        .cardInputFocus($isSearchFocused, inactive: false)
        .task(id: current) { await search(current) }
    }

    @ViewBuilder
    private func detail(_ result: SearchSelection) -> some View {
        switch result {
        case .area(let area):
            areaDetail(area)
        case .route(let route):
            RouteDetailScreen(
                routeID: route.id,
                climbingRepository: climbingRepository,
                initialRoute: route.route,
                area: route.area,
                header: RouteCardHeader(origin: "search", closeCard: closeCard),
                personalRoutesStore: personalRoutesStore
            )
        }
    }

    private func open(_ result: SearchSelection) {
        isSearchFocused = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
            navigation.open(result)
        }
    }

    private var searchHeader: some View {
        CardHeader(close: CardCloseButton(identifier: "map-search-close", label: "Close search") {
            isSearchFocused = false
            closeCard()
        }) {
            searchField
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .accessibilityHidden(true)
            TextField("Area or route name", text: $query)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearchFocused)
                .onSubmit { isSearchFocused = false }
                .accessibilityLabel("Search areas and routes")
                .accessibilityIdentifier("map-search-field")

            if !query.isEmpty {
                Button {
                    query = ""
                    isSearchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search text")
                .accessibilityIdentifier("map-search-clear")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, query.isEmpty ? 16 : 4)
        .frame(minHeight: KraxlerDesign.cardPillHeight)
        .contentShape(Capsule())
        .onTapGesture { isSearchFocused = true }
        .dismissKeyboardOnOutsideTap(when: isSearchFocused)
        .glassEffect(.regular.interactive(), in: .capsule)
        .frame(minHeight: KraxlerDesign.controlSize)
    }

    @ViewBuilder
    private var content: some View {
        if request.key.query.count < 2 {
            SearchLanding(
                repository: climbingRepository,
                history: history,
                preferences: preferences.payload(onboarding: nil),
                ticked: Set((personalRoutesStore?.routes ?? []).filter(\.isTicked).map(\.routeId)),
                location: location,
                path: $navigation.path,
                dismissKeyboard: { isSearchFocused = false },
                open: open,
                closeCard: closeCard
            )
        } else {
            results
        }
    }

    @ViewBuilder
    private var results: some View {
        switch searchKey == request.key ? searchState : .loading {
        case .loading:
            RouteListPlaceholder(label: "Searching…")

        case .loaded(let areas, let routes, .offline) where areas.isEmpty && routes.isEmpty:
            ContentUnavailableView(
                "No Matches in Downloads",
                systemImage: "arrow.down.circle",
                description: Text("Connect to search all climbing areas and routes.")
            )

        case .loaded(let areas, let routes, .remote) where areas.isEmpty && routes.isEmpty:
            ContentUnavailableView.search(text: query)

        case .loaded(let areas, let routes, let source):
            List {
                if source == .offline {
                    Label("Searching downloaded areas", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(sections.tint)
                        .accessibilityIdentifier("offline-search-indicator")
                        .id("offline-search-indicator")
                }

                if !areas.isEmpty {
                    Section("Areas") {
                        ForEach(areas) { area in
                            Button {
                                history.record(area: area, fromMap: false)
                                open(.area(area))
                            } label: {
                                SearchAreaRow(area: area)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets())
                            .accessibilityIdentifier("search-area-\(area.id)")
                        }
                    }
                    .listRowBackground(sections.group)
                    .id("area-results")
                }

                if !routes.isEmpty {
                    Section("Routes") {
                        ForEach(routes) { item in
                            Button {
                                if let route = item.route {
                                    history.record(route: route, parentID: item.area?.id)
                                }
                                open(.route(item))
                            } label: {
                                DiscoveryRow(route: item)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets())
                            .accessibilityIdentifier("search-route-\(item.id)")
                        }
                    }
                    .listRowBackground(sections.group)
                    .id("route-results")
                }
            }
            .cardScrolling(firstRow: source == .offline ? "offline-search-indicator"
                : areas.isEmpty ? "route-results" : "area-results")
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)

        case .failed(let message):
            ContentUnavailableView {
                Label("Search Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") {
                    retry += 1
                }
                .buttonStyle(KraxlerPillButtonStyle())
            }
        }
    }

    private func search(_ current: SearchRequest) async {
        guard !Task.isCancelled else { return }
        let key = current.key
        let edited = searchKey?.query != key.query
        let refreshing = searchKey == key && searchState.hasResults
        searchKey = key
        guard key.query.count >= 2 else {
            searchState = .loading
            return
        }

        if !refreshing { searchState = .loading }
        do {
            if edited { try await Task.sleep(for: .milliseconds(300)) }
            let response = try await climbingRepository.search(key.query)
            guard !Task.isCancelled, current == request else { return }
            let routes = climbingRepository.searchRoutes(in: response)
            searchState = .loaded(response.value.areas, routes, response.source)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, current == request, !refreshing else { return }
            searchState = .failed("Search could not be completed. Please try again.")
        }
    }
}

// Consume these controls on their page so the whole header and its actions
// follow the native slide, including an interactive swipe that gets cancelled.
extension View {
    func searchPageControls() -> some View {
        overlayPreferenceValue(CardNavigationControls.self) { controls in
            CardNavigationOverlay(controls: controls)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .transformPreference(CardNavigationControls.self) { controls in
            controls?.backID = nil
            controls?.close = nil
        }
        .overlayPreferenceValue(CardActionPreference.self) { action in
            if let action { SearchPageAction(action: action) }
        }
        .transformPreference(CardActionPreference.self) { $0 = nil }
    }
}

private struct SearchPageAction: View {
    let action: CardAction
    @Environment(\.cardExpansion) private var expansion

    var body: some View {
        action
            .padding(.trailing, -KraxlerDesign.halfCardInset * (1 - (expansion ?? 1)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }
}

private struct SearchAreaRow: View {
    let area: ClimbingArea

    var body: some View {
        HStack(spacing: 12) {
            CardRowIcon(name: "mappin.and.ellipse")
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(area.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(area.type.searchTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .searchRowLayout()
    }
}

private extension ClimbingArea.AreaType {
    var searchTitle: String {
        switch self {
        case .region:
            "Region"
        case .climbingArea:
            "Climbing Area"
        case .sector:
            "Sector"
        }
    }
}
