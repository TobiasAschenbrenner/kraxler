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
                eraseData: { _ in Issue.record("Unexpected data removal") },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in Issue.record("Unexpected library removal") },
                eraseDownloads: { Issue.record("Unexpected download removal") }
            )
        }
        await #expect(throws: VerificationFailure.expiredSession) { try await attempt() }
        #expect(session.pendingRemoval == nil)
        #expect(session.account == user)
        session.cancelDeletionConfirmation()
        #expect(!session.showDeletion)
        spy.onPrepareDeletion = { _ in try session.signOut() }
        await #expect(throws: AuthSessionError.self) { try await attempt() }
        #expect(session.pendingRemoval == nil)
        #expect(!session.deleting)
    }

    @Test
    func rejectedDeletionIsCancellableUnlessAlreadyPending() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "alice", email: "alice@example.test")
        let spy = AuthenticationClientSpy(account: user)
        spy.onDelete = { Issue.record("Unexpected identity removal") }
        let session = AuthSession(client: spy.client, defaults: defaults)
        session.start()
        session.showDeletion = true
        func attempt(_ error: APIClientError) async throws {
            try await session.deleteAccount(
                user, removeDownloads: true,
                eraseData: { _ in throw error },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in Issue.record("Unexpected local removal") },
                eraseDownloads: { Issue.record("Unexpected download removal") }
            )
        }
        await #expect(throws: APIClientError.httpStatus(412)) { try await attempt(.httpStatus(412)) }
        #expect(session.pendingRemoval == nil && session.account == user)
        await #expect(throws: VerificationFailure.expiredSession) { try await attempt(.httpStatus(401)) }
        #expect(session.pendingRemoval == nil)
        #expect(defaults.object(forKey: "pendingDeletion.alice") == nil)
        session.cancelDeletionConfirmation()
        #expect(!session.showDeletion && session.account == user)

        session.showDeletion = true
        await #expect(throws: APIClientError.invalidResponse) { try await attempt(.invalidResponse) }
        await #expect(throws: VerificationFailure.expiredSession) { try await attempt(.httpStatus(401)) }
        #expect(session.pendingRemoval == true)
        session.cancelDeletionConfirmation()
        #expect(!session.showDeletion)
        try session.signOutForDeletionRetry()
        #expect(session.account == nil)
        #expect(session.takeSignInSuggestion() == user.email)
        #expect(defaults.bool(forKey: "pendingDeletion.alice"))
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
            eraseData: { events.append($0) },
            eraseServerIdentity: { events.append("server-" + $0) },
            eraseLibrary: { try library.eraseLibrary(for: $0); events.append("library") },
            eraseDownloads: { Issue.record("Downloads must be kept") }
        )
        #expect(events == ["session", "alice", "library", "server-alice", "identity"])
        #expect(session.account == nil)
        #expect(session.pendingRemoval == nil)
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
    func interruptedErasureResumesOnlyForOriginalUserAndAfterFreshConfirmation() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "owner", email: nil, provider: .apple)
        let spy = AuthenticationClientSpy(account: user)
        var identityAttempts = 0
        spy.onDelete = {
            identityAttempts += 1
            if identityAttempts == 1 { throw URLError(.timedOut) }
        }
        func launch() -> AuthSession {
            let session = AuthSession(client: spy.client, defaults: defaults)
            session.start()
            return session
        }
        let first = launch()
        await #expect(throws: URLError.self) {
            try await first.deleteAccount(
                user, removeDownloads: false,
                eraseData: { _ in throw URLError(.timedOut) },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in Issue.record("Server has not confirmed erasure") },
                eraseDownloads: { Issue.record("Not requested") }
            )
        }
        #expect(identityAttempts == 0)
        #expect(first.account == user)
        let other = AuthenticationClientSpy(account: AuthenticatedAccount(id: "someone", email: nil))
        let separate = AuthSession(client: other.client, defaults: defaults)
        separate.start()
        #expect(!separate.showDeletion)
        let retry = launch()
        #expect(!retry.showDeletion && retry.pendingRemoval == false)
        #expect(identityAttempts == 0)
        func finish() async throws {
            try await retry.deleteAccount(
                user, removeDownloads: false,
                eraseData: { _ in },
                eraseServerIdentity: { _ in Issue.record("Unexpected server identity removal") },
                eraseLibrary: { _ in },
                eraseDownloads: { Issue.record("Not requested") }
            )
        }
        await #expect(throws: URLError.self) { try await finish() }
        #expect(retry.account == user && retry.pendingRemoval == false)
        try await finish()
        #expect(retry.account == nil && retry.pendingRemoval == nil)
        #expect(identityAttempts == 2)
        #expect(defaults.object(forKey: "pendingDeletion.owner") == nil)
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
            eraseData: { _ in
                #expect(!session.showDeletion && session.deleting && session.pendingRemoval == false)
                events.append("data")
            },
            eraseServerIdentity: { _ in Issue.record("Apple deletes the Firebase identity on device") },
            eraseLibrary: { _ in events.append("library") },
            eraseDownloads: { Issue.record("Unexpected download removal") }
        )
        #expect(events == ["verified", "data", "library", "revoke", "delete"])
        #expect(session.account == nil && session.pendingRemoval == nil && session.needsAppleDisconnect)
        try await session.signIn(email: "next@example.test", password: "example")
        #expect(!session.needsAppleDisconnect)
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
        await #expect(throws: VerificationFailure.expiredSession) {
            try await session.deleteAccount(
                user, removeDownloads: false,
                eraseData: { _ in
                    attempts += 1
                    if attempts == 1 { throw URLError(.networkConnectionLost) }
                    throw APIClientError.httpStatus(401)
                },
                eraseServerIdentity: { _ in Issue.record("No receipt") },
                eraseLibrary: { _ in Issue.record("No receipt") },
                eraseDownloads: { Issue.record("No receipt") }
            )
        }
        #expect(attempts == 2 && session.pendingRemoval == false)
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
    func pendingRetryKeepsOriginalDownloadChoiceAndRecoversFromBusyServer() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "previous-owner", email: nil, provider: .apple)
        defaults.set(false, forKey: "pendingDeletion.previous-owner")
        let spy = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: spy.client, defaults: defaults)
        session.start()
        #expect(session.pendingRemoval == false && !session.showDeletion)
        var requests = 0
        try await session.deleteAccount(
            user, removeDownloads: true,
            eraseData: { _ in
                requests += 1
                if requests == 1 { throw APIClientError.httpStatus(409) }
            },
            eraseServerIdentity: { _ in Issue.record("Unexpected identity removal") },
            eraseLibrary: { _ in },
            eraseDownloads: { Issue.record("A retry cannot add download removal") }
        )
        #expect(requests == 2 && session.account == nil)
        #expect(defaults.object(forKey: "pendingDeletion.previous-owner") == nil)
    }

    @Test
    func explicitDownloadCleanupRetriesPartialMapFailureBeforeRemovingIdentity() async throws {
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
                eraseData: { _ in }, eraseServerIdentity: { removedIDs.append($0) },
                eraseLibrary: { _ in },
                eraseDownloads: { try await downloads.removeAllForAccountDeletion() }
            )
        }
        maps.removalError = URLError(.cannotRemoveFile)
        await #expect(throws: (any Error).self) { try await erase() }
        #expect(session.account == user && session.pendingRemoval == true)
        #expect(try offline.manifest(for: Self.offlineArea.id) != nil)
        #expect(removedIDs.isEmpty)
        maps.removalError = nil
        maps.unfinished.insert("partial")
        try await erase()
        #expect(session.account == nil)
        #expect(removedIDs == [user.id])
        #expect(maps.downloadedAreaIDsValue.isEmpty && maps.unfinished.isEmpty)
        #expect(try offline.manifest(for: Self.offlineArea.id) == nil)
    }

    @Test
    func deletionRequiresAnExplicitServerReceipt() async throws {
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.httpMethod == "DELETE")
            #expect(request.url?.path == "/api/v1/me/account-data")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            return Self.response(for: request, body: #"{"data":{"erased":false}}"#)
        }
        await #expect(throws: APIClientError.invalidResponse) { try await client.eraseAccountData(serverDeletesIdentity: false) }
    }
    @Test
    func serverDeletionRequiresSeparateDataAndIdentityReceipts() async throws {
        let client = makeClient(authTokenProvider: { "test-token" }) { request in
            #expect(request.httpMethod == "DELETE")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            if request.url?.path == "/api/v1/me/account/data" {
                return Self.response(for: request, body: #"{"data":{"erased":true}}"#)
            }
            #expect(request.url?.path == "/api/v1/me/account")
            return Self.response(for: request, body: #"{"data":{"identityDeleted":false}}"#)
        }
        try await client.eraseAccountData(serverDeletesIdentity: true)
        await #expect(throws: APIClientError.invalidResponse) { try await client.eraseServerIdentity() }
    }
}
