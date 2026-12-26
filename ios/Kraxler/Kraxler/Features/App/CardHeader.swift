import SwiftUI

struct CardHeader<Content: View>: View {
    var alignment: VerticalAlignment = .center
    @ViewBuilder let content: Content

    var body: some View {
        GlassEffectContainer(spacing: KraxlerDesign.controlSpacing) {
            HStack(alignment: alignment, spacing: KraxlerDesign.controlSpacing) {
                content
            }
            .frame(minHeight: KraxlerDesign.controlSize)
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.controlSpacing)
    }
}

struct CardFormHeader<Action: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let action: Action

    var body: some View {
        CardHeader {
            CardBackButton()
                .frame(minWidth: KraxlerDesign.pillWidth, alignment: .leading)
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

struct CardTitleHeader: View {
    let title: LocalizedStringKey
    let identifier: String
    let closeCard: () -> Void

    var body: some View {
        CardHeader {
            Text(title)
                .font(KraxlerDesign.cardTitle)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier + "-title")
            Spacer()
            CardCloseButton(action: closeCard)
                .accessibilityIdentifier(identifier + "-close")
        }
    }
}
