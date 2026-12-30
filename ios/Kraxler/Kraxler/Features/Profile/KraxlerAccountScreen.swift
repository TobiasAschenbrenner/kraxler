import SwiftUI

struct KraxlerAccountScreen: View {
    let store: ProfileStore
    let apiClient: APIClient
    let isOffline: Bool
    let closeCard: () -> Void

    @Environment(AuthSession.self) private var session
    @Environment(\.cardSections) private var sections
    @State private var signOutErrorMessage: String?

    var body: some View {
        Form {
            identity
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .id("account-identity")

            if !isOffline { accountActions }

            Section {
                Button(role: .destructive) {
                    do {
                        try session.signOut()
                    } catch {
                        signOutErrorMessage = error.localizedDescription
                    }
                } label: {
                    KraxlerSettingsLabel(title: "Sign Out", systemImage: "rectangle.portrait.and.arrow.right",
                                         color: KraxlerDesign.warning)
                        .foregroundStyle(KraxlerDesign.warning)
                }
                .accessibilityIdentifier("profile-sign-out")
            }
            .listRowBackground(sections.group)

            if !isOffline && store.supportsAccountDeletion {
                Section {
                    Button(role: .destructive) {
                        session.showDeletion = true
                    } label: {
                        KraxlerSettingsLabel(title: "Delete Account", systemImage: "trash", color: KraxlerDesign.warning)
                            .foregroundStyle(KraxlerDesign.warning)
                    }
                    .accessibilityIdentifier("profile-delete-account")
                }
                .listRowBackground(sections.group)
            }
        }
        .cardScrolling(firstRow: "account-identity")
        .listSectionSpacing(KraxlerDesign.sectionGroupSpacing)
        .contentMargins(.top, AccountPortrait.account.topInset, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollingCardHeader {
            CardDetailHeader(title: "Account",
                             close: CardCloseButton(identifier: "account-close", action: closeCard))
        }
        .cardBackNavigation()
        .cardPageBackground()
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            if session.emailUpdated {
                Label("Email updated", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .glassEffect(in: .capsule)
                    .padding(.bottom)
                    .accessibilityIdentifier("profile-email-updated")
                    .task {
                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                        session.clearEmailFeedback()
                    }
            }
        }
        // The navigation destination hosts its own accessibility tree.
        .accessibilityHidden(session.showDeletion)
        .alert(
            "Sign Out Failed",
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

    private var identity: some View {
        VStack(spacing: 4) {
            ProfilePortrait(image: session.profileIdentity.image, layout: .account) { EmptyView() }
            Text(store.displayName(for: session))
                .font(.title.bold())
                .accessibilityIdentifier("profile-name")
            if let email = session.account?.email {
                Text(email)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("profile-email")
            }
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, KraxlerDesign.cardContentGap)
    }

    private var accountActions: some View {
        Section {
            NavigationLink {
                EditProfileScreen(profile: store.value, account: session.account, apiClient: apiClient) {
                    store.value = $0
                }
            } label: {
                KraxlerSettingsLabel(title: "Edit Profile", systemImage: "pencil")
            }
            .disabled(store.value == nil)
            .accessibilityIdentifier("profile-edit")

            if let account = session.account, account.provider == .password, let email = account.email {
                NavigationLink {
                    ChangeEmailScreen(current: email, closeCard: closeCard)
                } label: {
                    KraxlerSettingsLabel(title: "Change Email", systemImage: "envelope")
                }
                .accessibilityIdentifier("profile-change-email")
            }
        }
        .listRowBackground(sections.group)
    }
}
