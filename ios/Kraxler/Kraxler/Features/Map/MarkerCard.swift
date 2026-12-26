import SwiftUI

struct MarkerCard: View {
    let marker: ClimbingMarker
    let areas: [ClimbingArea]
    let climbingRepository: ClimbingRepository
    let personalRoutesStore: PersonalRoutesStore
    let openArea: (ClimbingArea) -> Void
    let closeCard: () -> Void

    @Environment(\.cardSections) private var sections

    var body: some View {
        NavigationStack {
            switch marker {
            case .routes(let routes) where routes.count == 1:
                detail(routes[0], showsBack: false)
            case .routes(let routes):
                selection(areas: [], routes: routes)
            case .areas(let group, let nearby):
                selection(areas: group, routes: nearby)
            }
        }
        .containerBackground(.clear, for: .navigation)
    }

    private func selection(areas: [ClimbingArea], routes: [MapRoute]) -> some View {
        let sortedAreas = areas.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let sortedRoutes = routes.sorted { $0.route.name.localizedStandardCompare($1.route.name) == .orderedAscending }
        return List {
            ForEach(sortedAreas) { area in
                Button { openArea(area) } label: {
                    Label(area.name, systemImage: "mountain.2.fill")
                        .font(.headline)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("open-area-\(area.id)")
            }
            .listRowBackground(sections.tint)
            ForEach(sortedRoutes) { entry in
                NavigationLink(value: entry) {
                    RouteSummaryRow(
                        route: entry.route, personalState: personalRoutesStore.cachedState(for: entry.id)
                    )
                }
                .accessibilityIdentifier("open-route-\(entry.id)")
            }
            .listRowBackground(sections.tint)
        }
        .cardScrolling(firstRow: sortedAreas.first?.id ?? sortedRoutes.first?.id)
        .listStyle(.plain)
        .scrollContentBackground(sections.tint == nil ? .automatic : .hidden)
        .task(id: climbingRepository.connectionRevision) {
            if !routes.isEmpty && !climbingRepository.isOffline { await personalRoutesStore.load() }
        }
        .scrollingCardHeader {
            CardTitleHeader(
                title: areas.isEmpty ? "Routes" : (routes.isEmpty ? "Climbing areas" : "Nearby climbs"),
                identifier: areas.isEmpty ? "route-group" : "area-group", closeCard: closeCard
            )
        }
        .containerBackground(sections.tint == nil ? Color(.systemBackground) : .clear, for: .navigation)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: MapRoute.self) { detail($0, showsBack: true) }
    }

    private func detail(_ entry: MapRoute, showsBack: Bool) -> some View {
        RouteDetailScreen(
            routeID: entry.id,
            climbingRepository: climbingRepository,
            initialRoute: entry.route,
            areaName: areas.first { $0.id == entry.climbingAreaId }?.name,
            climbingAreaID: entry.climbingAreaId,
            area: areas.first { $0.id == entry.climbingAreaId },
            header: RouteCardHeader(origin: "map", closeCard: closeCard, showsBack: showsBack),
            personalRoutesStore: personalRoutesStore
        )
        .toolbar(.hidden, for: .navigationBar)
    }
}
