import SwiftUI

struct AreaRouteList<Destination: View>: View {
    let routes: [ClimbingRoute]
    let personalRoutesStore: PersonalRoutesStore?
    @Binding var filters: RouteFilters
    let expandedHeaderHeight: CGFloat
    @Binding var compactHeader: Bool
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
            .cardScrolling()
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
            .contentMargins(.bottom, AreaActionPill.bottomClearance, for: .scrollContent)
            .onScrollGeometryChange(for: HeaderPosition.self) { geometry in
                HeaderPosition(geometry, headerHeight: expandedHeaderHeight)
            } action: { _, position in
                guard position != .between else { return }
                let compact = position == .scrolled
                guard compact != compactHeader else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    compactHeader = compact
                }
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
            }
        }
    }

    // Let the first route reach the compact bar before hiding the summary.
    // The small gap between thresholds prevents flicker on direction changes.
    private enum HeaderPosition: Equatable {
        case top, between, scrolled

        init(_ geometry: ScrollGeometry, headerHeight: CGFloat) {
            let distance = geometry.contentOffset.y + geometry.contentInsets.top
            let travel = geometry.contentSize.height + geometry.contentInsets.top
                + geometry.contentInsets.bottom - geometry.containerSize.height
            let summaryHeight = headerHeight - AreaSummaryHeader.compactBarHeight
            let threshold = max(54, min(summaryHeight - KraxlerDesign.controlSpacing, travel - 8))
            if distance <= threshold - 8 {
                self = .top
            } else if distance >= threshold && travel > 76 {
                self = .scrolled
            } else {
                self = .between
            }
        }
    }
}
