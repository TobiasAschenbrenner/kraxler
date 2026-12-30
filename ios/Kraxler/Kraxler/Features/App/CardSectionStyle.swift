import SwiftUI

struct CardSectionStyle {
    private let floating: Color
    private let progress: Double
    private let expandedControl: Color

    init(expansion: CGFloat, scheme: ColorScheme, reduceTransparency: Bool, onMapCard: Bool = true) {
        // The card itself provides the glass. Avoid stacking materials on
        // controls and keep the map visible in both appearances.
        floating = scheme == .dark
            ? .white.opacity(18 / 255)
            : Color(red: 0.73, green: 0.83, blue: 0.90).opacity(0.22)
        // Onboarding shares the preference controls but sits on a plain background.
        expandedControl = onMapCard && scheme == .light
            ? KraxlerDesign.sectionBackground
            : KraxlerDesign.screenControlBackground
        progress = reduceTransparency ? 1 : Double(min(1, max(0, expansion)))
    }

    private func fill(toward expanded: Color) -> Color {
        if progress == 0 { return floating }
        if progress == 1 { return expanded }
        return floating.mix(with: expanded, by: progress)
    }

    var tint: Color? { progress == 1 ? nil : fill(toward: .clear) }
    var group: Color { fill(toward: KraxlerDesign.sectionBackground) }
    var control: Color { fill(toward: expandedControl) }
}

extension EnvironmentValues {
    // Surface progress follows the drag as well as the animated snap. Only
    // use the settled state for behavior like scrolling and keyboard focus.
    @Entry var cardExpansion: CGFloat?

    var cardSections: CardSectionStyle {
        CardSectionStyle(
            expansion: cardExpansion ?? (isMapCardExpanded ? 1 : 0),
            scheme: colorScheme,
            reduceTransparency: accessibilityReduceTransparency,
            onMapCard: cardExpansion != nil
        )
    }
}

// Observe the continuous drag in the fill alone. A form or picker should
// not rebuild its controls every time its background changes color.
struct CardSectionFill: View {
    @Environment(\.cardSections) private var sections
    let color: KeyPath<CardSectionStyle, Color>

    init(_ color: KeyPath<CardSectionStyle, Color>) {
        self.color = color
    }

    var body: some View { sections[keyPath: color] }
}

/// Shared by discipline tiles and climbing style chips. Animate only the
/// tapped control so the grade editors and neighboring choices stay still.
struct ClimbingChoiceButtonStyle<Outline: Shape>: ButtonStyle {
    let selected: Bool
    let shape: Outline
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KraxlerDesign.choiceFont(selected: selected))
            .foregroundStyle(selected ? KraxlerDesign.selectedChoiceLabel : Color.primary)
            .background {
                CardSectionFill(\.control)
                    .overlay { KraxlerDesign.selectedChoiceFill.opacity(selected ? 1 : 0) }
                    .clipShape(shape)
            }
            .contentShape(shape)
            .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: selected)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// Match Profile's grouped Form headers on cards that use a custom scroll view.
struct CardSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: KraxlerDesign.sectionHeadingGap) {
            CardSectionHeading(title: title)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CardSectionHeading: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.secondary)
            .textCase(nil)
            .padding(.leading, KraxlerDesign.pagePadding)
            .accessibilityAddTraits(.isHeader)
    }
}
