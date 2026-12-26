import SwiftUI

struct CardHeader<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GlassEffectContainer(spacing: KraxlerDesign.controlSpacing) {
            HStack(spacing: KraxlerDesign.controlSpacing) {
                content
            }
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }
}

struct CardFormHeader<Action: View>: View {
    let title: LocalizedStringKey
    var onBack: (() -> Void)?
    @ViewBuilder let action: Action

    var body: some View {
        CardHeader {
            CardBackButton(action: onBack)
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
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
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
        .padding(.top, KraxlerDesign.grabberHeight)
        .padding(.bottom, KraxlerDesign.controlSpacing)
    }
}
