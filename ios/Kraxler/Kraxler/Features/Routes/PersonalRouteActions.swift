import SwiftUI

struct PersonalRouteActions: View {
    let state: PersonalRouteState
    let isUpdating: Bool
    let errorMessage: String?
    let onSave: () async -> Void
    let onTick: () async -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            GlassEffectContainer(spacing: KraxlerDesign.cardContentGap) {
                HStack(spacing: KraxlerDesign.cardContentGap) {
                    routeButton(
                        title: state.isSaved ? "Saved" : "Save",
                        symbol: state.isSaved ? "bookmark.fill" : "bookmark",
                        isActive: state.isSaved, action: onSave
                    )
                    .accessibilityIdentifier("route-save-button")
                    routeButton(
                        title: state.isTicked ? "Ticked" : "Tick",
                        symbol: state.isTicked ? "checkmark.circle.fill" : "checkmark.circle",
                        isActive: state.isTicked, action: onTick
                    )
                    .accessibilityIdentifier("route-tick-button")
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(KraxlerDesign.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("personal-route-error")
            }
        }
    }

    private func routeButton(
        title: String, symbol: String, isActive: Bool, action: @escaping () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(
            KraxlerIconButtonStyle(
                foregroundStyle: isActive ? KraxlerDesign.actionColor : .secondary, inCard: true
            )
        )
        .accessibilityLabel(title)
        .accessibilityValue(isActive ? "Selected" : "Not selected")
        .disabled(isUpdating)
    }
}
