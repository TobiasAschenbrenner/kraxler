import SwiftUI

struct AreaActionPill: View {
    static let bottomClearance: CGFloat = 88

    let area: ClimbingArea
    let downloads: OfflineDownloadsStore?
    let filterCount: Int
    let showFilters: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let downloads {
                OfflineDownloadControl(area: area, store: downloads)
                Divider()
                    .frame(height: 30)
                    .padding(.horizontal, 6)
            }

            Button(action: showFilters) {
                Image(systemName: "line.3.horizontal.decrease")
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
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .glassEffect(.regular, in: .capsule)
        .padding(.trailing, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }
}

extension View {
    func areaActionTarget() -> some View {
        font(KraxlerDesign.controlIcon)
            .frame(width: 56, height: 56)
            .contentShape(Rectangle())
    }
}
