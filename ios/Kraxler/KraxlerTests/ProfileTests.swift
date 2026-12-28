import CoreLocation
import Foundation
import ImageIO
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Kraxler

extension KraxlerTests {
    @Test
    func profilePhotosAreSquareAndBoundedAndStripTheOriginalMetadata() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 640, height: 320)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 320))
        }
        let source = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(source, "public.jpeg" as CFString, 1, nil))
        let original = try #require(image.cgImage)
        CGImageDestinationAddImage(destination, original, [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 52.5, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "test-owner"]
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        func properties(_ data: Data) throws -> NSDictionary {
            let input = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as NSDictionary?)
        }
        let originalProperties = try properties(source as Data)
        #expect(originalProperties[kCGImagePropertyGPSDictionary] != nil)
        let resized = await ProfilePhoto.jpegThumbnail(from: source as Data)
        let thumbnail = try #require(resized)
        let decoded = try #require(UIImage(data: thumbnail))
        #expect(decoded.size == CGSize(width: 256, height: 256))
        #expect(thumbnail.count <= 49_152)
        let propertiesAfter = try properties(thumbnail)
        #expect(propertiesAfter[kCGImagePropertyGPSDictionary] == nil)
        #expect(!thumbnail.contains(Data("test-owner".utf8)))
        let invalid = await ProfilePhoto.jpegThumbnail(from: Data("not a photo".utf8))
        #expect(invalid == nil)
    }

    @Test
    func nameEditsDoNotReuploadAnExistingPhoto() {
        let inline = UserProfile(avatarBase64: Data([1, 2, 3]).base64EncodedString(), usesDefaultAvatar: false)
        let remote = UserProfile(usesDefaultAvatar: false, avatarURL: URL(string: "https://example.com/avatar"))
        for profile in [inline, remote] {
            var draft = ProfileDraft(profile: profile, account: nil)
            draft.displayName = "Sam"
            #expect(draft.hasSavedPhoto)
            #expect(draft.update == UserProfile(displayName: "Sam", usesDefaultAvatar: false))
        }
    }

    @Test
    func signedThumbnailSurvivesLinkRenewalAndOfflineRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let account = AuthenticatedAccount(id: "offline-test-owner", email: "private@example.com")
        let cache = SessionProfileIdentity(directory: directory)
        cache.selectAccount(account.id)
        let data = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 45)).pngData { _ in }
        let base = "https://api.cloudinary.com/v1_1/demo/image/download?public_id=unique-avatar&signature="
        var profile = UserProfile(usesDefaultAvatar: false, avatarURL: URL(string: base + "secret-token"))
        var requests = 0
        await cache.load(profile: profile, account: account) { _ in
            requests += 1
            return data
        }
        #expect(cache.image != nil)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        #expect(files.count == 1)
        let file = try #require(files.first)
        let record = try Data(contentsOf: file)
        for text in [account.id, "private@example.com", "unique-avatar", "secret-token", "cloudinary.com"] {
            #expect(!record.contains(Data(text.utf8)))
        }
        let flags = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(flags.isExcludedFromBackup == true)
        let stored = try #require(OfflineProfileStore(directory: directory).read(for: account.id))
        let jpeg = try #require(stored.jpeg)
        #expect(jpeg.count <= 49_152)
        #expect(UIImage(data: jpeg)?.size == CGSize(width: 256, height: 256))
        #expect(jpeg != data)
        let restored = SessionProfileIdentity(directory: directory)
        restored.selectAccount(account.id)
        await restored.load(profile: nil, account: account)
        #expect(restored.image != nil)
        profile.avatarURL = URL(string: base + "new-token")
        await restored.load(profile: profile, account: account) { _ in
            requests += 1
            throw URLError(.notConnectedToInternet)
        }
        #expect(requests == 1)
        #expect(restored.image != nil)
        profile.avatarURL = URL(string: base.replacingOccurrences(of: "unique-avatar", with: "replacement"))
        await restored.load(profile: profile, account: account) { _ in throw URLError(.notConnectedToInternet) }
        #expect(restored.image == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(SessionProfileIdentity.id(for: URL(string: "https://example.com/image/download?public_id=avatar")) == nil)
    }

    @Test
    func confirmedNameSurvivesOfflineRelaunchWithoutAPhotoAndAcrossEdits() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let account = AuthenticatedAccount(id: "owner", email: nil, displayName: "Provider name")
        func launch() -> SessionProfileIdentity {
            let identity = SessionProfileIdentity(directory: directory)
            identity.selectAccount(account.id)
            return identity
        }
        let identity = launch()
        await identity.load(profile: UserProfile(displayName: "Alex", usesDefaultAvatar: true), account: account)
        let restored = launch()
        await restored.load(profile: nil, account: account)
        #expect(restored.displayName == "Alex")
        #expect(restored.image == nil)

        let changed = UserProfile(displayName: "Zoë 山", usesDefaultAvatar: true)
        restored.didSave(changed, upload: nil, accountID: account.id)
        #expect(launch().displayName == "Zoë 山")

        let updated = UserProfile(displayName: "Sam", usesDefaultAvatar: false,
                                  avatarURL: URL(string: "https://example.com/photo"))
        await restored.load(profile: updated, account: account) { _ in throw URLError(.notConnectedToInternet) }
        #expect(launch().displayName == "Sam")
        restored.selectAccount("other")
        restored.didSave(changed, upload: nil, accountID: account.id)
        #expect(restored.displayName == nil)
        #expect(launch().displayName == nil)
    }

    @Test
    func offlineNameAndThumbnailAreClearedOnlyForTheRightChanges() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let owner = AuthenticatedAccount(id: "signed-in-account", email: nil)
        let store = OfflineProfileStore(directory: directory)
        let profile = UserProfile(displayName: "Alex", usesDefaultAvatar: false,
                                  avatarURL: URL(string: "https://example.com/photo"))
        let source = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).pngData { _ in }
        let resized = await ProfilePhoto.jpegThumbnail(from: source)
        let jpeg = try #require(resized)
        func withPhoto() -> AuthSession {
            let client = AuthenticationClientSpy(account: owner)
            let session = AuthSession(client: client.client, profileDirectory: directory)
            session.start()
            session.profileIdentity.didSave(profile, upload: jpeg, accountID: owner.id)
            #expect(session.profileIdentity.image != nil)
            #expect(session.profileIdentity.displayName == "Alex")
            #expect(store.read(for: owner.id)?.jpeg == jpeg)
            return session
        }
        func expectCleared(_ session: AuthSession) {
            #expect(session.profileIdentity.image == nil)
            #expect(session.profileIdentity.displayName == nil)
            #expect(store.read(for: owner.id) == nil)
        }

        let signedOut = withPhoto()
        try signedOut.signOut()
        expectCleared(signedOut)

        let deleted = withPhoto()
        try await deleted.deleteAccount(owner, removeDownloads: false, prepareServer: { _ in },
                                        eraseServerIdentity: { _ in }, eraseLibrary: { _ in }, eraseDownloads: {})
        expectCleared(deleted)
        try await deleted.signIn(email: "climber@example.com", password: "example")
        expectCleared(deleted)

        let removed = withPhoto()
        let noPhoto = UserProfile(displayName: "Alex", usesDefaultAvatar: true)
        removed.profileIdentity.didSave(noPhoto, upload: nil, accountID: owner.id)
        #expect(removed.profileIdentity.image == nil)
        #expect(store.read(for: owner.id)?.displayName == "Alex")
        #expect(store.read(for: owner.id)?.jpeg == nil)

        let switched = withPhoto()
        switched.profileIdentity.selectAccount("other")
        expectCleared(switched)

        _ = withPhoto()
        let unverified = AuthenticatedAccount(id: owner.id, email: nil, emailVerified: false)
        let other = AuthSession(client: AuthenticationClientSpy(account: unverified).client, profileDirectory: directory)
        other.start()
        expectCleared(other)
    }

    @Test
    func quickSignInPreviewsOnlyTheSameVerifiedAccountsPhoto() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let owner = AuthenticatedAccount(id: "signed-in-account", email: "climber@example.com")
        let disk = OfflineProfileStore(directory: directory)
        let profile = UserProfile(displayName: "Alex", usesDefaultAvatar: false,
                                  avatarURL: URL(string: "https://example.com/photo"))
        let data = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).pngData { _ in }
        let resized = await ProfilePhoto.jpegThumbnail(from: data)
        let jpeg = try #require(resized)
        var time = Date()
        let client = AuthenticationClientSpy(account: owner)
        let session = AuthSession(client: client.client, profileDirectory: directory, now: { time })
        session.start()
        let identity = session.profileIdentity
        func signOutWithPhoto() throws {
            identity.didSave(profile, upload: jpeg, accountID: owner.id)
            try session.signOut()
            #expect(identity.image == nil)
            #expect(disk.read(for: owner.id) == nil)
        }
        try signOutWithPhoto()
        try await session.signIn(email: "climber@example.com", password: "example")
        #expect(identity.image != nil)
        #expect(identity.displayName == nil)
        #expect(disk.read(for: owner.id) == nil)
        await identity.load(profile: profile, account: owner) { _ in
            Issue.record("An unchanged thumbnail should not be downloaded again")
            return data
        }
        #expect(disk.read(for: owner.id)?.jpeg == jpeg)

        try signOutWithPhoto()
        try await session.signIn(email: "climber@example.com", password: "example")
        await identity.load(profile: UserProfile(usesDefaultAvatar: true), account: owner)
        #expect(identity.image == nil)
        #expect(disk.read(for: owner.id)?.jpeg == nil)

        try signOutWithPhoto()
        time.addTimeInterval(121)
        try await session.signIn(email: "climber@example.com", password: "example")
        #expect(identity.image == nil)

        try signOutWithPhoto()
        try await session.signInWithGoogle(presentingViewController: UIViewController())
        #expect(identity.image == nil)
        try session.signOut()
        try await session.signIn(email: "climber@example.com", password: "example")
        #expect(identity.image == nil)
    }

    @Test
    func oldPhotoRequestCannotRepopulateCacheAfterSignOutOrRemoval() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let account = AuthenticatedAccount(id: "owner", email: nil, photoURL: URL(string: "https://example.com/google"))
        let cache = SessionProfileIdentity(directory: directory)
        cache.selectAccount(account.id)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).pngData { _ in }
        let profile = UserProfile(usesDefaultAvatar: false)
        await cache.load(profile: profile, account: account) { _ in
            cache.didSave(UserProfile(usesDefaultAvatar: true), upload: nil, accountID: account.id)
            return photo
        }
        #expect(cache.image == nil)
        await cache.load(profile: profile, account: account) { _ in
            cache.selectAccount(nil)
            return photo
        }
        #expect(cache.image == nil)
        #expect(OfflineProfileStore(directory: directory).read(for: account.id) == nil)
    }

    @Test
    func loadsCloudinaryAvatarAndKeepsProviderAndDefaultFallbacks() throws {
        let cloudinary = try #require(URL(string: "https://res.cloudinary.com/kraxler/image/upload/avatar.jpg"))
        let provider = try #require(URL(string: "https://example.com/google-photo.jpg"))
        let json = Data("""
            {"displayName":"Tobias","avatarBase64":null,"avatarUrl":"\(cloudinary.absoluteString)","usesDefaultAvatar":false}
            """.utf8)
        var profile = try JSONDecoder().decode(UserProfile.self, from: json)
        #expect(profile.avatarURL == cloudinary)
        #expect(profile.photoURL(providerURL: provider) == cloudinary)
        profile.usesDefaultAvatar = true
        #expect(profile.photoURL(providerURL: provider) == nil)
        profile.usesDefaultAvatar = false
        profile.avatarURL = nil
        #expect(profile.photoURL(providerURL: provider) == provider)

        let oldResponse = Data("""
            {"displayName":"Tobias","avatarBase64":null,"usesDefaultAvatar":false}
            """.utf8)
        #expect(try JSONDecoder().decode(UserProfile.self, from: oldResponse).avatarURL == nil)
    }

    @Test
    func doesNotResubmitCloudinaryURLsAsProfileUpdateAuthority() throws {
        let profile = UserProfile(displayName: "Tobias", avatarBase64: nil, usesDefaultAvatar: false,
                                  avatarURL: URL(string: "https://res.cloudinary.com/kraxler/avatar.jpg"))
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(profile)) as? [String: Any])
        #expect(json["avatarUrl"] == nil)
        #expect(json["avatarBase64"] is NSNull)
    }

    @Test
    func sendsExplicitNullWhenRemovingTheProfilePhoto() async throws {
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.url?.path == "/api/v1/me/profile")
            #expect(request.httpMethod == "PUT")
            let body = try #require(Self.bodyData(from: request))
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["avatarBase64"] is NSNull)
            #expect(json["displayName"] as? String == "Tobias")
            return Self.response(for: request, body: """
                {"data":{"displayName":"Tobias","avatarBase64":null,"usesDefaultAvatar":true}}
                """)
        }
        let result = try await client.updateUserProfile(UserProfile(
            displayName: "Tobias", avatarBase64: nil, usesDefaultAvatar: true
        ))
        #expect(result.displayName == "Tobias")
        #expect(result.usesDefaultAvatar)
    }

}
