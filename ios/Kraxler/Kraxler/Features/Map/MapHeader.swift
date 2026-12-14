import SwiftUI

struct MapHeader: View {
    let scale: CompactMapScale
    let isOffline: Bool
    let profile: UserProfile?
    let showsProfile: Bool
    @Binding var filters: RouteFilters
    let onProfile: () -> Void

    @Environment(AuthSession.self) private var authSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            controls
            if showsProfile && !filters.isEmpty {
                MapFilterSummary(filters: $filters)
            }
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    Text("Kraxler")
                        .font(.system(.title, design: .rounded, weight: .bold))
                    KraxlerBrandMark(size: 38)
                }
                CompactMapScaleView(scale: scale)
                    .accessibilityIdentifier("map-scale")
                if isOffline {
                    offlineIndicator
                }
            }
            .padding(.top, 8)
            .allowsHitTesting(false)

            Spacer()

            if showsProfile {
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
        }
    }

    private var offlineIndicator: some View {
        Label("Offline", systemImage: "wifi.slash")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .glassEffect(.regular, in: .capsule)
            .contentShape(.accessibility, Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Offline")
            .accessibilityIdentifier("map-offline-indicator")
    }
}
