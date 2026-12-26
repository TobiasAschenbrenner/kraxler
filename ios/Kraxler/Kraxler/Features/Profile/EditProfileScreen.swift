import ImageIO
import PhotosUI
import SwiftUI

struct EditProfileScreen: View {
    @Environment(AuthSession.self) private var session
    private var account: AuthenticatedAccount? { session.account }
    let apiClient: APIClient
    let onSave: (UserProfile) -> Void

    @Environment(\.cardSections) private var sections
    @Environment(\.dismiss) private var dismiss
    @State private var displayName: String
    @State private var avatarData: Data?
    @State private var avatarURL: URL?
    @State private var usesDefaultAvatar: Bool
    @State private var selectedPhoto: PhotosPickerItem?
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
        _displayName = State(initialValue: profile?.displayName ?? account?.displayName ?? "")
        _avatarData = State(initialValue: profile?.avatarData)
        _avatarURL = State(initialValue: profile?.avatarURL)
        _usesDefaultAvatar = State(initialValue: profile?.usesDefaultAvatar ?? false)
    }

    @State private var choosingPhoto = false
    @FocusState private var editingName: Bool
    @Environment(\.mapCardActions) private var cardActions

    var body: some View {
        Form {
            ProfilePortrait(
                data: avatarData, photoURL: usesDefaultAvatar ? nil : avatarURL ?? account?.photoURL
            ) {
                photoMenu
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listSectionSpacing(KraxlerDesign.controlSpacing)
            .id("edit-portrait")

            Section("Name") {
                TextField("Name", text: $displayName)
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
                    .disabled(isSaving || isLoadingPhoto || trimmedName.isEmpty || trimmedName.count > 80)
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
        .photosPicker(isPresented: $choosingPhoto, selection: $selectedPhoto, matching: .images)
        .task(id: selectedPhoto) { await loadPhoto() }
        .onChange(of: editingName) { if editingName { cardActions?.expand() } }
    }

    private var photoMenu: some View {
        CardMenu(
            anchor: .camera, name: "Change photo", identifier: "profile-change-photo",
            actions: photoActions, symbol: "camera"
        )
        .disabled(isSaving || isLoadingPhoto)
    }

    private var photoActions: [UIAction] {
        let choose = UIAction(title: "Choose photo", image: UIImage(systemName: "photo")) { _ in
            choosingPhoto = true
        }
        guard avatarData != nil || (!usesDefaultAvatar && (avatarURL != nil || account?.photoURL != nil))
        else { return [choose] }
        let remove = UIAction(title: "Remove photo", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
            avatarData = nil
            avatarURL = nil
            usesDefaultAvatar = true
            selectedPhoto = nil
        }
        return [choose, remove]
    }

    private var trimmedName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let profile = try await apiClient.updateUserProfile(UserProfile(
                displayName: trimmedName,
                avatarBase64: avatarData?.base64EncodedString(),
                usesDefaultAvatar: usesDefaultAvatar
            ))
            onSave(profile)
            dismiss()
        } catch {
            errorMessage = "Couldn’t save profile. Try again."
        }
    }

    private func loadPhoto() async {
        guard let selectedPhoto else { return }
        isLoadingPhoto = true
        errorMessage = nil
        defer { isLoadingPhoto = false }
        do {
            guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
                  !Task.isCancelled,
                  let resized = ProfilePhoto.jpegThumbnail(from: data)
            else {
                if !Task.isCancelled { errorMessage = "Choose another photo." }
                return
            }
            avatarData = resized
            usesDefaultAvatar = false
        } catch {
            if !Task.isCancelled { errorMessage = "Couldn’t load photo." }
        }
    }
}

enum ProfilePhoto {
    static func jpegThumbnail(from data: Data) -> Data? {
        guard data.count <= 20_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 256,
              ] as CFDictionary)
        else { return nil }

        let image = UIImage(cgImage: thumbnail)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format)
        let square = renderer.image { context in
            UIColor.systemBackground.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            let scale = max(256 / image.size.width, 256 / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (256 - size.width) / 2, y: (256 - size.height) / 2,
                                 width: size.width, height: size.height))
        }
        for quality in [0.85, 0.65, 0.45, 0.25] {
            if let jpeg = square.jpegData(compressionQuality: quality), jpeg.count <= 49_152 {
                return jpeg
            }
        }
        return nil
    }
}
