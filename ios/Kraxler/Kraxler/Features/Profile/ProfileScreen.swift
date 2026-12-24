import SwiftUI

struct ProfileScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore
    let apiClient: APIClient
    let store: ProfileStore
    let closeCard: () -> Void

    @Environment(AuthSession.self) private var authSession
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @State private var signOutErrorMessage: String?
    @State private var editing = false
    @State private var preferences = ClimbingPreferences()

    var body: some View {
        NavigationStack {
            Form {
                ProfileIdentityHeader(
                    profile: store.value,
                    account: authSession.account,
                    loadFailed: store.loadFailed,
                    edit: { editing = true },
                    retry: { await store.load(using: apiClient) }
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                if let accountID = authSession.account?.id {
                    preferencesSection(accountID: accountID)
                }
                downloadsSection
                appearanceSection
                MapHandSection()
                accountSection
                aboutSection
            }
            .cardScrolling()
            .listSectionSpacing(.compact)
            .contentMargins(.top, KraxlerDesign.controlSpacing, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .containerBackground(.clear, for: .navigation)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                CardTitleHeader(title: "Profile", identifier: "profile", closeCard: closeCard)
            }
            .tint(KraxlerDesign.accent)
            .navigationDestination(isPresented: $editing) {
                EditProfileScreen(
                    profile: store.value,
                    account: authSession.account,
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
        .onChange(of: authSession.account?.id, initial: true) { _, accountID in
            preferences = accountID.map { ClimbingPreferences.load(for: $0) } ?? ClimbingPreferences()
        }
        .accessibilityIdentifier("profile-screen")
    }

    private func preferencesSection(accountID: String) -> some View {
        Section("Climbing") {
            NavigationLink {
                ClimbingPreferencesScreen(accountID: accountID, saved: $preferences)
            } label: {
                Label {
                    VStack(alignment: .leading) {
                        Text("Climbing preferences")
                        Text(preferences.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "mountain.2").foregroundStyle(KraxlerDesign.accent)
                }
            }
            .accessibilityIdentifier("profile-preferences")
        }
        .listRowBackground(KraxlerDesign.sectionBackground)
    }

    private var downloadsSection: some View {
        Section("Offline") {
            NavigationLink {
                DownloadedAreasScreen(
                    offlineDownloadsStore: offlineDownloadsStore
                )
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
        }
        .listRowBackground(KraxlerDesign.sectionBackground)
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
                    color: .red
                )
            }
            .accessibilityIdentifier("profile-sign-out")
        }
        .listRowBackground(KraxlerDesign.sectionBackground)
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
        .listRowBackground(KraxlerDesign.sectionBackground)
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
        .listRowBackground(KraxlerDesign.sectionBackground)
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
