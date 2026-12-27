import SwiftUI

struct EditProfileScreen: View {
    @Environment(AuthSession.self) private var session
    private var account: AuthenticatedAccount? { session.account }
    let supportsAccountDeletion: Bool
    let apiClient: APIClient
    let onSave: (UserProfile) -> Void

    @Environment(\.cardSections) private var sections
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProfileDraft
    @State private var isSaving = false
    @State private var isLoadingPhoto = false
    @State private var errorMessage: String?

    init(
        profile: UserProfile?,
        account: AuthenticatedAccount?,
        supportsAccountDeletion: Bool,
        apiClient: APIClient,
        onSave: @escaping (UserProfile) -> Void
    ) {
        self.supportsAccountDeletion = supportsAccountDeletion
        self.apiClient = apiClient
        self.onSave = onSave
        _draft = State(initialValue: ProfileDraft(profile: profile, account: account))
    }

    @FocusState private var editingName: Bool

    var body: some View {
        Form {
            ProfilePhotoEditor(draft: $draft, isLoadingPhoto: $isLoadingPhoto, errorMessage: $errorMessage)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listSectionSpacing(KraxlerDesign.controlSpacing)
            .id("edit-portrait")

            Section("Name") {
                TextField("Name", text: $draft.displayName)
                    .textContentType(.name)
                    .focused($editingName)
                    .dismissKeyboardOnOutsideTap(when: editingName)
                    .accessibilityIdentifier("profile-name-field")
            }
            .listRowBackground(sections.group)

            Section("Email") {
                if let account, account.provider == .password, let email = account.email {
                    NavigationLink {
                        ChangeEmailScreen(current: email)
                    } label: {
                        Text(email)
                            .foregroundStyle(.primary)
                            .accessibilityIdentifier("profile-email")
                    }
                    .disabled(isLoadingPhoto)
                    .accessibilityLabel("Change email")
                    .accessibilityValue(email)
                    .accessibilityIdentifier("profile-change-email")
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(account?.email ?? "Not available")
                            .accessibilityIdentifier("profile-email")
                        if let provider = account?.provider, provider != .password {
                            Text(provider == .apple ? "Managed by Apple" : "Managed by Google")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listRowBackground(sections.group)

            if supportsAccountDeletion {
                Section("Account") {
                    Button(role: .destructive) {
                        editingName = false
                        session.showDeletion = true
                    } label: {
                        KraxlerSettingsLabel(title: "Delete account", systemImage: "trash", color: KraxlerDesign.warning)
                            .foregroundStyle(KraxlerDesign.warning)
                    }
                    .disabled(isLoadingPhoto)
                    .accessibilityIdentifier("profile-delete-account")
                }
                .listRowBackground(sections.group)
            }

            if let errorMessage {
                Text(errorMessage).foregroundStyle(KraxlerDesign.warning).font(.subheadline)
            }
        }
        // Disabling native Form rows changes their colors during the save and pop.
        .allowsHitTesting(!isSaving)
        .accessibilityHidden(isSaving)
        .cardScrolling(firstRow: "edit-portrait")
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollingCardHeader {
            CardFormHeader(title: "Edit Profile") {
                Button("Save") { Task { await save() } }
                    .disabled(isSaving || isLoadingPhoto || draft.trimmedName.isEmpty || draft.nameTooLong)
                    .accessibilityIdentifier("profile-save")
            }
        }
        .cardBackNavigation()
        .containerBackground(.clear, for: .navigation)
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
        .accessibilityHidden(session.showDeletion)
        .cardInputFocus($editingName, inactive: false)
    }

    private func save() async {
        guard !isSaving, !isLoadingPhoto else { return }
        editingName = false
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let profile = try await apiClient.updateUserProfile(draft.update)
            onSave(profile)
            dismiss()
        } catch {
            errorMessage = "Couldn’t save profile. Try again."
        }
    }
}
