import SwiftUI

struct AreaSummaryHeader: View {
    private static let compactPadding: CGFloat = 12
    static let compactBarHeight = KraxlerDesign.grabberHeight + KraxlerDesign.controlSize + compactPadding

    let area: ClimbingArea
    let routes: [ClimbingRoute]?
    let totalCount: Int?

    let compact: Bool
    let closeCard: () -> Void
    @Environment(\.cardBackAction) private var onBack
    @Binding var filters: RouteFilters
    let issue: DownloadIssue?
    @ScaledMetric(relativeTo: .title2) private var nestedTitleSize: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: KraxlerDesign.controlSpacing) {
                if onBack != nil {
                    CardBackButton()
                        .accessibilityLabel("Back to Downloads")
                        .accessibilityIdentifier("area-downloads-back")
                }
                title
                    .frame(maxWidth: .infinity, minHeight: KraxlerDesign.controlSize,
                           alignment: onBack == nil ? .leading : .center)
                CardCloseButton(action: closeCard)
                    .accessibilityLabel("Close area")
                    .accessibilityIdentifier("area-detail-close")
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.bottom, compact ? Self.compactPadding : 14)

            if !compact { summary }

            if !filters.isEmpty {
                AppliedRouteFilters(filters: $filters)
                    .padding(.horizontal, KraxlerDesign.pagePadding)
                    .padding(.bottom, 8)
            }

            if !compact { routesHeading }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var title: some View {
        VStack(alignment: onBack == nil ? .leading : .center, spacing: 2) {
            Text(area.name)
                .font(compact ? .title2.bold() : titleFont)
                .multilineTextAlignment(onBack == nil ? .leading : .center)
                .lineLimit(compact ? 1 : 2)
                .minimumScaleFactor(0.82)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-detail-name")
            // A transient warning still fits in the compact controls row.
            if compact, let issue { warning(issue) }
        }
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
        .padding(.bottom, 16)
    }

    private var routesHeading: some View {
        HStack(spacing: 8) {
            Text("Routes")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-routes-heading")
            Spacer(minLength: 0)
            if !useSummaryLine, let issue {
                warning(issue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
        }
        .padding(.bottom, 12)
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }

    @State private var width: CGFloat = 0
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
        HStack(spacing: 13) {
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
        .font(.subheadline.weight(.medium))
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
        HStack(spacing: 5) {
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
