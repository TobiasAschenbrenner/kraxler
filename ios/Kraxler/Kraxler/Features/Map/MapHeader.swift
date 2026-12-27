import SwiftUI

struct MapHeader: View {
    let hand: MapHand
    let scale: CompactMapScale
    let isOffline: Bool
    let profile: UserProfile?
    let showsProfile: Bool
    let profileOpacity: Double
    let onProfile: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(AuthSession.self) private var authSession

    var body: some View {
        VStack(alignment: hand == .left ? .trailing : .leading, spacing: 6) {
            controls
            if isOffline { offlineIndicator }
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack(alignment: .center) {
            if hand == .left {
                profileButton
                Spacer()
            }
            VStack(alignment: hand == .left ? .trailing : .leading, spacing: 10) {
                HStack(spacing: 9) {
                    Text("Kraxler")
                        .font(.system(.title, design: .rounded, weight: .bold))
                    KraxlerBrandMark(size: 38)
                }
                CompactMapScaleView(scale: scale)
                    .accessibilityIdentifier("map-scale")
            }
            .allowsHitTesting(false)
            if hand == .right {
                Spacer()
                profileButton
            }
        }
        .padding(.top, 8)
    }

    private var profileButton: some View {
        let providerURL = authSession.account?.photoURL
        let photoURL = profile == nil ? providerURL : profile?.photoURL(providerURL: providerURL)
        let remote = profile?.avatarBase64 == nil && photoURL?.scheme == "https" ? photoURL : nil
        // Keep the image request alive across card changes. The button itself
        // must leave the hierarchy while Profile or a full card is open.
        return RemoteProfileImage(url: remote) { image in
            if showsProfile {
                Button(action: onProfile) {
                    MapProfilePhoto(profile: profile, image: image)
                        .equatable()
                        .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
                        .background { Color.clear.glassEffect(.regular.interactive(), in: .circle) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .opacity(profileOpacity)
                .allowsHitTesting(profileOpacity > 0)
                .accessibilityHidden(profileOpacity == 0)
                .accessibilityLabel("Profile")
                .accessibilityIdentifier("map-profile-button")
            }
        }
    }

    private var offlineIndicator: some View {
        let tint = colorScheme == .dark
            ? Color(red: 0.23, green: 0.39, blue: 0.51)
            : Color(red: 0.78, green: 0.90, blue: 0.97)
        return Label("Offline", systemImage: "wifi.slash")
            .font(.caption.bold())
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassEffect(.regular.tint(tint.opacity(0.52)), in: .capsule)
            .allowsHitTesting(false)
            .contentShape(.accessibility, Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Offline")
            .accessibilityIdentifier("map-offline-indicator")
    }
}

// The header follows every drag sample. Only decode the avatar when its inputs change.
private struct MapProfilePhoto: View, Equatable {
    let profile: UserProfile?
    let image: Image?

    var body: some View {
        let size = KraxlerDesign.controlSize - 6
        if let image {
            image.resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            ProfileAvatar(data: profile?.avatarData, size: size)
        }
    }
}
