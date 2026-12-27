import SwiftUI

/// The profile has the same lifetime as the signed-in account, including the handoff to the map.
struct OnboardingFlow<Home: View>: View {
    let account: AuthenticatedAccount
    let apiClient: APIClient
    @ViewBuilder let home: (ProfileStore) -> Home
    @Environment(AuthSession.self) private var session
    @State private var store: ProfileStore

    init(account: AuthenticatedAccount, apiClient: APIClient, @ViewBuilder home: @escaping (ProfileStore) -> Home) {
        self.account = account
        self.apiClient = apiClient
        self.home = home
        _store = State(initialValue: ProfileStore(accountID: account.id))
    }

    var body: some View {
        if session.needsOnboarding {
            OnboardingScreen(account: account, apiClient: apiClient, store: store)
        } else {
            home(store)
        }
    }
}

private struct OnboardingScreen: View {
    let account: AuthenticatedAccount
    let apiClient: APIClient
    let store: ProfileStore
    @Environment(AuthSession.self) private var session
    @State private var draft: ProfileDraft
    @State private var preferences = ClimbingPreferences()
    @State private var choosingStyles = false
    @State private var loadingPhoto = false
    @State private var saving = false
    @State private var error: String?
    @FocusState private var editingName: Bool

    init(account: AuthenticatedAccount, apiClient: APIClient, store: ProfileStore) {
        self.account = account
        self.apiClient = apiClient
        self.store = store
        _draft = State(initialValue: ProfileDraft(account: account))
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                navigation
                ScrollView {
                    if choosingStyles {
                        ClimbingPreferenceFields(draft: $preferences) {
                            title("What do you climb?")
                        }
                    } else {
                        profileFields
                    }
                }
                .id(choosingStyles)
                .contentMargins(.horizontal, KraxlerDesign.pagePadding, for: .scrollContent)
                .contentMargins(.top, geometry.size.height < 760 ? 32 : 54, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                .disabled(saving)
                footer
            }
        }
        .background { KraxlerScreenBackground(showsTopography: true) }
        .tint(KraxlerDesign.accent)
        .cardBackNavigation(enabled: choosingStyles) {
            error = nil
            choosingStyles = false
        }
    }

    private var navigation: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { index in
                    Capsule()
                        .fill(index == (choosingStyles ? 1 : 0) ? KraxlerDesign.actionColor : Color(.systemGray3))
                        .frame(width: 32, height: 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(choosingStyles ? "Step 2 of 2" : "Step 1 of 2")
            if choosingStyles {
                CardBackButton().frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Skip") { finish(.skipped) }
                .buttonStyle(KraxlerPillButtonStyle())
                .disabled(saving)
                .accessibilityIdentifier("onboarding-skip")
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(KraxlerDesign.cardTitle)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileFields: some View {
        VStack(spacing: 0) {
            title("Your profile")
                .padding(.bottom, KraxlerDesign.sectionGroupSpacing)
            ProfilePhotoEditor(draft: $draft, isLoadingPhoto: $loadingPhoto, errorMessage: $error)
                .padding(.bottom, 4)
            CardSection(title: "Name") {
                authenticationField {
                    TextField("Your name", text: $draft.displayName)
                        .textContentType(.name)
                        .focused($editingName)
                        .submitLabel(.next)
                        .onSubmit(advance)
                        .accessibilityIdentifier("onboarding-name")
                }
                .dismissKeyboardOnOutsideTap(when: editingName)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: KraxlerDesign.controlSpacing) {
            if let message = draft.nameTooLong && !choosingStyles ? "Use up to 80 characters." : error {
                Text(message).foregroundStyle(KraxlerDesign.warning).font(.subheadline)
            }
            Button(action: advance) {
                if saving || loadingPhoto {
                    ProgressView()
                } else {
                    Text(choosingStyles ? "Get started" : "Continue")
                }
            }
            .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
            .disabled(saving || loadingPhoto || draft.nameTooLong)
            .accessibilityIdentifier("onboarding-continue")
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.vertical, KraxlerDesign.controlSpacing)
    }

    private func advance() {
        guard !saving, !loadingPhoto, !draft.nameTooLong else { return }
        if choosingStyles {
            finish(.completed)
            return
        }
        editingName = false
        error = nil
        let update = draft.update
        let current = ProfileDraft(profile: store.value, account: account).update
        guard update != current else {
            choosingStyles = true
            return
        }
        saving = true
        Task {
            defer { saving = false }
            do {
                let profile = try await apiClient.updateUserProfile(update)
                guard session.account?.id == account.id else { return }
                store.value = profile
                draft = ProfileDraft(profile: profile, account: account)
                choosingStyles = true
            } catch {
                self.error = "Couldn’t save profile. Try again."
            }
        }
    }

    private func finish(_ outcome: ProfilePreferences.Outcome) {
        guard !saving, session.account?.id == account.id else { return }
        do {
            try store.save(outcome == .skipped ? ClimbingPreferences() : preferences, onboarding: outcome)
            session.finishOnboarding(for: account.id)
        } catch {
            self.error = "Couldn’t save preferences. Try again."
        }
    }
}
