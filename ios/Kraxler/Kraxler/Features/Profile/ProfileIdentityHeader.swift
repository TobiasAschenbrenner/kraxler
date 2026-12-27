import SwiftUI

struct ProfileIdentityHeader: View {
    @Environment(AuthSession.self) private var session
    let profile: UserProfile?
    let account: AuthenticatedAccount?
    let loadFailed: Bool
    let edit: (() -> Void)?
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 4) {
            portrait

            Text(profile?.displayName ?? session.profileIdentity.displayName ?? account?.displayName ?? "Climber")
                .font(.title2.bold())
                .accessibilityIdentifier("profile-name")

            if loadFailed {
                Button("Retry loading profile", systemImage: "arrow.clockwise") {
                    Task { await retry() }
                }
                .buttonStyle(KraxlerLinkButtonStyle())
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }

    private var portrait: some View {
        ProfilePortrait(image: session.profileIdentity.image) {
            if let edit {
                Button(action: edit) { PortraitIcon(symbol: "pencil") }
                    .accessibilityLabel("Edit profile")
                    .accessibilityIdentifier("profile-edit")
                    .disabled(profile == nil)
            }
        }
    }
}
