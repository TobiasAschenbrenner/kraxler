import SwiftUI

struct LibraryScreen: View {
    private enum LibrarySection: String, CaseIterable, Identifiable {
        case saved = "Saved"
        case ticked = "Ticked"

        var id: String { rawValue }
    }

    private struct LibraryRequest: Equatable {
        let accountID: String?
        let connectionRevision: Int
    }

    let personalRoutesStore: PersonalRoutesStore
    let climbingRepository: ClimbingRepository
    let closeCard: () -> Void

    @Environment(\.cardSections) private var sections
    @Environment(AuthSession.self) private var authSession
    @State private var selectedSection: LibrarySection = .saved

    var body: some View {
        NavigationStack {
            libraryContent
                .toolbar(.hidden, for: .navigationBar)
                // Keep the detail open even when a change removes its row from this section.
                .navigationDestination(for: PersonalRoute.self, destination: routeDetail)
        }
        .task(id: LibraryRequest(
            accountID: authSession.account?.id,
            connectionRevision: climbingRepository.connectionRevision
        )) {
            personalRoutesStore.selectAccount(authSession.account?.id)
            guard authSession.isAuthenticated else {
                personalRoutesStore.reset()
                return
            }

            await personalRoutesStore.load(force: true)
        }
    }

    private var libraryContent: some View {
        routeList
            .scrollingCardHeader { inline in
                CardTitleHeader(title: "Library", identifier: "library", closeCard: closeCard, inline: inline)
                sectionPicker
                if case .loaded = personalRoutesStore.loadState {
                    LibrarySyncStatus(store: personalRoutesStore)
                }
            }
            .id(selectedSection)
            .containerBackground(.clear, for: .navigation)
    }

    private var sectionPicker: some View {
        Picker("Library section", selection: $selectedSection) {
            ForEach(LibrarySection.allCases) { section in
                Text(section.rawValue)
                    .tag(section)
                    .accessibilityIdentifier(
                        "library-\(section.rawValue.lowercased())-section"
                    )
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
        .tint(.primary.opacity(0.78))
        .accessibilityIdentifier("library-section-picker")
    }

    @ViewBuilder
    private var routeList: some View {
        switch personalRoutesStore.loadState {
        case .idle, .loading:
            RouteListPlaceholder(label: "Loading your routes…")

        case .loaded:
            let groups = groupedRoutes
            if groups.isEmpty {
                ContentUnavailableView(
                    selectedSection == .saved ? "No saved routes" : "No ticked routes",
                    systemImage: selectedSection == .saved ? "bookmark" : "checkmark.circle"
                )
            } else {
                groupedList(groups)
            }

        case .failed(let message):
            ContentUnavailableView {
                Label("Library unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") {
                    Task {
                        await personalRoutesStore.load(force: true)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func groupedList(_ groups: [LibraryRouteGroup]) -> some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.routes) { entry in
                        NavigationLink(value: entry) {
                            RouteSummaryRow(
                                route: entry.route,
                                missingDownload: climbingRepository.isOffline
                                    && climbingRepository.downloadedArea(for: entry.id) == nil
                            )
                        }
                        .accessibilityIdentifier("library-route-\(entry.routeId)")
                    }
                } header: {
                    Text(group.areaName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
                .listRowBackground(sections.group)
            }
        }
        .cardScrolling()
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
    }

    private func routeDetail(_ entry: PersonalRoute) -> some View {
        RouteDetailScreen(
            routeID: entry.routeId,
            climbingRepository: climbingRepository,
            initialRoute: entry.route,
            areaName: entry.areaName,
            climbingAreaID: entry.climbingAreaId,
            header: RouteCardHeader(origin: "library", closeCard: closeCard),
            personalRoutesStore: personalRoutesStore
        )
        .toolbar(.hidden, for: .navigationBar)
    }

    private var groupedRoutes: [LibraryRouteGroup] {
        let routes = personalRoutesStore.routes.filter { entry in
            switch selectedSection {
            case .saved: entry.isSaved
            case .ticked: entry.isTicked
            }
        }
        return LibraryRouteGroup.grouping(routes)
    }
}
