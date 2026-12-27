import ImageIO
import PhotosUI
import SwiftUI

struct ProfileDraft {
    var displayName: String
    // Only the newly picked, resized image belongs in the upload.
    var avatarData: Data?
    let hasSavedPhoto: Bool
    var usesDefaultAvatar: Bool

    init(profile: UserProfile? = nil, account: AuthenticatedAccount?) {
        displayName = profile?.displayName ?? account?.displayName ?? ""
        hasSavedPhoto = profile?.avatarBase64 != nil || profile?.avatarURL != nil || account?.photoURL != nil
        usesDefaultAvatar = profile?.usesDefaultAvatar ?? false
    }

    var trimmedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }
    var nameTooLong: Bool { trimmedName.utf16.count > 80 }

    var update: UserProfile {
        UserProfile(
            displayName: trimmedName.isEmpty ? "Climber" : trimmedName,
            avatarBase64: avatarData?.base64EncodedString(),
            usesDefaultAvatar: usesDefaultAvatar
        )
    }
}

struct ProfilePhotoEditor: View {
    @Environment(AuthSession.self) private var session
    @Binding var draft: ProfileDraft
    @Binding var isLoadingPhoto: Bool
    @Binding var errorMessage: String?
    @State private var choosingPhoto = false
    @State private var selectedPhoto: PhotosPickerItem?

    private var preview: Image? {
        guard !draft.usesDefaultAvatar else { return nil }
        if let data = draft.avatarData, let photo = UIImage(data: data) {
            return Image(uiImage: photo)
        }
        // Displaying an offline copy must never turn a name edit into a new upload.
        return session.profileIdentity.image
    }

    var body: some View {
        ProfilePortrait(image: preview) {
            photoMenu
        }
        .overlay {
            if isLoadingPhoto {
                ProgressView().padding(8).background(.regularMaterial, in: .circle)
            }
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $selectedPhoto, matching: .images,
                      preferredItemEncoding: .current)
        .task(id: selectedPhoto) { await loadPhoto() }
    }

    private var photoMenu: some View {
        CardMenu(
            anchor: .camera, name: "Change photo", identifier: "profile-change-photo",
            actions: photoActions, symbol: "camera"
        )
        .disabled(isLoadingPhoto)
    }

    private var photoActions: [UIAction] {
        let choose = UIAction(title: "Choose photo", image: UIImage(systemName: "photo")) { _ in
            choosingPhoto = true
        }
        guard draft.avatarData != nil || (!draft.usesDefaultAvatar && draft.hasSavedPhoto)
        else { return [choose] }
        let remove = UIAction(title: "Remove photo", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
            draft.avatarData = nil
            draft.usesDefaultAvatar = true
            selectedPhoto = nil
        }
        return [choose, remove]
    }

    private func loadPhoto() async {
        guard let selectedPhoto else { return }
        isLoadingPhoto = true
        errorMessage = nil
        defer { isLoadingPhoto = false }
        do {
            guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
                  !Task.isCancelled,
                  let resized = await ProfilePhoto.jpegThumbnail(from: data),
                  !Task.isCancelled
            else {
                if !Task.isCancelled { errorMessage = "Choose another photo." }
                return
            }
            draft.avatarData = resized
            draft.usesDefaultAvatar = false
        } catch {
            if !Task.isCancelled { errorMessage = "Couldn’t load photo." }
        }
    }
}

enum ProfilePhoto {
    nonisolated static let maximumBytes = 48 * 1024

    @concurrent static func jpegThumbnail(from data: Data) async -> Data? {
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
            if let jpeg = square.jpegData(compressionQuality: quality), jpeg.count <= maximumBytes {
                return jpeg
            }
        }
        return nil
    }
}
