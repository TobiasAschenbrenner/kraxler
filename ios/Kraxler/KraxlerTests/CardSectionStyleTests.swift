import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct CardSectionStyleTests {
    @Test func lowerCornersFollowTheDisplayOnlyAtHalfHeight() {
        let half = CardCorners.bottom(progress: 0)
        let full = CardCorners.bottom(progress: 1)
        #expect(half == .concentric(minimum: .fixed(32)))
        #expect(full == .fixed(0))
        let middle = CardCorners.bottom(progress: 0.5)
        #expect(middle != half && middle != full)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func halfHeightUsesOneTranslucentFill(_ scheme: ColorScheme) {
        var values = EnvironmentValues()
        values.colorScheme = scheme
        values.isMapCardExpanded = false
        let sections = values.cardSections
        let opacity = sections.group.resolve(in: values).opacity
        #expect(opacity > 0 && opacity < 1)
        #expect(sections.group == sections.control)
        #expect(sections.group == sections.result)
    }

    @Test func fullHeightAndReducedTransparencyKeepStandardBackgrounds() {
        let full = EnvironmentValues().cardSections
        #expect(full.group == KraxlerDesign.sectionBackground)
        #expect(full.control == KraxlerDesign.sectionBackground.opacity(0.66))
        #expect(full.result == Color.primary.opacity(0.05))

        let reduced = CardSectionStyle(expanded: false, scheme: .dark, reduceTransparency: true)
        #expect(reduced.tint == nil)
        #expect(reduced.group == full.group)
    }
}
