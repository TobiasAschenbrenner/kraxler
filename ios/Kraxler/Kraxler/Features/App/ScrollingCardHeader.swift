import SwiftUI

extension EnvironmentValues {
    @Entry var cardTitlePosition = CardTitlePosition()
}

// Keep the title independent of the height of any accessory below it.
// In Library, for example, the picker can reappear halfway down a list.
nonisolated struct CardTitlePosition: Equatable {
    static let handoff: CGFloat = 10
    let compact: Bool
    let lift: CGFloat
    let centersTitle: Bool

    init(geometry: ScrollGeometry, centersTitle: Bool) {
        self.init(offset: geometry.contentOffset.y + geometry.contentInsets.top, centersTitle: centersTitle)
    }

    init(offset: CGFloat = 0, centersTitle: Bool = false) {
        // The large title can lift a few points before the compact bar
        // takes over. The glass and its divider belong to that compact bar.
        compact = centersTitle ? offset >= Self.handoff : offset > 1
        self.centersTitle = centersTitle
        lift = centersTitle ? min(Self.handoff, max(0, offset)) : 0
    }
}

extension View {
    func scrollingCardHeader<Header: View>(
        compact: Bool? = nil, showsMaterial: Bool = true, centersTitle: Bool = false,
        @ViewBuilder _ header: () -> Header
    ) -> some View {
        modifier(ScrollingCardHeader(header: header(), compact: compact,
                                     showsMaterial: showsMaterial, centersTitle: centersTitle))
    }
}

// The card supplies the background at every height. Only the last part of
// expansion needs a scrolling material over it.
private enum HeaderVisibility {
    static func material(_ expansion: CGFloat?) -> Double {
        let t = min(1, max(0, (Double(expansion ?? 1) - 0.85) / 0.15))
        return t * t * (3 - 2 * t)
    }
}

struct CardHeaderFade: View {
    @Environment(\.cardExpansion) private var expansion
    let fadeHeight: CGFloat

    var body: some View {
        let fill = KraxlerDesign.cardBackground
        VStack(spacing: 0) {
            fill
            LinearGradient(colors: [fill, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: fadeHeight)
        }
        .opacity(HeaderVisibility.material(expansion))
        .allowsHitTesting(false)
    }
}

// Cut out only the area under the actual bar. A second overlay on the
// scroll view would start below the inset and erase the first visible rows.
private struct CoveredRows: View {
    @Environment(\.cardExpansion) private var expansion

    var body: some View {
        Color.black
            .opacity(1 - pow(HeaderVisibility.material(expansion), 3))
            .blendMode(.destinationOut)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct CardHeaderMaterial: View {
    @Environment(\.cardExpansion) private var expansion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        CoveredRows()
        Group {
            if reduceTransparency {
                KraxlerDesign.cardBackground
            } else {
                HeaderBlur()
                    .overlay {
                        KraxlerDesign.cardBackground
                            .mix(with: KraxlerDesign.sectionBackground, by: scheme == .light ? 0.62 : 0.56)
                            .opacity(contrast == .increased ? 0.94 : 0.81)
                    }
            }
        }
        .overlay(alignment: .bottom) {
            Divider().opacity(scheme == .light && contrast == .standard ? 0.5 : 1)
        }
        .opacity(reduceTransparency ? 1 : HeaderVisibility.material(expansion))
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

// Keep the blur radius small enough to suggest a row behind the title.
// Fading the entire effect would also let sharp letter edges through.
private struct HeaderBlur: UIViewRepresentable {
    func makeUIView(context: Context) -> BlurView {
        BlurView(effect: nil)
    }

    func updateUIView(_ view: BlurView, context: Context) {}

    final class BlurView: UIVisualEffectView {
        private var animator: UIViewPropertyAnimator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            animator?.stopAnimation(true)
            animator = nil
            effect = nil
            guard window != nil else { return }

            // UIKit installs the full effect if the animator starts during attachment.
            DispatchQueue.main.async { [weak self] in self?.applyBlur() }
        }

        private func applyBlur() {
            guard window != nil, animator == nil else { return }
            let blur = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
                self?.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            }
            blur.fractionComplete = 0.12
            // Commit the sampled radius after UIKit has rendered it. Leaving a
            // paused animation attached keeps the card from becoming idle.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak blur] in
                guard let self, let blur, self.animator === blur else { return }
                blur.stopAnimation(false)
                blur.finishAnimation(at: .current)
                self.animator = nil
            }
            animator = blur
        }
    }
}

private struct ScrollingCardHeader<Header: View>: ViewModifier {
    let header: Header
    let compact: Bool?
    let showsMaterial: Bool
    let centersTitle: Bool
    @State private var expandedHeight: CGFloat?
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = CardTitlePosition()

    func body(content: Content) -> some View {
        let title = expanded ? position : CardTitlePosition()
        let pinned = showsMaterial && title.compact
        content
            .onScrollGeometryChange(for: CardTitlePosition.self) { geometry in
                CardTitlePosition(geometry: geometry, centersTitle: centersTitle)
            } action: { _, next in
                position = next
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) { header }
                    .environment(\.cardTitlePosition, title)
                    .frame(maxWidth: .infinity)
                    .background {
                        // Allow drags in gaps without enlarging the close button.
                        if showsMaterial {
                            if pinned {
                                CardHeaderMaterial()
                                PinnedHeaderSurface().transition(.identity)
                            } else {
                                Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
                            }
                        }
                    }
                    .animation(KraxlerDesign.headerAnimation(compacting: pinned, reduceMotion: reduceMotion),
                               value: pinned)
                    // A collapsing header must keep the original list inset.
                    // Measuring the compact bar back into the list would change
                    // its offset and can repeatedly reverse the collapse.
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if compact == false { expandedHeight = height }
                    }
                    .frame(height: compact == true ? expandedHeight : nil, alignment: .top)
            }
            .compositingGroup()
            .scrollEdgeEffectHidden(for: .top)
    }
}
