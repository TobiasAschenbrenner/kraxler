import Foundation
import SwiftData
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func deletionRequiresMatchingActiveIdentity() async throws {
        let user = AuthenticatedAccount(id: "alice", email: "alice@example.test")
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client)
        session.start()
        session.showDeletion = true
        spy.onPrepareDeletion = { _ in
            session.cancelDeletionConfirmation()
            #expect(session.showDeletion)
            throw VerificationFailure.expiredSession
        }
        spy.onDelete = { Issue.record("Unexpected identity removal") }
        func attempt() async throws {
            try await session.deleteAccount(
                user, removeDownloads: true,
                prepareServer: { _ in Issue.record("Unexpected data removal") },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in Issue.record("Unexpected library removal") },
                eraseDownloads: { Issue.record("Unexpected download removal") }
            )
        }
        await #expect(throws: VerificationFailure.expiredSession) { try await attempt() }
        #expect(session.account == nil && !session.showDeletion && !session.deleting)
        #expect(session.deletionNotice == .unconfirmed)
        #expect(session.takeSignInSuggestion() == user.email)
        #expect(spy.signOutCallCount == 1)
        await #expect(throws: AuthSessionError.self) { try await attempt() }
        #expect(spy.signOutCallCount == 1)
    }

    @Test
    func permanentFailureSignsOutOnceAndAllowsFreshAttempt() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "signed-in-account", email: "alice@example.test")
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client, defaults: defaults)
        session.start()
        var attempts = 0
        for failure in [APIClientError.httpStatus(401), .httpStatus(412), .httpStatus(429), .invalidResponse] {
            attempts = 0
            await #expect(throws: failure) {
                try await session.deleteAccount(
                    user, removeDownloads: true,
                    prepareServer: { _ in attempts += 1; throw failure },
                    eraseServerIdentity: { _ in Issue.record("Unexpected identity removal") },
                    eraseLibrary: { _ in Issue.record("Unexpected local removal") },
                    eraseDownloads: { Issue.record("Unexpected download removal") }
                )
            }
            #expect(attempts == 1)
            #expect(session.deletionNotice == .unconfirmed && session.account == nil)
            #expect(defaults.object(forKey: "pendingDeletion.signed-in-account") == nil)
            try await session.signIn(email: "alice@example.test", password: "example")
            #expect(session.account == user && !session.showDeletion && session.deletionNotice == nil)
        }
        try await session.deleteAccount(
            user, removeDownloads: false, prepareServer: { _ in }, eraseServerIdentity: { _ in },
            eraseLibrary: { _ in }, eraseDownloads: { Issue.record("Fresh choice changed") }
        )
        #expect(session.deletionNotice == .deleted && session.account == nil)
    }

    @Test
    func appleCancellationDoesNotDeleteOrSignOut() async throws {
        let user = AuthenticatedAccount(id: "alice", email: nil, provider: .apple)
        let spy = AuthenticationClientSpy(account: user)
        spy.onPrepareDeletion = { _ in throw AuthenticationClientError.cancelled }
        let session = AuthSession(client: spy.client)
        session.start()
        session.showDeletion = true
        try await session.deleteAccount(
            user, removeDownloads: true, prepareServer: { _ in Issue.record("Cancelled") },
            eraseServerIdentity: { _ in Issue.record("Cancelled") },
            eraseLibrary: { _ in Issue.record("Cancelled") }, eraseDownloads: { Issue.record("Cancelled") }
        )
        #expect(session.account == user && spy.signOutCallCount == 0)
        #expect(!session.showDeletion && !session.deleting && session.deletionNotice == nil)
    }

    @Test
    func deletionErasesOfflineEditsAndPreferencesOnlyForDeletedAccount() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "alice", email: "alice@example.test")
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client, defaults: defaults)
        session.start()
        let cache = LibraryCache(container: AppServices.makeContainer(inMemory: true))
        let connectivity = ConnectivityMonitor()
        connectivity.update(isConnected: false)
        let library = PersonalRoutesStore(apiClient: makeFailingClient(), cache: cache, connectivity: connectivity)
        for id in ["bob", user.id] {
            var choices = ClimbingPreferences()
            choices.toggle(.sport)
            try ProfileStore(accountID: id, defaults: defaults).save(choices, onboarding: .completed)
            library.selectAccount(id)
            _ = try await library.update(route: Self.offlineRoute, isSaved: true, isTicked: true)
            #expect(library.pendingCount == 1)
        }

        var events: [String] = []
        spy.onPrepareDeletion = { _ in events.append("session") }
        spy.onDelete = { events.append("identity") }
        try await session.deleteAccount(
            user, removeDownloads: false,
            prepareServer: { events.append($0) },
            eraseServerIdentity: { events.append("server-" + $0) },
            eraseLibrary: { try library.eraseLibrary(for: $0); events.append("library") },
            eraseDownloads: { Issue.record("Downloads must be kept") }
        )
        #expect(events == ["session", "alice", "server-alice", "identity", "library"])
        #expect(session.account == nil)
        #expect(session.deletionNotice == .deleted)
        #expect(try cache.read(for: user.id) == nil)
        #expect(library.pendingCount == 0)
        #expect(library.routes.isEmpty)
        #expect(ClimbingPreferences.load(for: user.id, from: defaults).choices.isEmpty)
        #expect(defaults.data(forKey: "pendingPreferences.alice") == nil)
        #expect(defaults.data(forKey: "pendingPreferences.bob") != nil)
        #expect(try cache.read(for: "bob")?.pending?.count == 1)
        library.selectAccount(user.id)
        #expect(library.pendingCount == 0)
    }

    @Test
    func exhaustedRetriesNeverClaimSuccessOrRepeatProviderConfirmation() async throws {
        let user = AuthenticatedAccount(id: "owner", email: nil, provider: .apple)
        let spy = AuthenticationClientSpy(account: user)
        var confirmations = 0
        var attempts = 0
        spy.onPrepareDeletion = { _ in confirmations += 1 }
        spy.onDelete = { Issue.record("Unexpected identity removal") }
        let session = AuthSession(client: spy.client)
        session.start()
        await #expect(throws: URLError.self) {
            try await session.deleteAccount(
                user, removeDownloads: false,
                prepareServer: { _ in
                    #expect(session.erasingAccount)
                    attempts += 1
                    throw URLError(.timedOut)
                },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in Issue.record("Server has not confirmed erasure") },
                eraseDownloads: { Issue.record("Not requested") }
            )
        }
        #expect(confirmations == 1 && attempts == 3 && spy.signOutCallCount == 1)
        #expect(session.account == nil && !session.erasingAccount && session.deletionNotice == .unconfirmed)
        session.dismissDeletionNotice()
        #expect(session.deletionNotice == nil)
    }

    @Test
    func refusedIdentityRemovalKeepsLocalLibraryPreferencesAndDownloads() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "alice", email: "alice@example.test")
        var choices = ClimbingPreferences()
        choices.toggle(.sport)
        try ProfileStore(accountID: user.id, defaults: defaults).save(choices, onboarding: .completed)
        let session = AuthSession(client: AuthenticationClientSpy(account: user).client, defaults: defaults)
        session.start()
        await #expect(throws: APIClientError.httpStatus(403)) {
            try await session.deleteAccount(
                user, removeDownloads: true, prepareServer: { _ in },
                eraseServerIdentity: { _ in throw APIClientError.httpStatus(403) },
                eraseLibrary: { _ in Issue.record("Deleted private cache before confirmation") },
                eraseDownloads: { Issue.record("Removed downloads before confirmation") }
            )
        }
        #expect(session.deletionNotice == .unconfirmed && session.account == nil)
        #expect(defaults.data(forKey: "pendingPreferences.alice") != nil)
    }

    @Test
    func identityRetriesOnlyRepeatTheFailedStep() async throws {
        let user = AuthenticatedAccount(id: "owner", email: nil, provider: .google)
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client)
        session.start()
        var events: [String] = []
        spy.onDelete = { events.append("disconnect") }
        try await session.deleteAccount(
            user, removeDownloads: true,
            prepareServer: { _ in events.append("server") },
            eraseServerIdentity: { _ in
                events.append("identity")
                if events.count == 2 { throw APIClientError.httpStatus(503) }
            },
            eraseLibrary: { _ in events.append("library") },
            eraseDownloads: { events.append("downloads") }
        )
        #expect(events == ["server", "identity", "identity", "disconnect", "library", "downloads"])
        #expect(session.account == nil && session.deletionNotice == .deleted)
    }

    @Test
    func replacedSessionIsNeverDeletedOrSignedOut() async throws {
        let owner = AuthenticatedAccount(id: "original", email: nil)
        let spy = AuthenticationClientSpy(account: owner)
        let session = AuthSession(client: spy.client)
        session.start()
        await #expect(throws: AuthSessionError.self) {
            try await session.deleteAccount(
                owner, removeDownloads: true,
                prepareServer: { _ in
                    try await session.signIn(email: "someone@example.test", password: "example")
                    throw URLError(.networkConnectionLost)
                },
                eraseServerIdentity: { _ in Issue.record("Wrong account") },
                eraseLibrary: { _ in Issue.record("Wrong account") },
                eraseDownloads: { Issue.record("Wrong account") }
            )
        }
        #expect(session.account?.id == "signed-in-account" && spy.signOutCallCount == 0)
        #expect(session.deletionNotice == nil)
    }

    @Test
    func appleDisconnectFailureDoesNotMaskIdentityFailureOrKeepTheUserSignedIn() async throws {
        var events: [String] = []
        let user = AuthenticatedAccount(id: "apple-owner", email: nil, provider: .apple)
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client)
        session.start()
        session.showDeletion = true
        spy.onPrepareDeletion = { _ in events.append("verified") }
        spy.onDelete = { [unowned spy] in
            spy.deletionResult = try await AuthenticationClient.finishAppleDeletion(
                revoke: { events.append("revoke"); throw VerificationFailure.unavailable },
                deleteIdentity: { events.append("delete") }
            )
        }
        try await session.deleteAccount(
            user, removeDownloads: false,
            prepareServer: { _ in
                #expect(!session.showDeletion && session.deleting && session.erasingAccount)
                events.append("data")
            },
            eraseServerIdentity: { _ in Issue.record("Apple deletes the Firebase identity on device") },
            eraseLibrary: { _ in events.append("library") },
            eraseDownloads: { Issue.record("Unexpected download removal") }
        )
        #expect(events == ["verified", "data", "revoke", "delete", "library"])
        #expect(session.account == nil && session.deletionNotice == .deleted && session.disconnectHelp == .deletedNeedsAppleDisconnect)
        try await session.signIn(email: "next@example.test", password: "example")
        #expect(session.disconnectHelp == nil)
        await #expect(throws: VerificationFailure.expiredSession) {
            _ = try await AuthenticationClient.finishAppleDeletion(
                revoke: { throw VerificationFailure.unavailable },
                deleteIdentity: { throw VerificationFailure.expiredSession }
            )
        }
    }

    @Test
    func lostErasureReceiptDoesNotReopenPrivateDataAfterARejectedRetry() async throws {
        let user = AuthenticatedAccount(id: "interrupted", email: nil, provider: .google)
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client)
        session.start()
        session.showDeletion = true
        var attempts = 0
        await #expect(throws: APIClientError.httpStatus(401)) {
            try await session.deleteAccount(
                user, removeDownloads: false,
                prepareServer: { _ in
                    attempts += 1
                    if attempts == 1 { throw URLError(.networkConnectionLost) }
                    throw APIClientError.httpStatus(401)
                },
                eraseServerIdentity: { _ in Issue.record("No receipt") },
                eraseLibrary: { _ in Issue.record("No receipt") },
                eraseDownloads: { Issue.record("No receipt") }
            )
        }
        #expect(attempts == 2 && session.deletionNotice == .unconfirmed && session.account == nil)
        #expect(!session.showDeletion && !session.deleting)
    }

    @Test
    func appleRevocationSuccessAndCancellationAreDistinct() async throws {
        var count = 0
        let result = try await AuthenticationClient.finishAppleDeletion(
            revoke: { count += 1 }, deleteIdentity: { count += 1 }
        )
        #expect(result == .deleted && count == 2)
        await #expect(throws: CancellationError.self) {
            _ = try await AuthenticationClient.finishAppleDeletion(
                revoke: { throw CancellationError() },
                deleteIdentity: { Issue.record("Unexpected identity deletion") }
            )
        }
    }

    @Test
    func interruptedDeletionSignsOutOnlyTheRestoredSession() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "signed-in-account", email: "owner@example.test")
        defaults.set(false, forKey: "pendingDeletion.signed-in-account")
        defaults.set(true, forKey: "pendingDeletion.other")
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client, defaults: defaults)
        session.start()
        #expect(session.account == nil && session.deletionNotice == .unconfirmed)
        #expect(spy.signOutCallCount == 1 && !session.showDeletion)
        #expect(defaults.object(forKey: "pendingDeletion.signed-in-account") == nil)
        #expect(defaults.bool(forKey: "pendingDeletion.other"))
        defaults.set(true, forKey: "pendingDeletion.signed-in-account")
        try await session.signIn(email: "owner@example.test", password: "example")
        #expect(session.account == user && session.deletionNotice == nil)
        #expect(defaults.object(forKey: "pendingDeletion.signed-in-account") == nil)
    }

    @Test
    func googleDisconnectChecksRestoredAccountAndOnlySignsOutOnFailure() async {
        var current: String?
        var events: [String] = []
        func finish(_ restored: String, fail: Bool = false) async -> AuthenticationClient.DeletionResult {
            await AuthenticationClient.finishGoogleDeletion(
                expectedID: "owner", currentID: { current },
                restore: { events.append("restore"); current = restored },
                disconnect: {
                    events.append("disconnect")
                    if fail { throw URLError(.networkConnectionLost) }
                },
                signOut: { events.append("signOut") }
            )
        }
        #expect(await finish("other") == .deletedNeedsGoogleDisconnect)
        #expect(events == ["restore"])
        events = []
        current = nil
        #expect(await finish("owner") == .deleted)
        #expect(events == ["restore", "disconnect"])
        events = []
        #expect(await finish("owner", fail: true) == .deletedNeedsGoogleDisconnect)
        #expect(events == ["disconnect", "signOut"])
    }

    @Test
    func appleIdentityRetryDoesNotReuseRevocationCode() async throws {
        var revocations = 0
        var attempts = 0
        let result = try await AuthenticationClient.finishAppleDeletion(
            revoke: { revocations += 1 }, deleteIdentity: {
                attempts += 1
                if attempts == 1 { throw VerificationFailure.offline }
            }
        )
        #expect(result == .deleted && revocations == 1 && attempts == 2)
    }

    @Test
    func downloadCleanupFailureDoesNotRepeatOrMisreportIdentityDeletion() async throws {
        let offline = try makeOfflineStore()
        try offline.save(area: Self.offlineArea, routes: [Self.offlineRoute])
        let maps = OfflineMapStoreSpy(downloadedAreaIDs: [Self.offlineArea.id])
        let downloads = OfflineDownloadsStore(
            climbingRepository: ClimbingRepository(apiClient: makeFailingClient(), offlineStore: offline),
            offlineMapStore: maps
        )
        await downloads.load()
        let user = AuthenticatedAccount(id: "owner", email: nil, provider: .google)
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client)
        session.start()
        var removedIDs: [String] = []
        func erase() async throws {
            try await session.deleteAccount(
                user, removeDownloads: true,
                prepareServer: { _ in }, eraseServerIdentity: { removedIDs.append($0) },
                eraseLibrary: { _ in },
                eraseDownloads: { try await downloads.removeAllForAccountDeletion() }
            )
        }
        maps.removalError = URLError(.cannotRemoveFile)
        try await erase()
        #expect(session.account == nil && session.deletionNotice == .localCleanupIncomplete)
        #expect(try offline.manifest(for: Self.offlineArea.id) != nil)
        maps.removalError = nil
        maps.unfinished.insert("partial")
        try await downloads.removeAllForAccountDeletion()
        #expect(removedIDs == [user.id])
        #expect(maps.downloadedAreaIDsValue.isEmpty && maps.unfinished.isEmpty)
        #expect(try offline.manifest(for: Self.offlineArea.id) == nil)
    }

    @Test
    func deletionRequiresAnExplicitServerReceipt() async throws {
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.httpMethod == "POST")
            #expect(request.url?.path == "/api/v1/me/account/prepare-apple")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            return Self.response(for: request, body: #"{"data":{"prepared":false}}"#)
        }
        await #expect(throws: APIClientError.invalidResponse) { try await client.prepareAccountDeletion(apple: true) }
    }
    @Test
    func serverDeletionRequiresPreparationAndIdentityReceipts() async throws {
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            if request.url?.path == "/api/v1/me/account/prepare" {
                #expect(request.httpMethod == "POST")
                return Self.response(for: request, body: #"{"data":{"prepared":true}}"#)
            }
            #expect(request.httpMethod == "DELETE")
            #expect(request.url?.path == "/api/v1/me/account")
            return Self.response(for: request, body: #"{"data":{"identityDeleted":false}}"#)
        }
        try await client.prepareAccountDeletion(apple: false)
        await #expect(throws: APIClientError.invalidResponse) { try await client.eraseServerIdentity() }
    }
}
