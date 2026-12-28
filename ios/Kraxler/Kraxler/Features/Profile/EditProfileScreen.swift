import SwiftUI

struct EditProfileScreen: View {
    @Environment(AuthSession.self) private var session
    private var account: AuthenticatedAccount? { session.account }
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
        apiClient: APIClient,
        onSave: @escaping (UserProfile) -> Void
    ) {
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

            if let errorMessage {
                Text(errorMessage).foregroundStyle(KraxlerDesign.warning).font(.subheadline)
            }
        }
        // Disabling native Form rows changes their colors during the save and pop.
        .allowsHitTesting(!isSaving)
        .accessibilityHidden(isSaving)
        .cardScrolling(firstRow: "edit-portrait")
        .listSectionSpacing(.compact)
        .contentMargins(.top, AccountPortrait.editor.topInset, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollingCardHeader {
            CardFormHeader(title: "Edit account") {
                Button("Save") { Task { await save() } }
                    .disabled(isSaving || isLoadingPhoto || draft.trimmedName.isEmpty || draft.nameTooLong)
                    .accessibilityIdentifier("profile-save")
            }
        }
        .cardBackNavigation()
        .cardPageBackground()
        .toolbar(.hidden, for: .navigationBar)
        .cardInputFocus($editingName, inactive: false)
    }

    private func save() async {
        guard !isSaving, !isLoadingPhoto, let account else { return }
        editingName = false
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let update = draft.update
            let profile = try await apiClient.updateUserProfile(update)
            guard session.account?.id == account.id else { return }
            session.profileIdentity.didSave(profile, upload: update.avatarData, accountID: account.id)
            onSave(profile)
            dismiss()
        } catch {
            errorMessage = "Couldn’t save profile. Try again."
        }
    }
}
