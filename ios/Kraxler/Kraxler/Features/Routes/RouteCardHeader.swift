import SwiftUI

struct RouteCardHeader: View {
    let origin: String
    let closeCard: () -> Void
    var showsBack = true
    var onBack: (() -> Void)?
    var areaName: String?
    var inlineRoute: String?

    var body: some View {
        CardHeader {
            if showsBack {
                CardBackButton(action: onBack)
                    .accessibilityIdentifier(origin + "-route-back")
            } else {
                Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
            }
            Group {
                if let inlineRoute {
                    inlineTitle(route: inlineRoute)
                        .transition(.blurReplace)
                } else if let areaName {
                    HStack(spacing: 7) {
                        KraxlerBrandMark(size: 24)
                        Text(areaName)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                            .accessibilityIdentifier("route-area-name")
                    }
                    .transition(.blurReplace)
                } else {
                    Spacer()
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            CardCloseButton(action: closeCard)
                .accessibilityLabel("Close route")
                .accessibilityIdentifier(origin + "-route-close")
        }
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
    }

    private func inlineTitle(route: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(areaName.map { "\($0) · \(route)" } ?? route)
                .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 1) {
                Text(route)
                if let areaName {
                    Text(areaName).font(.caption).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("route-inline-title")
        .accessibilityAddTraits(.isHeader)
    }
}
