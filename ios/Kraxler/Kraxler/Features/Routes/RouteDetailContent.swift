import SwiftUI

struct RouteTitleTransition {
    let firstLine: CGFloat
    let lowerLines: CGFloat
    let scrollingLine: CGFloat
    let extraHeightFraction: CGFloat
    let alignment: CGFloat

    init(expansion: CGFloat) {
        // Bring the start of a scrolling name into place before blending the
        // first line. The same positions apply if the drag reverses.
        alignment = Self.fraction(expansion, in: 0...0.3)
        let phase = Self.fraction(expansion, in: 0.15...0.8)
        lowerLines = Self.fraction(phase, in: 0.5...1)
        firstLine = Self.fraction(phase, in: 0.25...0.5)
        extraHeightFraction = Self.fraction(phase, in: 0...0.5)
        scrollingLine = 1 - firstLine
    }

    private static func fraction(_ value: CGFloat, in range: ClosedRange<CGFloat>) -> CGFloat {
        min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
    }
}

private struct OverflowingRouteTitle: View {
    let name: String
    let compact: Bool
    @Environment(\.cardExpansion) private var expansion

    var body: some View {
        let state = RouteTitleTransition(expansion: expansion ?? (compact ? 0 : 1))
        TitleLayout(growth: state.extraHeightFraction) {
            Text(name)
                .fixedSize(horizontal: false, vertical: true)
                .textRenderer(TitleLines(first: state.firstLine, rest: state.lowerLines))
            if state.scrollingLine > 0 {
                CardName(name: name, alignmentProgress: state.alignment)
                    .opacity(state.scrollingLine)
                    .blendMode(.plusLighter)
                    .transition(.identity)
            }
        }
        .compositingGroup()
    }

    private struct TitleLines: TextRenderer {
        let first: CGFloat
        let rest: CGFloat

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            for (index, line) in layout.enumerated() {
                var layer = context
                layer.opacity *= index == 0 ? first : rest
                layer.draw(line)
            }
        }
    }

    private struct TitleLayout: Layout {
        let growth: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let wrapped = subviews[0].sizeThatFits(proposal)
            guard subviews.count > 1 else { return wrapped }
            let single = subviews[1].sizeThatFits(proposal)
            return CGSize(width: max(single.width, wrapped.width),
                          height: single.height + (wrapped.height - single.height) * growth)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for view in subviews {
                view.place(at: bounds.origin, proposal: proposal)
            }
        }
    }
}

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
                    let photos = topos.map { TopoPhoto(topo: $0, localURL: localTopoURLs[$0.id]) }
                    RouteTopoSection(photos: photos).id(photos)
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
            routeTitle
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

    private var routeTitle: some View {
        ViewThatFits(in: .horizontal) {
            Text(route.name).fixedSize(horizontal: true, vertical: false)
            OverflowingRouteTitle(name: route.name, compact: compact)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(route.name))
        .accessibilityAddTraits(.isStaticText)
    }

    private var facts: some View {
        HStack(spacing: 0) {
            fact(
                title: "Grade System",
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
        ChipLayout {
            ForEach(route.styles, id: \.self) { style in
                Text(style.displayName)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(sections.group, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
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
