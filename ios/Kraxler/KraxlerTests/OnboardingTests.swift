import Foundation
import Testing
import UIKit
@testable import Kraxler

extension KraxlerTests {
    @Test
    func onlyTheNewVerifiedAccountResumesSetupUntilFinished() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let auth = AuthenticationClientSpy(account: nil)
        let session = AuthSession(client: auth.client, defaults: defaults)
        session.start()
        try await session.createAccount(email: "new@example.test", password: "example passphrase")
        #expect(!session.needsOnboarding)
        let registration = try #require(session.registration)
        let verified = AuthenticatedAccount(id: registration.id, email: registration.email)
        let returning = AuthenticatedAccount(id: "returning", email: nil)
        func launch(_ account: AuthenticatedAccount) -> AuthSession {
            let client = AuthenticationClientSpy(account: account)
            let restored = AuthSession(client: client.client, defaults: defaults)
            restored.start()
            return restored
        }
        #expect(!launch(registration).needsOnboarding)
        #expect(!launch(returning).needsOnboarding)
        let restored = launch(verified)
        #expect(restored.needsOnboarding)
        restored.finishOnboarding(for: returning.id)
        #expect(restored.needsOnboarding)
        restored.finishOnboarding(for: verified.id)
        #expect(!restored.needsOnboarding)
        #expect(!launch(verified).needsOnboarding)
    }

    @Test
    func providerSetupSurvivesSignOutWithoutLeakingToAnotherAccount() async throws {
        let auth = AuthenticationClientSpy(account: nil)
        let session = AuthSession(client: auth.client)
        session.start()
        auth.newProvider = true
        try await session.signInWithGoogle(presentingViewController: UIViewController())
        #expect(session.needsOnboarding)
        #expect(session.account?.displayName == "Alex")
        try session.signOut()
        auth.newProvider = false
        try await session.signIn(email: "another@example.test", password: "example passphrase")
        #expect(!session.needsOnboarding)
        try session.signOut()
        try await session.signInWithGoogle(presentingViewController: UIViewController())
        #expect(session.needsOnboarding)
        session.finishOnboarding(for: "google-account")
        try session.signOut()
        try await session.signInWithGoogle(presentingViewController: UIViewController())
        #expect(!session.needsOnboarding)
    }

    @Test
    func profileDraftUsesOnlyProviderDetailsOrNeutralDefaults() throws {
        let url = try #require(URL(string: "https://example.test/photo"))
        let user = AuthenticatedAccount(id: "a", email: "private@example.test", displayName: " Alex ",
                                        photoURL: url, provider: .google)
        var draft = ProfileDraft(account: user)
        #expect(draft.hasSavedPhoto)
        #expect(draft.update.avatarData == nil)
        #expect(draft.update.displayName == "Alex")
        #expect(draft.update.avatarURL == nil)
        draft.displayName = "   "
        #expect(draft.update.displayName == "Climber")
        #expect(ProfileDraft(account: .init(id: "b", email: user.email)).displayName.isEmpty)
        draft.displayName = String(repeating: "A", count: 81)
        #expect(draft.nameTooLong)
    }

    @Test
    func onboardingCanEditDuringUploadAndReusesTheSavedPhoto() async {
        var draft = ProfileDraft(account: nil)
        let uploads = OnboardingProfileSave(initial: draft.update)
        var requests: [UserProfile] = []
        let (started, signal) = AsyncStream<Void>.makeStream()
        let (gate, resume) = AsyncStream<Void>.makeStream()
        func save(_ payload: UserProfile) async {
            requests.append(payload)
            if requests.count == 1 {
                signal.yield()
                for await _ in gate {}
            }
        }

        draft.avatarData = Data([1, 2, 3])
        let first = draft.update
        uploads.submit(first, save: save)
        for await _ in started { break }
        uploads.submit(first, save: save)
        draft.displayName = "Alex"
        uploads.submit(draft.update, save: save)
        #expect(requests == [first])
        resume.finish()
        let succeeded = await uploads.waitForSave()
        #expect(succeeded)
        #expect(requests == [first, UserProfile(displayName: "Alex", usesDefaultAvatar: false)])

        uploads.submit(draft.update, save: save)
        _ = await uploads.waitForSave()
        #expect(requests.count == 2)
        draft.avatarData = nil
        draft.usesDefaultAvatar = true
        uploads.submit(draft.update, save: save)
        _ = await uploads.waitForSave()
        #expect(requests.last == draft.update)
    }

    @Test
    func onboardingRetriesThePhotoAfterAnUploadFailure() async {
        var draft = ProfileDraft(account: nil)
        let uploads = OnboardingProfileSave(initial: draft.update)
        draft.avatarData = Data([1, 2, 3])
        uploads.submit(draft.update) { _ in throw URLError(.notConnectedToInternet) }
        let first = await uploads.waitForSave()
        #expect(!first && uploads.failed)

        var retried: UserProfile?
        uploads.submit(draft.update) { retried = $0 }
        let saved = await uploads.waitForSave()
        #expect(saved && !uploads.failed)
        #expect(retried == draft.update)
    }

    @Test
    func unsyncedPreferencesSurviveRelaunchAndDoNotLeakOrLoseTheSetupDecision() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProfileStore(accountID: "one", defaults: defaults)
        try store.save(ClimbingPreferences(), onboarding: .skipped)
        let unavailable = makeClient(authTokenProvider: { "test-token" }) { request in
            if request.httpMethod == "GET" {
                return Self.response(for: request, body: #"{"supportsPreferences":true,"data":{"usesDefaultAvatar":false}}"#)
            }
            throw URLError(.notConnectedToInternet)
        }
        await store.load(using: unavailable)
        var choices = ClimbingPreferences()
        choices.toggle(.sport)
        choices.set(.init(scale: .french, minimum: "6a", maximum: "7b"), for: .sport)
        try store.save(choices)
        // An older successful sync must not hide an edit waiting for the network.
        try ClimbingPreferences().save(for: "one", in: defaults)
        let restored = ProfileStore(accountID: "one", defaults: defaults)
        #expect(restored.preferences == choices)
        let other = ProfileStore(accountID: "two", defaults: defaults)
        #expect(other.preferences.choices.isEmpty)
        let saves = ThreadSafeCounter()
        let expected = choices.payload(onboarding: .skipped)
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            if request.httpMethod == "GET" {
                return Self.response(for: request, body: """
                    {"supportsPreferences":true,"data":{"displayName":"Alex","usesDefaultAvatar":false,"preferences":{"styles":[]}}}
                    """)
            }
            #expect(request.url?.path == "/api/v1/me/profile/preferences")
            #expect(request.httpMethod == "PUT")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            let data = try #require(Self.bodyData(from: request))
            #expect(try JSONDecoder().decode(ProfilePreferences.self, from: data) == expected)
            _ = saves.incrementAndGet()
            return Self.response(for: request, body: #"{"data":\#(String(decoding: data, as: UTF8.self))}"#)
        }
        await other.syncPreferences(using: client)
        #expect(saves.value == 0)
        await restored.load(using: client)
        await restored.syncPreferences(using: client)
        #expect(restored.preferences == choices)
        #expect(restored.value?.displayName == "Alex")
        #expect(saves.value == 1)
        #expect(defaults.data(forKey: "pendingPreferences.one") == nil)
        #expect(ProfileStore(accountID: "one", defaults: defaults).preferences == choices)
    }

    @Test
    func serverPreferencesRestoreWhenCleanAndLegacyProfilesKeepLocalChoices() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProfileStore(accountID: "one", defaults: defaults)
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            Self.response(for: request, body: """
                {"data":{"usesDefaultAvatar":false,"preferences":{"onboarding":"completed","styles":[
                  {"discipline":"bouldering","scale":"vScale","minimum":"V1"},
                  {"discipline":"trad","scale":"uiaa"}
                ]}}}
                """)
        }
        await store.load(using: client)
        #expect(store.preferences.summary == "Bouldering · Trad")
        #expect(store.preferences.choices[.bouldering]?.minimum == "V1")
        #expect(store.preferences.choices[.trad]?.summary == "Any")
        let restored = ProfileStore(accountID: "one", defaults: defaults)
        let legacy = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.httpMethod == "GET")
            return Self.response(for: request, body: #"{"data":{"usesDefaultAvatar":false}}"#)
        }
        try restored.save(restored.preferences)
        await restored.load(using: legacy)
        #expect(restored.preferences == store.preferences)
    }
}
