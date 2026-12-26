import SwiftUI

struct AreaSummaryHeader: View {
    let area: ClimbingArea
    let routes: [ClimbingRoute]?
    let totalCount: Int?

    @Environment(\.isMapCardExpanded) private var expanded
    let compact: Bool
    let scroll: AreaHeaderScroll
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let closeCard: () -> Void
    @Environment(\.cardBackAction) private var onBack
    @Binding var filters: RouteFilters
    let issue: DownloadIssue?
    @ScaledMetric(relativeTo: .title2) private var nestedTitleSize: CGFloat = 24

    var body: some View {
        let travel = expanded ? scroll.distance : 0
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(alignment: .top) {
                if onBack != nil {
                    CardBackButton()
                        .accessibilityLabel("Back to Downloads")
                        .accessibilityIdentifier("area-downloads-back")
                }
                VStack(alignment: onBack == nil ? .leading : .center, spacing: 1) {
                    title
                    if compact {
                        if let issue {
                            warning(issue).lineLimit(1).minimumScaleFactor(0.82)
                        } else {
                            metadata
                        }
                    }
                }
                // Transition the text as a unit. The controls and the list inset stay fixed.
                .offset(y: compact || reduceMotion ? 0 : -travel / 3)
                .id(compact)
                .transition(.opacity)
                .frame(maxWidth: .infinity, minHeight: KraxlerDesign.controlSize,
                       alignment: onBack == nil ? .leading : .center)
                CardCloseButton(action: closeCard)
                    .accessibilityLabel("Close area")
                    .accessibilityIdentifier("area-detail-close")
            }

            if !compact {
                summary.offset(y: -travel * 0.6)
                routeControls.offset(y: -travel)
            }
        }
        .onGeometryChange(for: CGSize?.self) { compact ? nil : $0.size } action: { size in
            if let size { expandedSize = size }
        }
        .overlay {
            if compact {
                // A wrapped title or active filters can leave space before the
                // first row. Keep the section heading with that row until it
                // passes under the glass, without changing the list's inset.
                GeometryReader { bar in
                    let room = expandedSize.height - bar.size.height - travel
                    if room >= headingHeight {
                        routeControls
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(height: room, alignment: .bottom)
                            .clipped()
                            .opacity(min(1, (room - headingHeight) / KraxlerDesign.cardContentGap))
                            .contentShape(Rectangle())
                            .offset(y: bar.size.height)
                    }
                }
            }
        }
    }

    private var routeControls: some View {
        VStack(spacing: 0) {
            if !filters.isEmpty {
                AppliedRouteFilters(filters: $filters)
                    .padding(.horizontal, KraxlerDesign.pagePadding)
                    .padding(.bottom, KraxlerDesign.cardContentGap)
            }
            routesHeading
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headingHeight = $0 }
        }
    }

    private var title: some View {
        Group {
            if expanded && !compact {
                Text(area.name)
                    .multilineTextAlignment(onBack == nil ? .leading : .center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
            } else {
                CardName(name: area.name)
            }
        }
        .font(compact ? KraxlerDesign.navigationTitle : titleFont)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("area-detail-name")
    }

    private var summary: some View {
        ZStack(alignment: .leading) {
            metadata
                .opacity(useSummaryLine ? 0 : 1)
                .accessibilityHidden(useSummaryLine)
            if width < warningWidth {
                // Reserve the longest warning at this text size before it
                // appears. Wrapped text must not shift a scrolled route.
                Text(DownloadIssue.mobileDisabled.rawValue)
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                if let issue { warning(issue) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }

    private var routesHeading: some View {
        HStack(spacing: 8) {
            CardSectionHeading(title: "Routes")
                .accessibilityIdentifier("area-routes-heading")
            Spacer(minLength: 0)
            if !compact, !useSummaryLine, let issue {
                warning(issue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
        }
        .padding(.bottom, KraxlerDesign.sectionHeadingGap)
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }

    @State private var headingHeight: CGFloat = 0
    @State private var expandedSize: CGSize = .zero
    private var width: CGFloat { expandedSize.width }
    @ScaledMetric(relativeTo: .footnote) private var warningWidth: CGFloat = 350

    private var useSummaryLine: Bool {
        issue != nil && width < warningWidth
    }

    private func warning(_ issue: DownloadIssue) -> some View {
        Text(issue.rawValue)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(issue == .mobileDisabled ? KraxlerDesign.downloadWarning : KraxlerDesign.downloadError)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("offline-download-error")
    }

    private var metadata: some View {
        HStack(spacing: compact ? 8 : 13) {
            if let routes {
                metadataItem(countLabel(routes.count), systemImage: "square.stack.3d.up")
                    .layoutPriority(1)
                if let gradeRange = gradeRange(for: routes) {
                    metadataItem(gradeRange, systemImage: "chart.bar")
                }
                if let discipline = dominantDiscipline(in: routes) {
                    metadataItem(discipline, systemImage: "figure.climbing")
                }
            } else {
                // Reserve the same Dynamic Type line while the count loads.
                metadataItem(countLabel(0), systemImage: "square.stack.3d.up").hidden()
            }
        }
        .font(compact ? KraxlerDesign.cardSubtitle : .subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
    }

    private var titleFont: Font {
        onBack == nil ? KraxlerDesign.cardTitle : .system(size: nestedTitleSize, weight: .bold)
    }

    private func countLabel(_ count: Int) -> String {
        if let totalCount {
            return "\(count) of \(totalCount) " + (totalCount == 1 ? "route" : "routes")
        }
        return count == 1 ? "1 route" : "\(count) routes"
    }

    private func metadataItem(_ title: String, systemImage: String) -> some View {
        HStack(spacing: compact ? 3 : 5) {
            Image(systemName: systemImage).accessibilityHidden(true)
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

    private func dominantDiscipline(in routes: [ClimbingRoute]) -> String? {
        let discipline = Dictionary(grouping: routes, by: \.discipline)
            .max(by: { $0.value.count < $1.value.count })?.key
        guard let discipline else { return nil }
        return switch discipline {
        case .sport: "Mostly sport"
        case .trad: "Mostly trad"
        case .bouldering: "Mostly bouldering"
        }
    }
}
