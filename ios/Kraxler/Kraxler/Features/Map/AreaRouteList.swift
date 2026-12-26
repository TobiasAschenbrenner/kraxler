import SwiftUI

struct AreaRouteList<Destination: View>: View {
    let routes: [ClimbingRoute]
    let personalRoutesStore: PersonalRoutesStore?
    @Binding var filters: RouteFilters
    let headerScroll: AreaHeaderScroll
    @Environment(\.isMapCardExpanded) private var expanded
    @ViewBuilder let destination: (ClimbingRoute) -> Destination

    @Environment(\.cardSections) private var sections
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if routes.isEmpty {
            emptyState.padding(.bottom, AreaActionPill.bottomClearance)
        } else {
            List {
                ForEach(routes) { route in
                    NavigationLink {
                        destination(route)
                    } label: {
                        RouteSummaryRow(route: route, personalState: personalRoutesStore?.cachedState(for: route.id))
                    }
                    .accessibilityIdentifier("route-link-\(route.id)")
                }
                .listRowBackground(sections.group)
            }
            .cardScrolling(firstRow: routes.first?.id)
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
            .contentMargins(.bottom, AreaActionPill.bottomClearance, for: .scrollContent)
            .onScrollGeometryChange(for: AreaHeaderScroll.Position.self) { geometry in
                AreaHeaderScroll.Position(geometry)
            } action: { _, position in
                if expanded { headerScroll.update(position, reduceMotion: reduceMotion) }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if filters.isEmpty {
            ContentUnavailableView("No routes yet", systemImage: "figure.climbing")
        } else {
            ContentUnavailableView {
                Label("No matching routes", systemImage: "line.3.horizontal.decrease.circle")
            } actions: {
                Button("Clear filters") { filters = RouteFilters() }
                    .buttonStyle(KraxlerPillButtonStyle())
            }
        }
    }
}
