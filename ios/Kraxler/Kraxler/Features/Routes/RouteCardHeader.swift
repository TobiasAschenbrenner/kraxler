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
            VStack(spacing: 1) {
                if let routeName {
                    CardName(name: routeName)
                        .font(KraxlerDesign.navigationTitle)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("route-header-name")
                }
                if let areaName {
                    HStack(spacing: 7) {
                        if routeName == nil { KraxlerBrandMark(size: 24) }
                        CardName(name: areaName)
                            .font(routeName == nil ? KraxlerDesign.navigationTitle : KraxlerDesign.cardSubtitle)
                            .foregroundStyle(routeName == nil ? .primary : .secondary)
                            .accessibilityAddTraits(routeName == nil ? .isHeader : [])
                            .accessibilityIdentifier("route-area-name")
                    }
                }
            }
            .id(routeName != nil)
            .transition(.opacity)
            .frame(maxWidth: .infinity)
            .animation(KraxlerDesign.headerAnimation(compacting: routeName != nil, reduceMotion: reduceMotion),
                       value: routeName != nil)
            CardCloseButton(action: closeCard)
                .accessibilityLabel("Close route")
                .accessibilityIdentifier(origin + "-route-close")
        }
    }
}
