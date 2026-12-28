import SwiftUI

struct RouteDetailContent<Actions: View>: View {
    let route: ClimbingRoute
    let localTopoURLs: [String: URL]
    let isInCard: Bool
    let missingDownload: Bool
    let actions: Actions
    @Binding var titleUnderHeader: Bool
    @State private var titleHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .largeTitle) private var halfTitleLine: CGFloat = 20

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cardSections) private var sections
    @Environment(\.isMapCardExpanded) private var expanded
    private var compact: Bool { isInCard && !expanded }

    init(
        route: ClimbingRoute,
        localTopoURLs: [String: URL] = [:],
        isInCard: Bool,
        missingDownload: Bool,
        titleUnderHeader: Binding<Bool>,
        @ViewBuilder actions: () -> Actions
    ) {
        self.route = route
        self.localTopoURLs = localTopoURLs
        self.isInCard = isInCard
        self.missingDownload = missingDownload
        _titleUnderHeader = titleUnderHeader
        self.actions = actions()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 18 : KraxlerDesign.sectionGroupSpacing) {
                VStack(alignment: .leading, spacing: KraxlerDesign.controlSpacing) {
                    routeHeader
                    if missingDownload {
                        Label("Download this area when online to see the map and topo.", systemImage: "icloud.slash")
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                            .accessibilityIdentifier("route-download-required")
                    }
                    facts
                }

                if !missingDownload, let topos = route.topos, !topos.isEmpty {
                    RouteTopoSection(topos: topos, localImageURLs: localTopoURLs)
                }

                if !route.styles.isEmpty {
                    styles
                }

                if let description = route.description, !description.isEmpty {
                    CardSection(title: "Description") {
                        Text(description)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("route-detail-description")
                    }
                }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.top, isInCard ? KraxlerDesign.cardContentGap : 0)
            .padding(.bottom, isInCard ? AreaActionPill.bottomClearance : 32)
        }
        .cardScrolling()
        // Start the handoff while the last line is leaving the viewport.
        // Leave the title in layout so the grade and actions never jump.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            guard isInCard, titleHeight > 0 else { return false }
            let covered = geometry.contentOffset.y + geometry.contentInsets.top - KraxlerDesign.cardContentGap
            return covered >= max(titleHeight / 2, titleHeight - halfTitleLine)
        } action: { _, hidden in
            titleUnderHeader = hidden
        }
        .accessibilityIdentifier("route-detail-screen")
    }

    private var routeHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if compact {
                    CardName(name: route.name)
                } else {
                    Text(route.name)
                }
            }
            .font(KraxlerDesign.cardTitle)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            .accessibilityIdentifier("route-detail-name")
            .opacity(expanded && titleUnderHeader ? 0 : 1)
            .accessibilityHidden(expanded && titleUnderHeader)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: titleUnderHeader)

            HStack(spacing: 8) {
                Text(route.grade.value)
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(KraxlerDesign.accent)
                    .accessibilityIdentifier("route-detail-grade")

                Text(route.discipline.displayName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("route-detail-discipline")

                Spacer(minLength: 12)
                actions
            }
        }
    }

    private var facts: some View {
        HStack(spacing: 0) {
            fact(
                title: "Grade system",
                value: route.grade.system.displayName,
                systemImage: "chart.bar"
            )

            if let lengthMeters = route.lengthMeters {
                Divider().frame(height: 38)
                fact(
                    title: "Length",
                    value: "\(lengthMeters.formatted()) m",
                    systemImage: "ruler"
                )
            }

            if let pitches = route.pitches {
                Divider().frame(height: 38)
                fact(
                    title: "Pitches",
                    value: pitches.formatted(),
                    systemImage: "arrow.up.right"
                )
            }
        }
        .padding(.vertical, 14)
        .background(
            sections.group,
            in: RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
        )
    }

    private var styles: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(route.styles, id: \.self) { style in
                    Text(style.displayName)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            sections.group,
                            in: Capsule()
                        )
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("route-detail-styles")
    }

    private func fact(
        title: String,
        value: String,
        systemImage: String
    ) -> some View {
        VStack(spacing: 5) {
            Label(value, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KraxlerDesign.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }
}
