import SwiftUI

struct ProfileScreen<Downloads: View>: View {
    let isOffline: Bool
    let offlineDownloadsStore: OfflineDownloadsStore
    let apiClient: APIClient
    let store: ProfileStore
    let closeCard: () -> Void
    @ViewBuilder let downloads: () -> Downloads

    @Environment(AuthSession.self) private var authSession
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @State private var signOutErrorMessage: String?
    @State private var editing = false

    var body: some View {
        NavigationStack {
            // Keep the Form's viewport flush with the rounded edge during a
            // resize. Only the end of the scroll content needs home-indicator space.
            GeometryReader { bounds in
                settings
                    .contentMargins(.bottom, bounds.safeAreaInsets.bottom, for: .scrollContent)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .scrollingCardHeader {
                CardTitleHeader(title: "Profile", identifier: "profile", closeCard: closeCard)
            }
            .containerBackground(.clear, for: .navigation)
            .toolbar(.hidden, for: .navigationBar)
            .tint(KraxlerDesign.accent)
            .navigationDestination(isPresented: $editing) {
                EditProfileScreen(
                    profile: store.value,
                    account: authSession.account,
                    supportsAccountDeletion: store.supportsAccountDeletion,
                    apiClient: apiClient
                ) { store.value = $0 }
            }
            .alert(
                "Sign out failed",
                isPresented: Binding(
                    get: { signOutErrorMessage != nil },
                    set: { if !$0 { signOutErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(signOutErrorMessage ?? "Please try again.")
            }
        }
        .accessibilityIdentifier("profile-screen")
    }

    private var settings: some View {
        Form {
            ProfileIdentityHeader(
                profile: store.value,
                account: authSession.account,
                loadFailed: store.loadFailed,
                edit: isOffline ? nil : { editing = true },
                retry: { await store.load(using: apiClient) }
            )
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listSectionSpacing(KraxlerDesign.controlSpacing)
            .id("profile-identity")
            preferencesSection
            downloadsSection
            appearanceSection
            MapHandSection()
            accountSection
            aboutSection
        }
        .cardScrolling(firstRow: "profile-identity")
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
    }

    private var preferencesSection: some View {
        Section("Climbing") {
            NavigationLink {
                ClimbingPreferencesScreen(store: store, apiClient: apiClient, isOffline: isOffline)
            } label: {
                Label {
                    VStack(alignment: .leading) {
                        Text("Climbing preferences")
                        Text(store.preferences.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "mountain.2").foregroundStyle(KraxlerDesign.accent)
                }
            }
            .accessibilityIdentifier("profile-preferences")
        }
        .listRowBackground(CardSectionFill(\.group))
    }

    private var downloadsSection: some View {
        @Bindable var downloadsStore = offlineDownloadsStore
        return Section("Offline") {
            NavigationLink {
                downloads()
            } label: {
                HStack {
                    KraxlerSettingsLabel(
                        title: "Downloaded areas",
                        systemImage: "icloud.and.arrow.down"
                    )

                    Spacer()

                    Text(offlineDownloadsStore.downloadedAreaCount.formatted())
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("profile-downloads")

            Toggle(isOn: $downloadsStore.allowsMobileDownloads) {
                KraxlerSettingsLabel(title: "Mobile downloads", systemImage: "antenna.radiowaves.left.and.right")
            }
            .accessibilityIdentifier("profile-mobile-downloads")
        }
        .listRowBackground(CardSectionFill(\.group))
    }

    private var accountSection: some View {
        Section("Account") {
            Button(role: .destructive) {
                do {
                    try authSession.signOut()
                } catch {
                    signOutErrorMessage = error.localizedDescription
                }
            } label: {
                KraxlerSettingsLabel(
                    title: "Sign out",
                    systemImage: "rectangle.portrait.and.arrow.right",
                    color: KraxlerDesign.warning
                )
            }
            .accessibilityIdentifier("profile-sign-out")
        }
        .listRowBackground(CardSectionFill(\.group))
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            VStack(alignment: .leading, spacing: 12) {
                KraxlerSettingsLabel(
                    title: "Color scheme",
                    systemImage: "circle.lefthalf.filled"
                )

                Picker("Appearance", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.displayName).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("appearance-picker")
            }
            .padding(.vertical, 8)
        }
        .listRowBackground(CardSectionFill(\.group))
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent {
                Text(versionText)
            } label: {
                KraxlerSettingsLabel(
                    title: "Version",
                    systemImage: "info.circle.fill"
                )
            }
            .accessibilityIdentifier("profile-version")
        }
        .listRowBackground(CardSectionFill(\.group))
    }

    private var versionText: String {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String
        let build = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String

        return switch (version, build) {
        case let (.some(version), .some(build)):
            "\(version) (\(build))"
        case let (.some(version), .none):
            version
        case let (.none, .some(build)):
            build
        case (.none, .none):
            "Unknown"
        }
    }
}
