import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct CardSectionStyleTests {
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
        #expect(sections.group == sections.result)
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
            #expect(opening.result == closing.result)
            let opacity = opening.group.resolve(in: values).opacity
            #expect(opacity > previous)
            previous = opacity
        }
    }

    @Test func fullHeightAndReducedTransparencyKeepStandardBackgrounds() {
        let full = EnvironmentValues().cardSections
        #expect(full.group == KraxlerDesign.sectionBackground)
        #expect(full.control == KraxlerDesign.sectionBackground.opacity(0.66))
        #expect(full.result == Color.primary.opacity(0.05))

        let reduced = CardSectionStyle(expansion: 0, scheme: .dark, reduceTransparency: true)
        #expect(reduced.tint == nil)
        #expect(reduced.group == full.group)
    }
}
