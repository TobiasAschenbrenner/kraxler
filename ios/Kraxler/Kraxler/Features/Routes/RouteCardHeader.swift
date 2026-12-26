import SwiftUI

struct RouteCardHeader: View {
    let origin: String
    let closeCard: () -> Void
    var showsBack = true
    var onBack: (() -> Void)?
    var areaName: String?
    var routeName: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CardHeader {
            if showsBack {
                CardBackButton()
                    .accessibilityIdentifier(origin + "-route-back")
            } else {
                Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
            }
            HStack(spacing: 7) {
                if routeName == nil, areaName != nil {
                    KraxlerBrandMark(size: 24)
                }
                if let title = routeName ?? areaName {
                    Text(title)
                        .font(KraxlerDesign.navigationTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(routeName == nil ? "route-area-name" : "route-header-name")
                        .contentTransition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: routeName)
            CardCloseButton(action: closeCard)
                .accessibilityLabel("Close route")
                .accessibilityIdentifier(origin + "-route-close")
        }
    }
}
