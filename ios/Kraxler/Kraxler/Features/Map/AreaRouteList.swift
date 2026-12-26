import SwiftUI

struct AreaRouteList<Destination: View>: View {
    let routes: [ClimbingRoute]
    let personalRoutesStore: PersonalRoutesStore?
    @Binding var filters: RouteFilters
    let summary: AreaSummaryHeader
    @ViewBuilder let destination: (ClimbingRoute) -> Destination

    @Environment(\.cardSections) private var sections

    var body: some View {
        if routes.isEmpty {
            VStack(spacing: 0) {
                summary.padding(.horizontal, KraxlerDesign.pagePadding)
                emptyState.padding(.bottom, AreaActionPill.bottomClearance)
            }
        } else {
            List {
                Section {
                    summary
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(routes) { route in
                        NavigationLink {
                            destination(route)
                        } label: {
                            RouteSummaryRow(route: route, personalState: personalRoutesStore?.cachedState(for: route.id))
                        }
                        .accessibilityIdentifier("route-link-\(route.id)")
                    }
                }
                .listRowBackground(sections.group)
            }
            .cardScrolling()
            .listStyle(.insetGrouped)
            .listSectionSpacing(0)
            .contentMargins(.horizontal, KraxlerDesign.pagePadding, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
            .contentMargins(.bottom, AreaActionPill.bottomClearance, for: .scrollContent)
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
            }
        }
    }
}
