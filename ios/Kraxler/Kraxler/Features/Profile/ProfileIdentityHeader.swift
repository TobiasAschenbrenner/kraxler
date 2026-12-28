import SwiftUI

extension ProfileStore {
    func displayName(for session: AuthSession) -> String {
        value?.displayName ?? session.profileIdentity.displayName ?? session.account?.displayName ?? "Climber"
    }
}

struct ProfileIdentityHeader: View {
    let name: String
    let image: Image?

    var body: some View {
        HStack(spacing: KraxlerDesign.controlSpacing) {
            ProfileAvatar(image: image, size: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(KraxlerDesign.navigationTitle).foregroundStyle(.primary)
                Text("Account").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }
}
