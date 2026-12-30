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
        Group {
            if session.needsOnboarding {
                OnboardingScreen(account: account, apiClient: apiClient, store: store)
            } else {
                home(store)
            }
        }
        .task(id: store.value) {
            await session.profileIdentity.load(profile: store.value, account: account)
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
    @State private var profileSave: OnboardingProfileSave
    @State private var finishing = false
    @State private var error: String?
    @FocusState private var editingName: Bool

    init(account: AuthenticatedAccount, apiClient: APIClient, store: ProfileStore) {
        self.account = account
        self.apiClient = apiClient
        self.store = store
        let initial = ProfileDraft(profile: store.value, account: account)
        _draft = State(initialValue: initial)
        _profileSave = State(initialValue: OnboardingProfileSave(initial: initial.update))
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
                .disabled(finishing)
                footer
            }
        }
        .background { KraxlerScreenBackground(showsTopography: true) }
        .tint(KraxlerDesign.accent)
        .cardBackNavigation(enabled: choosingStyles, local: true) {
            guard !finishing else { return }
            error = nil
            choosingStyles = false
        }
        .onDisappear { profileSave.cancel() }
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
                CardBackButton()
                    .disabled(finishing)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Skip") { finish(.skipped) }
                .buttonStyle(KraxlerPillButtonStyle())
                .disabled(finishing)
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
            title("Your Profile")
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
            if choosingStyles && profileSave.failed {
                Text("Couldn’t save profile. Try again.").foregroundStyle(KraxlerDesign.warning).font(.subheadline)
            } else if let message = draft.nameTooLong && !choosingStyles ? "Use up to 80 characters." : error {
                Text(message).foregroundStyle(KraxlerDesign.warning).font(.subheadline)
            }
            Button(action: advance) {
                if finishing {
                    ProgressView()
                } else {
                    Text(choosingStyles ? "Get Started" : "Continue")
                }
            }
            .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
            .disabled(finishing || loadingPhoto || draft.nameTooLong)
            .accessibilityIdentifier("onboarding-continue")
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.vertical, KraxlerDesign.controlSpacing)
    }

    private func advance() {
        guard !finishing, !loadingPhoto, !draft.nameTooLong else { return }
        if choosingStyles {
            finish(.completed)
            return
        }
        editingName = false
        error = nil
        choosingStyles = true
        submitProfile()
    }

    private func submitProfile() {
        profileSave.submit(draft.update) { [session, account, apiClient, store] update in
            guard session.account?.id == account.id else { throw CancellationError() }
            let profile = try await apiClient.updateUserProfile(update)
            try Task.checkCancellation()
            guard session.account?.id == account.id else { throw CancellationError() }
            session.profileIdentity.didSave(profile, upload: update.avatarData, accountID: account.id)
            store.value = profile
        }
    }

    private func finish(_ outcome: ProfilePreferences.Outcome) {
        guard !finishing, session.account?.id == account.id else { return }
        error = nil
        finishing = true
        if choosingStyles && profileSave.failed { submitProfile() }
        Task {
            defer { finishing = false }
            let saved = await profileSave.waitForSave()
            // Skip on the profile step can discard a failed edit. Step two keeps it.
            guard (saved || !choosingStyles), session.account?.id == account.id else { return }
            do {
                try store.save(outcome == .skipped ? ClimbingPreferences() : preferences, onboarding: outcome)
                session.finishOnboarding(for: account.id)
            } catch {
                self.error = "Couldn’t save preferences. Try again."
            }
        }
    }
}
