import SwiftUI

struct RouteCardHeader: View {
    let origin: String
    let closeCard: () -> Void
    var showsBack = true
    var onBack: (() -> Void)?

    var body: some View {
        CardHeader {
            if showsBack {
                CardBackButton(action: onBack)
                    .accessibilityIdentifier(origin + "-route-back")
            }
            Spacer()
            CardCloseButton(action: closeCard)
                .accessibilityLabel("Close route")
                .accessibilityIdentifier(origin + "-route-close")
        }
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
        .cardResizeArea()
    }
}
