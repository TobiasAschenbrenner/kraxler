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
    @Environment(\.mapCardActions) private var cardActions

    var body: some View {
        Form {
            ProfilePhotoEditor(draft: $draft, isLoadingPhoto: $isLoadingPhoto, errorMessage: $errorMessage)
            .disabled(isSaving)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listSectionSpacing(KraxlerDesign.controlSpacing)
            .id("edit-portrait")

            Section("Name") {
                TextField("Name", text: $draft.displayName)
                    .textContentType(.name)
                    .focused($editingName)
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
                    .disabled(isSaving || isLoadingPhoto)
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
                Section {
                    Button("Delete account", role: .destructive) {
                        editingName = false
                        session.showDeletion = true
                    }
                    .disabled(isSaving || isLoadingPhoto)
                    .accessibilityIdentifier("profile-delete-account")
                }
                .listRowBackground(sections.group)
            }

            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.subheadline)
            }
        }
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
        .onChange(of: editingName) { if editingName { cardActions?.expand() } }
    }

    private func save() async {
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
