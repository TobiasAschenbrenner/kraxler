import SwiftUI

struct RouteCardHeader: View {
    let origin: String
    let closeCard: () -> Void
    var showsBack = true
    var onBack: (() -> Void)?
    var areaName: String?

    var body: some View {
        CardHeader {
            if showsBack {
                CardBackButton(action: onBack)
                    .accessibilityIdentifier(origin + "-route-back")
            } else {
                Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
            }
            HStack(spacing: 7) {
                if let areaName {
                    KraxlerBrandMark(size: 24)
                    Text(areaName)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .accessibilityIdentifier("route-area-name")
                }
            }
            .frame(maxWidth: .infinity)
            CardCloseButton(action: closeCard)
                .accessibilityLabel("Close route")
                .accessibilityIdentifier(origin + "-route-close")
        }
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }
}
