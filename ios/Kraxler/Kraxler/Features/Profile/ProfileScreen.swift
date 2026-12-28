import SwiftUI

struct ProfileScreen<Downloads: View>: View {
    let isOffline: Bool
    let offlineDownloadsStore: OfflineDownloadsStore
    let apiClient: APIClient
    let store: ProfileStore
    let closeCard: () -> Void
    @ViewBuilder let downloads: () -> Downloads

    @Environment(AuthSession.self) private var authSession
    @Environment(\.mapCardBottomInset) private var bottomInset
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @State private var showingAccount = false

    var body: some View {
        NavigationStack {
            // The outer card already knows the home indicator inset. Reading
            // the moving edge here would rebuild the form on every drag frame.
            settings
                .ignoresSafeArea(.container, edges: .bottom)
                .scrollingCardHeader(centersTitle: true) {
                    CardTitleHeader(title: "Settings", identifier: "profile", closeCard: closeCard)
                }
                .navigationDestination(isPresented: $showingAccount) {
                    KraxlerAccountScreen(store: store, apiClient: apiClient, isOffline: isOffline, closeCard: closeCard)
                }
                .cardPageBackground()
                .toolbar(.hidden, for: .navigationBar)
                .tint(KraxlerDesign.accent)
        }
        .accessibilityIdentifier("profile-screen")
    }

    private var settings: some View {
        Form {
            Section {
                accountLink
                    .id("profile-identity")
                if store.loadFailed && !isOffline {
                    Button("Retry loading profile", systemImage: "arrow.clockwise") {
                        Task { await store.load(using: apiClient) }
                    }
                }
            }
            .listRowBackground(CardSectionFill(\.group))
            preferencesSection
            downloadsSection
            appearanceSection
            MapHandSection()
            aboutSection
        }
        .contentMargins(.bottom, bottomInset, for: .scrollContent)
        .contentMargins(.top, 4, for: .scrollContent)
        .cardScrolling(firstRow: "profile-identity")
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
    }

    private var accountLink: some View {
        let name = store.displayName(for: authSession)
        return Button {
            showingAccount = true
        } label: {
            ProfileIdentityHeader(name: name, image: authSession.profileIdentity.image)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 0, leading: KraxlerDesign.pagePadding,
                                 bottom: 0, trailing: KraxlerDesign.pagePadding))
        .accessibilityLabel(name)
        .accessibilityValue("Account")
        .accessibilityIdentifier("profile-account")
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
