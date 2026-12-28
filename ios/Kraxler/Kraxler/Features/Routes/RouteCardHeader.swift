import SwiftUI

struct RouteCardHeader: View {
    let origin: String
    let closeCard: () -> Void
    var showsBack = true
    var areaName: String?
    var routeName: String?
    var compact = false

    var body: some View {
        CardHeader(
            backID: showsBack ? origin + "-route-back" : nil,
            close: CardCloseButton(identifier: origin + "-route-close", label: "Close route", action: closeCard)
        ) {
            if !showsBack {
                Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
            }
            RouteHeading(areaName: areaName, routeName: routeName, progress: compact ? 1 : 0)
                .frame(maxWidth: .infinity)
        }
    }
}

// Follow the glass animation in both directions. Swap the single label at
// zero opacity so a quick reversal can never put the logo over the route.
private struct RouteHeading: View, Animatable {
    let areaName: String?
    let routeName: String?
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let compact = progress >= 0.5
        let opacity = abs(2 * progress - 1)
        VStack(spacing: 1) {
            if compact, let routeName {
                CardName(name: routeName)
                    .font(KraxlerDesign.navigationTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("route-header-name")
            }
            if let areaName {
                CardName(name: areaName, showsBrandMark: !compact)
                    .font(compact ? KraxlerDesign.cardSubtitle : KraxlerDesign.navigationTitle)
                    .foregroundStyle(compact ? .secondary : .primary)
                    .accessibilityAddTraits(compact ? [] : .isHeader)
                    .accessibilityIdentifier("route-area-name")
            }
        }
        .id(compact)
        .transition(.identity)
        .opacity(opacity)
        .offset(y: compact ? 7 * (1 - opacity) : 0)
    }
}
