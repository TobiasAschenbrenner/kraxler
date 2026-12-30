import SwiftUI

enum AreaHeaderMode {
    case expanded, concealed, compact
}

extension EnvironmentValues {
    @Entry var areaHeaderMode = AreaHeaderMode.expanded
}

// Map and Search areas scroll their large summary with the routes. Areas opened
// from Downloads use a single centered navigation title throughout.
struct AreaHeaderScroll: ViewModifier {
    let summary: AreaSummaryHeader
    let closeCard: () -> Void
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var compact = false
    @State private var extraTitleHeight: CGFloat = 0

    func body(content: Content) -> some View {
        if summary.origin == .downloads {
            // From Downloads the two-line title already fits between Back and
            // Close. Only the glass changes as the route list scrolls.
            content
                .scrollingCardHeader { header(showsTitle: true) }
        } else {
            scrollingSummary(content)
        }
    }

    private func scrollingSummary(_ content: Content) -> some View {
        let pinned = expanded && compact
        return content
            .environment(\.areaHeaderMode, pinned ? .concealed : .expanded)
            .onPreferenceChange(AreaTitleHeight.self) { height in
                // Keep the last measurement while the list hides or recycles
                // the title. Changing the row height would jump the routes.
                if let height { extraTitleHeight = max(0, height - KraxlerDesign.controlSize) }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                // Let any extra lines scroll away before the normal handoff.
                let distance = geometry.contentOffset.y + geometry.contentInsets.top
                return distance >= CardTitlePosition.handoff + extraTitleHeight
            } action: { _, next in
                compact = next
            }
            .onChange(of: expanded) { if !expanded { compact = false } }
            .onChange(of: summary.filters) { compact = false }
            .onChange(of: summary.routes == nil) { compact = false }
            .overlay(alignment: .top) {
                header(showsTitle: pinned)
                    .background(alignment: .top) {
                        if pinned {
                            CardHeaderMaterial()
                        } else if extraTitleHeight > 0 {
                            // A wrapped line can reach the grabber before the title centers.
                            CardHeaderFade(fadeHeight: KraxlerDesign.grabberHeight / 2)
                                .frame(height: KraxlerDesign.grabberHeight)
                        }
                    }
                    .overlay {
                        if pinned { PinnedHeaderSurface().transition(.identity) }
                    }
                    .allowsHitTesting(pinned)
                    .animation(expanded ? KraxlerDesign.headerAnimation(compacting: pinned, reduceMotion: reduceMotion) : nil,
                               value: pinned)
            }
            .compositingGroup()
            .scrollEdgeEffectHidden(for: .top)
    }

    private func header(showsTitle: Bool) -> some View {
        CardHeader(
            backID: summary.origin.backID,
            backLabel: summary.origin == .downloads ? "Back to Downloads" : "Back to Search",
            close: CardCloseButton(identifier: "area-detail-close", label: "Close area", action: closeCard)
        ) {
            if showsTitle {
                summary
                    .environment(\.areaHeaderMode, .compact)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, summary.origin == .map ? KraxlerDesign.controlSize + KraxlerDesign.controlSpacing : 0)
                    .transition(.compactTitle(reduceMotion: reduceMotion))
            } else {
                Spacer(minLength: 0)
            }
        }
    }
}
