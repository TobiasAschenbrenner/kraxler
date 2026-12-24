import SwiftUI

struct ProfileIdentityHeader: View {
    let profile: UserProfile?
    let account: AuthenticatedAccount?
    let loadFailed: Bool
    let edit: () -> Void
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 4) {
            portrait
                .padding(.bottom, 4)

            Text(profile?.displayName ?? account?.displayName ?? "Climber")
                .font(.title2.bold())
                .accessibilityIdentifier("profile-name")

            if loadFailed {
                Button("Retry loading profile", systemImage: "arrow.clockwise") {
                    Task { await retry() }
                }
                .buttonStyle(.borderless)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }

    private var portrait: some View {
        ProfilePortrait(data: profile?.avatarData, photoURL: photoURL) {
            Button(action: edit) { PortraitIcon(symbol: "pencil") }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit profile")
                .accessibilityIdentifier("profile-edit")
                .disabled(profile == nil)
        }
    }

    private var photoURL: URL? {
        guard let profile else { return account?.photoURL }
        return profile.photoURL(providerURL: account?.photoURL)
    }
}
