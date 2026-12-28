import SwiftUI

enum KraxlerDesign {
    static let accent = Color(red: 0.08, green: 0.68, blue: 0.94)
    static let warning = Color.red
    static let filterIcon = "slider.horizontal.3"
    static let cardActionFill = adaptive(light: 0x36BAFB, dark: 0x86DCFF)
    static let cardActionLabel = adaptive(light: 0x032B42, dark: 0x021F31)
    static let inactiveCardActionFill = adaptive(light: 0xDDE6EB, dark: 0x35434F)
    static let inactiveCardActionLabel = adaptive(light: 0x4F5C68, dark: 0xD2DAE2)
    static let selectedChoiceFill = adaptive(light: 0xD5F1FF, dark: 0x074568)
    static let selectedChoiceLabel = adaptive(light: 0x005E87, dark: 0x9DE6FF)

    static func choiceFont(selected: Bool) -> Font {
        .body.weight(selected ? .semibold : .medium)
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(rgb >> 16) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255,
                alpha: 1
            )
        })
    }

    static let cardBackground = cardColor(.systemBackground)
    static let sectionBackground = cardColor(.secondarySystemBackground)
    static let pagePadding: CGFloat = 20
    static let halfCardInset: CGFloat = 8
    static let cardRadius: CGFloat = 22
    static let compactRadius: CGFloat = 16
    static let controlSize: CGFloat = 48
    static let controlIcon: Font = .system(size: 24, weight: .medium)
    static let controlSpacing: CGFloat = 12
    // Keep the 48 pt touch area and the map controls at their original size.
    static let cardButtonDiameter: CGFloat = 43
    static let cardIconSize: CGFloat = 21
    static let cardPillHeight: CGFloat = 46
    static let cardActionClearance = cardPillHeight + controlSpacing * 2
    static let areaPillIconSize: CGFloat = 18
    static let pillWidth: CGFloat = 72
    static let sectionSpacing: CGFloat = 16
    // Extra space before the first item in a custom scroll view.
    // The native lists already include a row or section inset.
    static let cardContentGap: CGFloat = 8
    static let sectionHeadingGap: CGFloat = 10
    static let sectionGroupSpacing: CGFloat = 24
    static let grabberHeight = pagePadding
    static let cardTopRadius = pagePadding + controlSize / 2
    static func headerAnimation(compacting: Bool, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: compacting ? 0.19 : 0.13)
    }

    static let cardTitle: Font = .largeTitle.bold()
    static let cardSubtitle: Font = .footnote.weight(.medium)
    static let navigationTitle: Font = .title3.weight(.semibold)

    // Native sheets elevate system colors in dark mode. Keep the same palette
    // as the cards on the map while respecting appearance and contrast settings.
    private static func cardColor(_ color: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            color.resolvedColor(with: traits.modifyingTraits { $0.userInterfaceLevel = .base })
        })
    }

    static var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32)
    }

    static let actionColor = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.30, green: 0.85, blue: 1, alpha: 1)
            : UIColor(red: 0, green: 0.42, blue: 0.60, alpha: 1)
    })
}

struct KraxlerScreenBackground: View {
    var showsTopography = false

    var body: some View {
        ZStack {
            KraxlerDesign.cardBackground

            if showsTopography {
                KraxlerTopographicPattern()
            }
        }
        .ignoresSafeArea()
    }
}

struct KraxlerBrandMark: View {
    var size: CGFloat = 52

    var body: some View {
        Image("KraxlerMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size * 0.42)
            .accessibilityHidden(true)
    }
}

private struct KraxlerTopographicPattern: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            Image("TerrainContours")
                .renderingMode(.template)
                .resizable()
                .scaledToFill()
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
                .opacity(colorScheme == .dark ? 0.28 : 0.16)
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height
                )
                .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct CardHeadingFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var expandedSize: CGFloat = 30
    let compact: Bool

    func body(content: Content) -> some View {
        content.font(compact ? KraxlerDesign.navigationTitle : .system(size: expandedSize, weight: .bold))
    }
}

extension View {
    func cardHeadingFont(compact: Bool) -> some View {
        modifier(CardHeadingFont(compact: compact))
    }
}

struct KraxlerSettingsLabel: View {
    let title: String
    let systemImage: String
    var color: Color = KraxlerDesign.accent

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .frame(width: 24)
        }
    }
}

extension View {
    func kraxlerGlassSurface(cornerRadius: CGFloat = KraxlerDesign.cardRadius) -> some View {
        glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}

struct KraxlerPrimaryButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(labelColor)
            .tint(labelColor)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .background(
                backgroundColor.opacity(0.96),
                in: RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
                    .stroke(.primary.opacity(0.08), lineWidth: 0.5)
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }

    private var backgroundColor: Color {
        if !isEnabled, prominent {
            return colorScheme == .dark
                ? Color(red: 149 / 255, green: 149 / 255, blue: 158 / 255)
                : Color(red: 232 / 255, green: 232 / 255, blue: 238 / 255)
        }

        if prominent {
            return colorScheme == .dark
                ? Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
                : Color(.systemGray5)
        }

        return Color(.secondarySystemBackground)
    }

    private var labelColor: Color {
        guard isEnabled else {
            if prominent {
                return colorScheme == .dark
                    ? Color(red: 72 / 255, green: 72 / 255, blue: 79 / 255)
                    : Color(red: 133 / 255, green: 133 / 255, blue: 140 / 255)
            }

            return .secondary
        }

        return prominent ? .black : .primary
    }
}
