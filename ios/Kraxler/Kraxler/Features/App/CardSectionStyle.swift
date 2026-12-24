import SwiftUI

struct CardSectionStyle {
    // The card already blurs the map. Only tint the rows so they share that glass.
    let tint: Color?

    init(expanded: Bool, scheme: ColorScheme, reduceTransparency: Bool) {
        if expanded || reduceTransparency {
            tint = nil
        } else if scheme == .dark {
            tint = .white.opacity(18 / 255)
        } else {
            tint = Color(red: 253 / 255, green: 253 / 255, blue: 1).opacity(188 / 255)
        }
    }

    var group: Color { tint ?? KraxlerDesign.sectionBackground }
    var control: Color { tint ?? KraxlerDesign.sectionBackground.opacity(0.66) }
    var result: Color { tint ?? Color.primary.opacity(0.05) }
}

extension EnvironmentValues {
    var cardSections: CardSectionStyle {
        CardSectionStyle(
            expanded: isMapCardExpanded,
            scheme: colorScheme,
            reduceTransparency: accessibilityReduceTransparency
        )
    }
}
