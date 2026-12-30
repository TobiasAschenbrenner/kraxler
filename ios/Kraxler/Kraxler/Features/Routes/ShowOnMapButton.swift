import SwiftUI

struct ShowOnMapButton: View {
    let target: RouteMapTarget
    @Environment(\.mapCardActions) private var cardActions

    var body: some View {
        if let cardActions {
            Button { cardActions.showOnMap(target) } label: {
                Label(target.start == nil ? "Show Area" : "Show on Map", systemImage: "map")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(KraxlerIconButtonStyle(inCard: true))
            .accessibilityIdentifier("route-show-area")
            .onDisappear { cardActions.clearMapFocus(target) }
            .padding(.trailing, KraxlerDesign.pagePadding)
            .padding(.bottom, KraxlerDesign.sectionSpacing)
        }
    }
}
