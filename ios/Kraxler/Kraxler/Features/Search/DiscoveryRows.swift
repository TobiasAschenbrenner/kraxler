import SwiftUI

struct SearchAreaStrip: View {
    let areas: [SearchArea]
    let select: (ClimbingArea) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var minimumWidth: CGFloat = 100

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(areas) { item in
                    Button { select(item.area) } label: {
                        VStack(spacing: 4) {
                            Image(item.rock)
                                .resizable().scaledToFit()
                                .frame(height: 74)
                                .accessibilityHidden(true)
                            Text(item.area.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if let distance = item.distance {
                                Text(distance).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in max(minimumWidth, (width - 30) / 3.25) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("discovery-area-\(item.id)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, KraxlerDesign.pagePadding, for: .scrollContent)
        .padding(.horizontal, -KraxlerDesign.pagePadding)
        // The parent card locks vertical scrolling until fully expanded.
        .environment(\.isScrollEnabled, true)
    }
}

struct SearchRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                row(item)
                if item.id != items.last?.id { Divider().padding(.leading, 60) }
            }
        }
        .background {
            CardSectionFill(\.group)
                .clipShape(.rect(cornerRadius: KraxlerDesign.cardRadius))
        }
    }
}

extension SearchDiscovery.Recent {
    var identifier: String {
        switch id {
        case .area(let id): "area-\(id)"
        case .route(let id): "route-\(id)"
        }
    }

    var name: String {
        switch destination {
        case .area(let area): area.area.name
        case .route(let route): route.name
        }
    }
}

struct DiscoveryRow: View {
    private let area: SearchArea?
    private let route: SearchRoute?
    private let recent: SearchHistory.Visit?

    init(area: SearchArea) {
        self.area = area
        self.route = nil
        self.recent = nil
    }

    init(route: SearchRoute) {
        self.area = nil
        self.route = route
        self.recent = nil
    }

    init(recent item: SearchDiscovery.Recent) {
        self.recent = item.visit
        switch item.destination {
        case .area(let area):
            self.area = area
            self.route = nil
        case .route(let route):
            self.area = nil
            self.route = route
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            icon.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(area?.area.name ?? route?.name ?? "")
                        .font(.headline)
                        .lineLimit(1)
                    if let route {
                        Text(route.grade)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(KraxlerDesign.accent)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Group {
                    if let parent = route?.area {
                        Text(parent.name)
                    } else if let discipline = route?.route?.discipline {
                        Text(discipline.displayName)
                    } else if let count = area?.routeCount {
                        Text(count == 1 ? "1 route" : "\(count) routes")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let distance = area?.distance, recent == nil {
                Text(distance).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .searchRowLayout(hasTrailingAction: recent != nil)
        .accessibilityElement(children: .combine)
        .accessibilityValue(recent?.fromMap == true ? "Opened on map" : route?.route?.discipline.displayName ?? "")
    }

    @ViewBuilder
    private var icon: some View {
        if let recent {
            if recent.fromMap {
                AreaPin(count: 1, isSelected: false)
                    .frame(width: 32, height: 32)
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(.secondary.opacity(0.12), in: .circle)
            }
        } else if let area {
            Image(area.rock).resizable().scaledToFit().frame(width: 52)
        } else if let discipline = route?.route?.discipline {
            Image(discipline.icon)
                .renderingMode(.template).resizable().scaledToFit()
                .frame(width: 22, height: 22)
                .foregroundStyle(KraxlerDesign.accent)
                .frame(width: 32, height: 32)
                .background(KraxlerDesign.accent.opacity(0.13), in: .circle)
        }
    }
}

extension View {
    func searchRowLayout(hasTrailingAction: Bool = false) -> some View {
        padding(.leading, 16)
            .padding(.trailing, hasTrailingAction ? 0 : 16)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
    }
}
