import SwiftUI

struct AreaActionPill: View {
    static let bottomClearance = KraxlerDesign.controlSize + KraxlerDesign.sectionSpacing + 10

    let area: ClimbingArea
    let downloads: OfflineDownloadsStore?
    let filterCount: Int
    let showFilters: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let downloads {
                OfflineDownloadControl(area: area, store: downloads)
                Divider()
                    .frame(height: 22)
                    .padding(.horizontal, 5)
            }

            Button(action: showFilters) {
                Image(systemName: KraxlerDesign.filterIcon)
                    .foregroundStyle(.primary)
                    .areaActionTarget()
                    .overlay(alignment: .topTrailing) {
                        if filterCount > 0 {
                            Text(filterCount.formatted())
                                .font(.caption2.bold())
                                .monospacedDigit()
                                .foregroundStyle(Color(.systemBackground))
                                .padding(.horizontal, 4)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(KraxlerDesign.actionColor, in: .capsule)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .accessibilityLabel("Filter routes")
            .accessibilityValue(filterCount == 0 ? "No filters" : "\(filterCount) active")
            .accessibilityIdentifier("route-filter-button")
        }
        .buttonStyle(.plain)
        .frame(height: KraxlerDesign.cardPillHeight)
        .glassEffect(.regular, in: .capsule)
        .frame(height: KraxlerDesign.controlSize)
        .padding(.trailing, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }
}

extension View {
    func areaActionTarget() -> some View {
        font(.system(size: KraxlerDesign.areaPillIconSize, weight: .medium))
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            .contentShape(Rectangle())
    }
}
