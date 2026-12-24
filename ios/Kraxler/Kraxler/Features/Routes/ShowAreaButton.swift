import SwiftUI

extension EnvironmentValues {
    @Entry var showClimbingArea: ((ClimbingArea) -> Void)? = nil
}

struct ShowAreaButton: View {
    let area: ClimbingArea
    @Environment(\.showClimbingArea) private var showArea

    var body: some View {
        if let showArea {
            Button { showArea(area) } label: {
                Label("Show area", systemImage: "map")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minWidth: 140, minHeight: 62)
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
