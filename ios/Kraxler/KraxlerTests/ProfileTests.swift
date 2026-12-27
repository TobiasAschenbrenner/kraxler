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
    func signedThumbnailSurvivesLinkRenewalOnlyForTheCurrentAccountAndPhoto() async throws {
        let cache = SessionAvatar()
        let data = try #require(UIGraphicsImageRenderer(
            size: CGSize(width: 256, height: 256), format: {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                return format
            }()
        ).image { _ in }.jpegData(compressionQuality: 0.8))
        let base = "https://api.cloudinary.com/v1_1/demo/image/download?public_id=avatar&signature="
        var requests = 0
        for signature in ["first", "renewed"] {
            await cache.load(URL(string: base + signature)) { _ in
                requests += 1
                return data
            }
        }
        #expect(requests == 1)
        #expect(cache.image(for: "avatar") != nil)
        #expect(cache.image(for: "other") == nil)
        #expect(SessionAvatar().image(for: "avatar") == nil)
        await cache.load(nil)
        #expect(cache.image(for: "avatar") == nil)
        #expect(SessionAvatar.id(for: URL(string: "https://example.com/image/download?public_id=avatar")) == nil)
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
