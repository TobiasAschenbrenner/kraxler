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

    @Environment(AuthSession.self) private var authSession
    @State private var selectedSection: LibrarySection = .saved

    var body: some View {
        NavigationStack {
            libraryContent
                .toolbar(.hidden, for: .navigationBar)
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
        VStack(spacing: 0) {
            CardTitleHeader(title: "Library", identifier: "library", closeCard: closeCard)
            sectionPicker

            routeList
        }
        .background(KraxlerScreenBackground())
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

        case .loaded where displayedRoutes.isEmpty:
            ContentUnavailableView(
                selectedSection == .saved ? "No saved routes" : "No ticked routes",
                systemImage: selectedSection == .saved ? "bookmark" : "checkmark.circle",
                description: nil
            )

        case .loaded:
            List {
                ForEach(groupedRoutes) { group in
                    Section(group.areaName) {
                        ForEach(group.routes) { personalRoute in
                            NavigationLink {
                                RouteDetailScreen(
                                    routeID: personalRoute.routeId,
                                    climbingRepository: climbingRepository,
                                    initialRoute: personalRoute.route,
                                    areaName: personalRoute.areaName,
                                    climbingAreaID: personalRoute.climbingAreaId,
                                    isInCard: true,
                                    personalRoutesStore: personalRoutesStore
                                )
                                .toolbar(.hidden, for: .navigationBar)
                                .overlay(alignment: .top) {
                                    RouteCardHeader(origin: "library", closeCard: closeCard)
                                }
                            } label: {
                                RouteSummaryRow(
                                    route: personalRoute.route,
                                    statusSymbol: selectedSection == .saved
                                        ? "bookmark.fill"
                                        : "checkmark.circle.fill"
                                )
                            }
                            .accessibilityIdentifier(
                                "library-route-\(personalRoute.routeId)"
                            )
                        }
                    }
                    .listRowBackground(KraxlerDesign.sectionBackground)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .refreshable {
                await personalRoutesStore.load(force: true)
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

    private var displayedRoutes: [PersonalRoute] {
        personalRoutesStore.routes.filter { personalRoute in
            switch selectedSection {
            case .saved:
                personalRoute.isSaved
            case .ticked:
                personalRoute.isTicked
            }
        }
    }

    private var groupedRoutes: [LibraryRouteGroup] {
        LibraryRouteGroup.grouping(displayedRoutes)
    }
}
