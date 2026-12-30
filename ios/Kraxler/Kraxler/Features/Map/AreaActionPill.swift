import SwiftUI

struct AreaActionPill: View {
    static let bottomClearance = KraxlerDesign.controlSize + KraxlerDesign.sectionSpacing + 10

    let area: ClimbingArea
    let downloads: OfflineDownloadsStore?
    let filterCount: Int
    let showFilters: () -> Void

    var body: some View {
        HStack(spacing: KraxlerDesign.controlSpacing) {
            if let downloads {
                OfflineDownloadControl(area: area, store: downloads)
            }

            Button(action: showFilters) {
                Image(systemName: KraxlerDesign.filterIcon)
                    .foregroundStyle(filterCount > 0 ? KraxlerDesign.actionColor : .primary)
                    .areaActionTarget()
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
