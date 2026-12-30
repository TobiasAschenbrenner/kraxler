import SwiftUI

struct AreaTitleHeight: PreferenceKey {
    static var defaultValue: CGFloat? { nil }
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

struct AreaSummaryHeader: View {
    let area: ClimbingArea
    let routes: [ClimbingRoute]?
    let origin: AreaOrigin

    @State private var summaryHeight: CGFloat?
    @Environment(\.mapCardWidth) private var cardWidth
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.areaHeaderMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var filters: RouteFilters
    let issue: DownloadIssue?
    @ScaledMetric(relativeTo: .subheadline) private var disciplineIconSize: CGFloat = 18

    private var compact: Bool { mode == .compact }

    var body: some View {
        if compact {
            compactTitle
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if origin != .downloads { scrollingTitle }
                if !filters.isEmpty {
                    AppliedRouteFilters(filters: $filters)
                        .padding(.bottom, KraxlerDesign.sectionSpacing)
                }
            }
        }
    }

    private var scrollingTitle: some View {
        // List can keep faded cell labels in the accessibility tree.
        // Replace them with their measured space until the title returns.
        ZStack(alignment: .topLeading) {
            if mode == .concealed, let summaryHeight {
                Color.clear.frame(height: summaryHeight)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    largeTitle
                    summary
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { summaryHeight = $0 }
                .transition(.opacity)
            }
        }
        .animation(expanded ? KraxlerDesign.headerAnimation(compacting: mode == .concealed, reduceMotion: reduceMotion) : nil,
                   value: mode)
    }

    // Keep the title's text and wrapping width stable for the whole drag.
    // Switching from a moving marquee to a wrapped title crossfades both
    // names and changes the list inset as the sheet springs into place.
    private var restingWidth: CGFloat? {
        let reserved = 2 * (KraxlerDesign.pagePadding + KraxlerDesign.halfCardInset)
            + (origin == .search ? 2 : 1) * (KraxlerDesign.controlSize + KraxlerDesign.controlSpacing)
        return cardWidth.map { max(1, $0 - reserved) }
    }

    private var largeTitle: some View {
        Text(area.name)
            .lineLimit(2)
            .minimumScaleFactor(0.82)
            .cardHeadingFont(.expanded)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("area-detail-name")
            .multilineTextAlignment(origin == .search ? .center : .leading)
            .frame(maxWidth: restingWidth, alignment: origin == .search ? .center : .leading)
            .frame(maxWidth: .infinity, minHeight: KraxlerDesign.controlSize,
                   alignment: origin == .search ? .center : .leading)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: AreaTitleHeight.self, value: proxy.size.height)
                }
            }
            .padding(.top, KraxlerDesign.grabberHeight)
            .padding(.bottom, KraxlerDesign.controlSpacing)
    }

    private var compactTitle: some View {
        VStack(spacing: 1) {
            CardName(name: area.name)
                .cardHeadingFont(.compact)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-detail-name")
            if let issue {
                warning(issue).lineLimit(1).minimumScaleFactor(0.82)
            } else {
                metadata
            }
        }
    }

    private var summary: some View {
        ZStack(alignment: .leading) {
            metadata
                .opacity(issue == nil ? 1 : 0)
                .accessibilityHidden(issue != nil)
            // Reserve room at larger text sizes even before an error occurs.
            Text(DownloadIssue.mobileDisabled.rawValue)
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .hidden()
            if let issue { warning(issue) }
        }
        .frame(maxWidth: .infinity, alignment: origin == .search ? .center : .leading)
        .padding(.bottom, filters.isEmpty ? KraxlerDesign.sectionGroupSpacing : KraxlerDesign.cardContentGap)
    }

    private func warning(_ issue: DownloadIssue) -> some View {
        Text(issue.rawValue)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(KraxlerDesign.warning)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("offline-download-error")
    }

    private var metadata: some View {
        let grades = routes.flatMap(gradeRange)
        let style = routes.flatMap { ClimbingRoute.Discipline.dominant(in: $0.lazy.map(\.discipline)) }
        return ViewThatFits(in: .horizontal) {
            metadataLine(grades, style: style, showsSymbols: true)
            if compact {
                // In the narrower centered title, drop the decorative symbols
                // before truncating a grade or the dominant discipline.
                metadataLine(grades, style: style, showsSymbols: false)
                    .font(.caption)
                    .allowsTightening(true)
            }
        }
        .font(compact ? KraxlerDesign.cardSubtitle : .subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
    }

    private func metadataLine(_ grades: String?, style: ClimbingRoute.Discipline?, showsSymbols: Bool) -> some View {
        HStack(spacing: compact ? 4 : 13) {
            if let routes {
                if showsSymbols {
                    metadataItem(countLabel(routes.count), icon: Image(systemName: "square.stack.3d.up"))
                        .layoutPriority(1)
                    if let grades { metadataItem(grades, icon: Image(systemName: "chart.bar")) }
                } else {
                    Text(countLabel(routes.count))
                    if let grades {
                        Text("·").accessibilityHidden(true)
                        Text(grades)
                    }
                }
                if let discipline = style {
                    let size = compact ? disciplineIconSize * 0.88 : disciplineIconSize
                    metadataItem(
                        "Mostly \(discipline.shortName.lowercased())",
                        icon: Image(discipline.icon).resizable().scaledToFit().frame(width: size, height: size)
                    )
                }
            } else {
                // Reserve the same Dynamic Type line while the count loads.
                metadataItem(countLabel(0), icon: Image(systemName: "square.stack.3d.up")).hidden()
            }
        }
    }

    private func countLabel(_ count: Int) -> String {
        return count == 1 ? "1 route" : "\(count) routes"
    }

    private func metadataItem(_ title: String, icon: some View) -> some View {
        HStack(spacing: compact ? 3 : 5) {
            icon.accessibilityHidden(true)
            Text(title)
        }
    }

    private func gradeRange(for routes: [ClimbingRoute]) -> String? {
        guard
            let easiest = routes.min(by: { $0.grade.rank < $1.grade.rank }),
            let hardest = routes.max(by: { $0.grade.rank < $1.grade.rank })
        else { return nil }

        return easiest.grade.value == hardest.grade.value
            ? easiest.grade.value : "\(easiest.grade.value)–\(hardest.grade.value)"
    }
}
