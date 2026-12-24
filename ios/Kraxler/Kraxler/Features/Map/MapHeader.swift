import SwiftUI

struct MapHeader: View {
    let hand: MapHand
    let scale: CompactMapScale
    let isOffline: Bool
    let profile: UserProfile?
    let showsProfile: Bool
    @Binding var filters: RouteFilters
    let onProfile: () -> Void

    @Environment(AuthSession.self) private var authSession

    var body: some View {
        VStack(alignment: hand == .left ? .trailing : .leading, spacing: 6) {
            controls
            if isOffline { offlineIndicator }
            if showsProfile && !filters.isEmpty {
                MapFilterSummary(filters: $filters)
            }
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack(alignment: .center) {
            if showsProfile && hand == .left { profileButton }
            if hand == .left { Spacer() }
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
            if hand == .right { Spacer() }
            if showsProfile && hand == .right { profileButton }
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
        }
        .buttonStyle(KraxlerIconButtonStyle(foregroundStyle: .primary))
        .accessibilityLabel("Profile")
        .accessibilityIdentifier("map-profile-button")
    }

    private var offlineIndicator: some View {
        Label("Offline", systemImage: "wifi.slash")
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassEffect(.regular.tint(Color(red: 0.19, green: 0.33, blue: 0.44).opacity(0.52)), in: .capsule)
            .allowsHitTesting(false)
            .contentShape(.accessibility, Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Offline")
            .accessibilityIdentifier("map-offline-indicator")
    }
}
