import SwiftUI

struct ShowAreaButton: View {
    let area: ClimbingArea
    @Environment(\.mapCardActions) private var cardActions

    var body: some View {
        if let cardActions {
            Button { cardActions.showArea(area) } label: {
                Label("Show area", systemImage: "map")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minWidth: 124, minHeight: KraxlerDesign.cardPillHeight)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityIdentifier("route-show-area")
            .padding(.trailing, KraxlerDesign.pagePadding)
            .padding(.bottom, KraxlerDesign.sectionSpacing)
        }
    }
}
