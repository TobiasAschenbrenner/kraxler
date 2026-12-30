import SwiftUI

struct AreaRouteList<Destination: View>: View {
    let summary: AreaSummaryHeader
    let routes: [ClimbingRoute]
    let personalRoutesStore: PersonalRoutesStore?
    @ViewBuilder let destination: (ClimbingRoute) -> Destination
    @Environment(\.cardSections) private var sections

    private let overviewID = "area-overview"

    var body: some View {
        // A blank overview would still reserve a full list row below the pinned title.
        let hasOverview = summary.origin != .downloads || !summary.filters.isEmpty
        List {
            if hasOverview {
                Section {
                    summary
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .id(overviewID)
                }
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
                .listRowBackground(sections.group)
            }
        }
        .climbingRouteListStyle(
            firstRow: hasOverview ? overviewID : routes.first?.id,
            hasOverview: hasOverview,
            bottomClearance: AreaActionPill.bottomClearance
        )
    }
}

extension View {
    func climbingRouteListStyle(
        firstRow: String?, hasOverview: Bool = false, bottomClearance: CGFloat = 0
    ) -> some View {
        cardScrolling(firstRow: firstRow)
            .listStyle(.insetGrouped)
            .listSectionSpacing(hasOverview ? 0 : KraxlerDesign.controlSpacing)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, hasOverview ? 0 : KraxlerDesign.controlSpacing, for: .scrollContent)
            .cardListBottomEdge(clearance: bottomClearance)
    }
}
