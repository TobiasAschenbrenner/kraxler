import SwiftUI

// Each destination describes the whole pair, including missing buttons. Keeping
// a single pair outside NavigationStack lets titles slide without moving the glass.
nonisolated struct CardNavigationControls: PreferenceKey {
    let back: CardBackAction?
    var backID: String?
    let backLabel: LocalizedStringKey
    var close: CardCloseButton?
    let appeared: ContinuousClock.Instant
    var backPhase = CardBackPhase.idle

    static var defaultValue: Self? { nil }

    @MainActor
    static func root(for card: MapCard, dismiss: @escaping () -> Void) -> Self {
        if card == .filters {
            return Self(back: .custom(dismiss), backID: "Back", backLabel: "Back",
                        close: nil, appeared: .now)
        }
        let close = CardCloseButton(identifier: card.identifier + "-close", action: dismiss)
        return Self(back: nil, backID: nil, backLabel: "Back", close: close, appeared: .now)
    }

    static func reduce(value: inout Self?, nextValue: () -> Self?) {
        // Both headers publish until the slide finishes, in tree order.
        // On push, pop and cancellation the newly visible page owns both slots.
        guard let next = nextValue() else { return }
        guard let current = value else { value = next; return }
        if current.backPhase == .cancelling { return }
        if next.backPhase == .cancelling { value = next; return }
        var visible = current.appeared > next.appeared ? current : next
        if current.backPhase == .dragging || next.backPhase == .dragging {
            visible.backPhase = .dragging
            if current.backID == nil || next.backID == nil { visible.backID = nil }
            if current.close == nil || next.close == nil { visible.close = nil }
        }
        value = visible
    }
}

struct CardNavigationOverlay: View {
    let controls: CardNavigationControls?

    var body: some View {
        // Keep each glass button in its own fixed slot, including when a
        // form action replaces Close on only one side of the transition.
        HStack(spacing: 0) {
            ZStack {
                if let controls, let id = controls.backID {
                    CardBackButton()
                        .environment(\.cardBackAction, controls.back)
                        .accessibilityLabel(controls.backLabel)
                        .accessibilityIdentifier(id)
                        .transition(.identity)
                }
            }
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            Spacer(minLength: 0)
            ZStack { controls?.close.transition(.identity) }
                .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
        }
        .accessibilityElement(children: .contain)
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, KraxlerDesign.grabberHeight)
    }
}

struct CardHeader<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var backID: String?
    var backLabel: LocalizedStringKey = "Back"
    var backWidth = KraxlerDesign.controlSize
    var close: CardCloseButton?
    @ViewBuilder let content: Content
    @Environment(\.cardBackAction) private var back
    @State private var appeared: ContinuousClock.Instant?

    var body: some View {
        GlassEffectContainer(spacing: KraxlerDesign.controlSpacing) {
            HStack(alignment: alignment, spacing: KraxlerDesign.controlSpacing) {
                if backID != nil { Color.clear.frame(width: backWidth, height: KraxlerDesign.controlSize) }
                content
                if close != nil { Color.clear.frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize) }
            }
            .frame(minHeight: KraxlerDesign.controlSize)
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.controlSpacing)
        // The stack keeps hidden pages alive and continues to collect their preferences.
        .onAppear { appeared = .now }
        .onDisappear { appeared = nil }
        .preference(key: CardNavigationControls.self, value: appeared.map {
            CardNavigationControls(back: back, backID: backID, backLabel: backLabel, close: close, appeared: $0)
        })
    }
}

struct CardFormHeader<Action: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let action: Action

    var body: some View {
        CardHeader(backID: "Back", backWidth: KraxlerDesign.pillWidth) {
            Text(title)
                .font(KraxlerDesign.navigationTitle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            action
                .buttonStyle(KraxlerPillButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct CardDetailHeader: View {
    let title: LocalizedStringKey
    var backID = "Back"
    let close: CardCloseButton

    var body: some View {
        CardHeader(backID: backID, close: close) {
            Text(title)
                .font(KraxlerDesign.navigationTitle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

// Keep the two font sizes independent. The large label follows the list
// while the compact label rises a few points into its fixed slot.
extension AnyTransition {
    static func compactTitle(reduceMotion: Bool) -> AnyTransition {
        // Inherit the bar's timing in both directions, including on reversal.
        reduceMotion ? .identity : .opacity.combined(with: .offset(y: 7))
    }
}

// Apply the same scroll displacement to the large title and any accessory
// beneath it. Accessories revealed beneath a centered title stay at rest.
struct CardTitleLift: ViewModifier {
    var followsTitle = true
    @Environment(\.cardTitlePosition) private var position
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.offset(y: reduceMotion || !followsTitle ? 0 : -position.lift)
    }
}

struct CardTitleHeader: View {
    let title: LocalizedStringKey
    let identifier: String
    let closeCard: () -> Void
    @Environment(\.cardTitlePosition) private var position
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CardHeader(close: CardCloseButton(identifier: identifier + "-close", action: closeCard)) {
            ZStack {
                if position.compact {
                    heading(compact: true)
                        .frame(maxWidth: .infinity, alignment: position.centersTitle ? .center : .leading)
                        .padding(.leading, position.centersTitle ? KraxlerDesign.controlSize + KraxlerDesign.controlSpacing : 0)
                        .transition(.compactTitle(reduceMotion: reduceMotion))
                } else {
                    heading(compact: false)
                        .modifier(CardTitleLift())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
            }
        }
    }

    private func heading(compact: Bool) -> some View {
        Text(title)
            .cardHeadingFont(compact: compact)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier + "-title")
    }
}
