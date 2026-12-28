import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct CardSectionStyleTests {
    @Test(arguments: [DynamicTypeSize.large, .xxLarge])
    func compactAndCenteredTitlesHaveTheSameSize(_ size: DynamicTypeSize) {
        func measure(_ text: some View) -> CGSize {
            let host = UIHostingController(rootView: text.dynamicTypeSize(size).fixedSize())
            return host.sizeThatFits(in: CGSize(width: 400, height: 100))
        }
        let title = Text("Library")
        let centered = measure(title.font(KraxlerDesign.navigationTitle))
        #expect(measure(title.cardHeadingFont(compact: true)) == centered)
        #expect(measure(title.cardHeadingFont(compact: false)).height > centered.height)
    }

    @Test
    func scrollingTitleTracksOnlyTheStartOfTheList() {
        let start = CardTitlePosition(offset: -5, centersTitle: true)
        let lifting = CardTitlePosition(offset: 6, centersTitle: true)
        let compact = CardTitlePosition(offset: 12, centersTitle: true)
        #expect(!start.compact && start.lift == 0)
        #expect(!lifting.compact && lifting.lift == 6)
        #expect(compact.compact && compact.centersTitle)
        #expect(compact == CardTitlePosition(offset: 400, centersTitle: true))
        let fixed = CardTitlePosition(offset: 6)
        #expect(fixed.compact && fixed.lift == 0)
    }

    @Test
    func arrivingHeaderOwnsBothSlotsRegardlessOfTreeOrder() {
        let close = CardCloseButton(action: {})
        let start = ContinuousClock.now
        let downloads = CardNavigationControls(back: .custom({}), backID: "Back", backLabel: "Back",
                                               close: nil, appeared: start)
        let settings = CardNavigationControls(back: nil, backID: nil, backLabel: "Back",
                                              close: close, appeared: start + .seconds(1))
        let account = CardNavigationControls(back: .custom({}), backID: "Back", backLabel: "Back",
                                             close: close, appeared: start + .seconds(2))
        var dragging: CardNavigationControls? = downloads
        dragging?.backPhase = .dragging
        CardNavigationControls.reduce(value: &dragging) { settings }
        #expect(dragging?.close == nil)
        #expect(dragging?.backID == nil)
        var cancelled: CardNavigationControls? = downloads
        cancelled?.backPhase = .cancelling
        CardNavigationControls.reduce(value: &cancelled) { settings }
        #expect(cancelled?.backID == "Back")
        #expect(cancelled?.close == nil)
        for (old, new) in [(downloads, settings), (settings, account), (downloads, account)] {
            for (first, last) in [(old, new), (new, old)] {
                var controls: CardNavigationControls? = first
                CardNavigationControls.reduce(value: &controls) { last }
                #expect(controls?.appeared == new.appeared)
                #expect(controls?.backID == new.backID)
                #expect(controls?.close != nil)
            }
        }
    }

    @Test(arguments: [true, false])
    func primaryCardActionUsesTheStandardPillHeight(enabled: Bool) {
        let button = Button("Send verification link") {}
            .buttonStyle(CardPrimaryActionStyle())
            .disabled(!enabled)
            .dynamicTypeSize(.large)
        let host = UIHostingController(rootView: button)
        let size = host.sizeThatFits(in: CGSize(width: 350, height: 200))
        #expect(abs(size.height - KraxlerDesign.cardPillHeight) < 0.5)
    }

    @Test(arguments: [CGFloat(2), CGFloat(3)])
    func lowerCornersFillWithTheLastDisplayPixel(_ scale: CGFloat) {
        var surface = CardSurface(inset: KraxlerDesign.halfCardInset)
        #expect(surface.cornerCoverage(scale: scale) == 0)
        for pixels in [CGFloat(2), 1, 0.75, 0.5, 0.25, 0.01, 0, -0.01, 0.25, 1] {
            surface.animatableData = pixels / scale
            let expected = 1 - min(1, max(0, pixels))
            #expect(abs(surface.cornerCoverage(scale: scale) - expected) < 0.0001)
        }
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func halfHeightUsesOneTranslucentFill(_ scheme: ColorScheme) {
        var values = EnvironmentValues()
        values.colorScheme = scheme
        values.isMapCardExpanded = false
        let sections = values.cardSections
        let opacity = sections.group.resolve(in: values).opacity
        #expect(opacity > 0 && opacity < 0.3)
        #expect(sections.group == sections.control)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func sectionColorFollowsTheSamePathInBothDirections(_ scheme: ColorScheme) {
        var values = EnvironmentValues()
        values.colorScheme = scheme
        var previous: Float = 0
        for step in 0...10 {
            values.cardExpansion = CGFloat(step) / 10
            values.isMapCardExpanded = false
            let opening = values.cardSections
            values.isMapCardExpanded = true
            let closing = values.cardSections
            #expect(opening.group == closing.group)
            #expect(opening.control == closing.control)
            let opacity = opening.group.resolve(in: values).opacity
            #expect(opacity > previous)
            previous = opacity
        }
    }

    @Test func fullHeightAndReducedTransparencyKeepStandardBackgrounds() {
        let full = EnvironmentValues().cardSections
        #expect(full.group == KraxlerDesign.sectionBackground)
        #expect(full.control == KraxlerDesign.sectionBackground.opacity(0.66))

        let reduced = CardSectionStyle(expansion: 0, scheme: .dark, reduceTransparency: true)
        #expect(reduced.tint == nil)
        #expect(reduced.group == full.group)
    }
}
