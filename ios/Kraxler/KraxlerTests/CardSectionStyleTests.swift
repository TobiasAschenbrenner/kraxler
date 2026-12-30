import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct CardSectionStyleTests {
    @Test
    func compactTitleUsesEighteenPointsAndScalesWithTextSize() {
        func measure(_ text: some View, at size: DynamicTypeSize = .large) -> CGSize {
            let host = UIHostingController(rootView: text.dynamicTypeSize(size).fixedSize())
            return host.sizeThatFits(in: CGSize(width: 400, height: 100))
        }
        let title = Text("Library")
        let compact = title.cardHeadingFont(.compact)
        let baseline = measure(compact)
        #expect(baseline == measure(title.font(.system(size: 18, weight: .semibold))))
        #expect(measure(compact, at: .xxLarge).height > baseline.height)
        #expect(measure(title.cardHeadingFont(.expanded)).height > baseline.height)
        #expect(measure(title.cardHeadingFont(.subtitle)).height < baseline.height)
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
    func resizingRouteKeepsTheFirstLineVisibleAndClearsSpaceAboveTheGrade() {
        var previousHeight: CGFloat = 0
        for step in 0...100 {
            let title = RouteTitleTransition(expansion: CGFloat(step) / 100)
            #expect(title.firstLine + title.scrollingLine == 1)
            #expect(title.firstLine == 0 || title.alignment == 1)
            #expect(title.lowerLines == 0 || title.extraHeightFraction == 1)
            #expect(title.lowerLines == 0 || title.scrollingLine == 0)
            #expect(title.extraHeightFraction >= previousHeight)
            if step <= 10 { #expect(title.extraHeightFraction == 0) }
            if step >= 80 { #expect(title.lowerLines == 1) }
            previousHeight = title.extraHeightFraction
        }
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
        let button = Button("Send Verification Link") {}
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

    @Test(arguments: [false, true])
    func slidingPageFollowsBothVisibleCardEdges(floating: Bool) {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 414, height: 460))
        let top: CGFloat = floating ? 0 : 20
        let bottom = container.bounds.height - (floating ? KraxlerDesign.halfCardInset : 0)
        let outline = CardPageOutline(height: bottom - top, floating: floating)
        let path = outline.path(in: container, topInset: top)
        #expect(path.boundingBoxOfPath.minY == top)
        #expect(path.boundingBoxOfPath.maxY == bottom)
        for x in [CGFloat(2), container.bounds.width - 2] {
            #expect(!path.contains(CGPoint(x: x, y: top + 2)))
            #expect(path.contains(CGPoint(x: x, y: container.bounds.midY)))
            #expect(path.contains(CGPoint(x: x, y: bottom - 2)) == !floating)
        }
        #expect(container.subviews.isEmpty)
    }

    @Test
    func floatingPageMatchesTheRestingCardOnThisDisplay() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let inset = KraxlerDesign.halfCardInset
        let frame = window.bounds.insetBy(dx: inset, dy: inset)
        let card = UIView(frame: frame)
        window.addSubview(card)
        card.cornerConfiguration = .corners(radius: .containerConcentric(minimum: KraxlerDesign.minimumCardBottomRadius))
        let radius = card.effectiveRadius(corner: .bottomLeft)

        let container = UIView(frame: frame.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: -inset, right: 0)))
        window.addSubview(container)
        let outline = CardPageOutline(height: card.bounds.height, floating: true)
        let path = outline.path(in: container, topInset: 0)
        let expected = UnevenRoundedRectangle(topLeadingRadius: KraxlerDesign.cardTopRadius,
                                              bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                                              topTrailingRadius: KraxlerDesign.cardTopRadius)
            .path(in: card.bounds).cgPath
        #expect(path == expected)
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
        var values = EnvironmentValues()
        values.colorScheme = .light
        #expect(values.cardSections.control == KraxlerDesign.screenControlBackground)
        values.cardExpansion = 1
        let full = values.cardSections
        #expect(full.group == KraxlerDesign.sectionBackground)
        #expect(full.control == full.group)
        values.colorScheme = .dark
        #expect(values.cardSections.control == KraxlerDesign.screenControlBackground)

        let reduced = CardSectionStyle(expansion: 0, scheme: .dark, reduceTransparency: true)
        #expect(reduced.tint == nil)
        #expect(reduced.group == full.group)
    }
}
