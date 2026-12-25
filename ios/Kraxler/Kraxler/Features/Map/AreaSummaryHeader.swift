import SwiftUI

struct AreaSummaryHeader: View {
    let area: ClimbingArea
    let routes: [ClimbingRoute]?
    let totalCount: Int?

    let compact: Bool
    let closeCard: () -> Void
    let onBack: (() -> Void)?
    @ScaledMetric(relativeTo: .title2) private var nestedTitleSize: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 14) {
            HStack(alignment: .top, spacing: KraxlerDesign.controlSpacing) {
                if let onBack {
                    CardBackButton(action: onBack)
                        .accessibilityLabel("Back to Downloads")
                        .accessibilityIdentifier("area-downloads-back")
                }
                Text(area.name)
                    .font(compact ? .title2.bold() : titleFont)
                    .multilineTextAlignment(onBack == nil ? .leading : .center)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.82)
                    .frame(maxWidth: .infinity, minHeight: KraxlerDesign.controlSize,
                           alignment: onBack == nil ? .leading : .center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("area-detail-name")
                CardCloseButton(action: closeCard)
                    .accessibilityLabel("Close area")
                    .accessibilityIdentifier("area-detail-close")
            }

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
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, compact ? 10 : 16)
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
        Label(title, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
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
