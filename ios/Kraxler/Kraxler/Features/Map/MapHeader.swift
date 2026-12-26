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
                if showsProfile { profileButton }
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
                if showsProfile { profileButton }
            }
        }
        .padding(.top, 8)
    }

    private var profileButton: some View {
        Button(action: onProfile) {
            ProfileAvatar(
                data: profile?.avatarData,
                photoURL: profile?.photoURL(providerURL: authSession.account?.photoURL)
                    ?? (profile == nil ? authSession.account?.photoURL : nil),
                size: KraxlerDesign.controlSize - 6
            )
            .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
            // Keep the photo outside the glass highlight as the map is revealed.
            .background { Color.clear.glassEffect(.regular.interactive(), in: .circle) }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
        .opacity(profileOpacity)
        .allowsHitTesting(profileOpacity > 0)
        .accessibilityHidden(profileOpacity == 0)
        .accessibilityLabel("Profile")
        .accessibilityIdentifier("map-profile-button")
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
