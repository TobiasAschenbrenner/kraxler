import CoreLocation
import SwiftUI

struct MapSearchSheet: View {
    private struct SearchRequest: Equatable {
        let query: String
        let connectionRevision: Int
        let retry: Int
    }

    private enum SearchState {
        case idle
        case loading
        case loaded(SearchResults, ClimbingContentSource)
        case failed(String)
    }

    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore?
    let history: SearchHistory
    let preferences: ClimbingPreferences
    let location: CLLocation?
    @Binding var query: String
    @Binding var selectedRoute: SearchRoute?
    let listExpanded: Bool
    let closeCard: () -> Void
    let onSelectArea: (ClimbingArea) -> Void

    @Environment(\.cardSections) private var sections
    @State private var retry = 0
    @State private var path = NavigationPath()
    @State private var searchState: SearchState = .idle
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        navigationContent
            // Start fading as soon as the path changes. During a paused
            // swipe the root is visible too, but the field stays hidden until
            // the pop commits. The capsule never slides with either page.
            .overlayPreferenceValue(CardNavigationControls.self) { controls in
                // The root Close button is present before the stack publishes
                // its first header. Show the field on that same layout pass.
                let visible = path.isEmpty && selectedRoute == nil
                    && (controls?.backPhase ?? .idle) == .idle && controls?.backID == nil
                ZStack {
                    if visible {
                        searchField
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: visible ? 0.18 : 0.13), value: visible)
                .padding(.trailing, KraxlerDesign.controlSize + KraxlerDesign.controlSpacing)
                .padding(.horizontal, KraxlerDesign.pagePadding)
                .padding(.top, KraxlerDesign.grabberHeight)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .cardInputFocus($isSearchFocused, inactive: false)
            .task(id: SearchRequest(
                query: query, connectionRevision: climbingRepository.connectionRevision, retry: retry
            )) {
                await search()
            }
    }

    // Putting lists and routes on the same clear stack keeps the query and
    // scroll position alive beneath an interactive Back gesture.
    private var navigationContent: some View {
        NavigationStack(path: $path) {
            ZStack { content }
                .environment(\.isMapCardExpanded, listExpanded)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .top, spacing: 0) { searchHeader }
                .scrollEdgeEffectHidden(for: .top)
                .cardPageBackground()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: SearchRoute.self) { route in
                    RouteDetailScreen(
                        routeID: route.id,
                        climbingRepository: climbingRepository,
                        initialRoute: route.route,
                        area: route.area,
                        header: RouteCardHeader(origin: "search", closeCard: closeCard),
                        personalRoutesStore: personalRoutesStore
                    )
                    .toolbar(.hidden, for: .navigationBar)
                }
        }
        .onChange(of: path.count) { previous, current in
            if current < previous { selectedRoute = nil }
        }
    }

    private func openRoute(_ route: SearchRoute) {
        // Append to the current path so Back from a recent route returns
        // to the full Recents list, including its original scroll position.
        path.append(route)
        selectedRoute = route
    }

    private var searchHeader: some View {
        CardHeader(close: CardCloseButton(identifier: "map-search-close", label: "Close search") {
            isSearchFocused = false
            closeCard()
        }) {
            Color.clear.frame(height: KraxlerDesign.controlSize)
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
        switch searchState {
        case .idle:
            SearchLanding(
                repository: climbingRepository,
                history: history,
                preferences: preferences.payload(onboarding: nil),
                ticked: Set((personalRoutesStore?.routes ?? []).filter(\.isTicked).map(\.routeId)),
                location: location,
                path: $path,
                dismissKeyboard: { isSearchFocused = false },
                openArea: onSelectArea,
                openRoute: openRoute,
                closeCard: closeCard
            )

        case .loading:
            RouteListPlaceholder(label: "Searching…")

        case .loaded(let results, .offline) where results.isEmpty:
            ContentUnavailableView(
                "No matches in downloads",
                systemImage: "arrow.down.circle",
                description: Text("Connect to search all climbing areas and routes.")
            )

        case .loaded(let results, .remote) where results.isEmpty:
            ContentUnavailableView.search(text: query)

        case .loaded(let results, let source):
            List {
                if source == .offline {
                    Label("Searching downloaded areas", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(sections.tint)
                        .accessibilityIdentifier("offline-search-indicator")
                        .id("offline-search-indicator")
                }

                if !results.areas.isEmpty {
                    Section("Areas") {
                        ForEach(results.areas) { area in
                            Button {
                                isSearchFocused = false
                                history.record(area: area, fromMap: false)
                                onSelectArea(area)
                            } label: {
                                SearchAreaRow(area: area)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("search-area-\(area.id)")
                        }
                    }
                    .listRowBackground(sections.group)
                    .id("area-results")
                }

                if !results.routes.isEmpty {
                    Section("Routes") {
                        ForEach(results.routes) { route in
                            Button {
                                isSearchFocused = false
                                history.record(route: route, parentID: nil)
                                openRoute(SearchRoute(route: route, area: nil))
                            } label: {
                                SearchRouteRow(route: route)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("search-route-\(route.id)")
                        }
                    }
                    .listRowBackground(sections.group)
                    .id("route-results")
                }
            }
            .cardScrolling(firstRow: source == .offline ? "offline-search-indicator"
                : results.areas.isEmpty ? "route-results" : "area-results")
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)

        case .failed(let message):
            ContentUnavailableView {
                Label("Search unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") {
                    retry += 1
                }
                .buttonStyle(KraxlerPillButtonStyle())
            }
        }
    }

    private func search() async {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmedQuery.count >= 2 else {
            searchState = .idle
            return
        }

        do {
            searchState = .loading
            try await Task.sleep(for: .milliseconds(300))
            let response = try await climbingRepository.search(trimmedQuery)
            try Task.checkCancellation()
            searchState = .loaded(response.value, response.source)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            searchState = .failed("Search could not be completed. Please try again.")
        }
    }
}

private struct SearchAreaRow: View {
    let area: ClimbingArea

    var body: some View {
        Label {
            Text(area.name)
                .font(.headline)
        } icon: {
            Image(systemName: area.type.searchSymbolName)
                .foregroundStyle(KraxlerDesign.accent)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct SearchRouteRow: View {
    let route: ClimbingRoute

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(route.name)
                        .font(.headline)
                    Text(route.grade.value)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(KraxlerDesign.accent)
                }
                Text(route.discipline.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private extension ClimbingArea.AreaType {
    var searchSymbolName: String {
        switch self {
        case .region:
            "mountain.2.fill"
        case .climbingArea:
            "mappin.circle.fill"
        case .sector:
            "figure.climbing"
        }
    }
}
