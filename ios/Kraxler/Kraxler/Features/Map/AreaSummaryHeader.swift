import SwiftUI

struct AreaSummaryHeader: View {
    let area: ClimbingArea
    let routes: [ClimbingRoute]?
    let totalCount: Int?

    @Binding var filters: RouteFilters
    let issue: DownloadIssue?
    @Environment(\.cardTitleIsInline) private var inline

    // A warning follows the title into the bar. Never show two copies while
    // the large heading is only partly covered.
    private var summaryIssue: DownloadIssue? { inline ? nil : issue }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(area.name)
                .font(KraxlerDesign.cardTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-detail-name")
                .padding(.bottom, 8)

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
                    if let summaryIssue { warning(summaryIssue) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 16)

            if !filters.isEmpty {
                AppliedRouteFilters(filters: $filters)
                    .padding(.bottom, 8)
            }

            HStack(spacing: 8) {
                Text("Routes")
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("area-routes-heading")
                Spacer(minLength: 0)
                if !useSummaryLine, let summaryIssue {
                    warning(summaryIssue)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
            .padding(.bottom, 12)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .footnote) private var warningWidth: CGFloat = 350

    private var useSummaryLine: Bool {
        summaryIssue != nil && width < warningWidth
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

    var inlineTitle: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(area.name)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("area-inline-name")
            if let issue {
                warning(issue)
            } else if let routes {
                Text(countLabel(routes.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("area-inline-count")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func countLabel(_ count: Int) -> String {
        if let totalCount {
            return "\(count) of \(totalCount) " + (totalCount == 1 ? "route" : "routes")
        }
        return count == 1 ? "1 route" : "\(count) routes"
    }

    private func metadataItem(_ title: String, systemImage: String) -> some View {
        // A List reserves a leading icon column for each Label, which
        // truncates the discipline in a half-height card.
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
