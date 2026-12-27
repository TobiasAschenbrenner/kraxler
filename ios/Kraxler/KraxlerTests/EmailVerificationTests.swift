import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func registrationWaitsForConfirmationAndRestoresCooldown() async throws {
        let suite = "verification-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var clock = Date()
        let auth = AuthenticationClientSpy(account: nil)
        var sends = 0
        auth.onSend = { id, address, password in
            #expect(id == "created-account")
            #expect(address == nil && password == nil)
            sends += 1
        }
        let session = AuthSession(client: auth.client, defaults: defaults, now: { clock })
        session.start()
        try await session.createAccount(email: "new@example.com", password: "example passphrase")
        #expect(session.registration?.email == "new@example.com")
        #expect(!session.isAuthenticated)
        #expect(session.account == nil)
        let token = try await session.idTokenIfAvailable()
        #expect(token == nil)
        #expect(sends == 1)
        #expect(session.verification.remaining(at: clock) == 30)
        clock.addTimeInterval(29.5)
        let reopened = AuthSession(client: auth.client, defaults: defaults, now: { clock })
        reopened.start()
        #expect(reopened.verification.remaining(at: clock) == 1)
        await reopened.sendVerification()
        #expect(sends == 1)
        clock.addTimeInterval(0.5)
        await reopened.sendVerification()
        #expect(sends == 2)
        auth.onRefresh = { user in
            var verified = user
            verified.emailVerified = true
            return verified
        }
        await reopened.refreshIdentity()
        #expect(reopened.isAuthenticated && reopened.registration == nil)
        #expect(reopened.verification.sentAt == nil)
        let activeToken = try await reopened.idTokenIfAvailable()
        #expect(activeToken == "test-token")
    }

    @Test
    func returningUnverifiedUserStaysGatedWithoutSendingAnotherLink() async throws {
        let suite = "verification-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let clock = Date()
        let user = AuthenticatedAccount(id: "pending", email: "pending@example.com", emailVerified: false)
        let client = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: client.client, defaults: defaults, now: { clock })
        session.start()
        await session.sendVerification()
        try session.signOut()

        let returning = AuthenticationClientSpy(account: user)
        returning.onSend = { _, _, _ in Issue.record("Resent during cooldown") }
        let reopened = AuthSession(client: returning.client, defaults: defaults, now: { clock })
        reopened.start()
        await reopened.sendVerification()
        #expect(!reopened.isAuthenticated && reopened.registration == user)
        #expect(reopened.verification.remaining(at: clock) == 30)
        var verified = user
        verified.emailVerified = true
        #expect(EmailVerificationState.restore(for: verified, defaults: defaults, now: clock).sentAt == nil)
        #expect(defaults.data(forKey: EmailVerificationState.key(user.id)) == nil)
    }

    @Test
    func pendingAddressIsScopedToTheSignedInAccount() async throws {
        let suite = "verification-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let user = AuthenticatedAccount(id: "first", email: "original@example.com")
        let other = AuthenticatedAccount(id: "second", email: "other@example.com")
        let client = AuthenticationClientSpy(account: user)
        client.onSend = { id, address, password in
            #expect(id == user.id && address == "updated@example.com")
            #expect(password == nil)
        }
        let session = AuthSession(client: client.client, defaults: defaults)
        session.start()
        await session.sendVerification(to: "updated@example.com")
        #expect(session.verification.replacement == "updated@example.com")
        #expect(EmailVerificationState.restore(for: user, defaults: defaults, now: Date()) == session.verification)
        #expect(EmailVerificationState.restore(for: other, defaults: defaults, now: Date()).replacement == nil)
        try session.signOut()
        #expect(defaults.data(forKey: EmailVerificationState.key(user.id)) == nil)
        #expect(!session.needsSignIn)
    }

    @Test
    func failedSendCanRetryAndPendingAccountCanSignOut() async throws {
        let auth = AuthenticationClientSpy(account: nil)
        auth.onSend = { _, _, _ in throw VerificationFailure.offline }
        let session = AuthSession(client: auth.client)
        session.start()
        try await session.createAccount(email: "new@example.com", password: "example passphrase")
        #expect(session.verificationError == .offline)
        #expect(session.verification.sentAt == nil)
        #expect(!session.isAuthenticated)
        auth.onSend = { _, _, _ in }
        await session.sendVerification()
        #expect(session.verificationError == nil && session.verification.sentAt != nil)
        try session.signOut()
        #expect(session.registration == nil && session.account == nil)
        #expect(session.verification == EmailVerificationState())
    }

    @Test
    func providerAccountsHaveDirectAccessAndReadOnlyEmail() async {
        for provider in [AuthenticatedAccount.Provider.apple, .google] {
            let user = AuthenticatedAccount(id: "social", email: "social@example.com",
                                            provider: provider, emailVerified: false)
            let auth = AuthenticationClientSpy(account: user)
            auth.onSend = { _, _, _ in Issue.record("Unexpected verification") }
            let session = AuthSession(client: auth.client)
            session.start()
            #expect(session.isAuthenticated && session.registration == nil)
            await session.sendVerification(to: "other@example.com")
            #expect(session.verification.replacement == nil)
        }
    }

    @Test
    func changeKeepsCurrentEmailAndSupportsRecentLogin() async {
        let original = AuthenticatedAccount(id: "one", email: "original@example.com")
        let auth = AuthenticationClientSpy(account: original)
        auth.onSend = { id, replacement, password in
            #expect(id == "one" && replacement == "new@example.com")
            guard let password else { throw VerificationFailure.recentLogin }
            if password != "fixture" { throw VerificationFailure.wrongPassword }
        }
        let session = AuthSession(client: auth.client)
        session.start()
        for bad in [" ORIGINAL@example.com ", "missing", "@example.com", "x@domain", "bad name@example.com"] {
            await session.sendVerification(to: bad)
            #expect(session.verificationError == .invalidEmail)
        }
        await session.sendVerification(to: "new@example.com")
        #expect(session.verificationError == .recentLogin)
        await session.sendVerification(to: "new@example.com", password: "wrong")
        #expect(session.verificationError == .wrongPassword)
        await session.sendVerification(to: " new@example.com ", password: "fixture")
        #expect(session.verificationError == nil)
        #expect(session.verification.replacement == "new@example.com")
        await session.refreshIdentity()
        #expect(session.account == original && !session.emailUpdated)
        auth.onRefresh = { _ in AuthenticatedAccount(id: "one", email: "new@example.com") }
        await session.refreshIdentity()
        #expect(session.account?.email == "new@example.com")
        #expect(session.emailUpdated && session.verification.replacement == nil)
    }

    @Test
    func offlineAccessSurvivesButInvalidSessionsAreCleared() async {
        let user = AuthenticatedAccount(id: "one", email: "user@example.com")
        let auth = AuthenticationClientSpy(account: user)
        let session = AuthSession(client: auth.client)
        session.start()
        auth.onRefresh = { _ in throw VerificationFailure.offline }
        await session.refreshIdentity()
        #expect(session.account == user)
        auth.onRefresh = { _ in throw VerificationFailure.expiredSession }
        await session.refreshIdentity()
        #expect(session.account == nil && session.needsSignIn)
        #expect(auth.signOutCallCount == 1)
    }

    @Test
    func staleVerificationDoesNotFollowAccountSwitch() async throws {
        let auth = AuthenticationClientSpy(account: AuthenticatedAccount(id: "one", email: "a@example.com"))
        let session = AuthSession(client: auth.client)
        session.start()
        auth.onSend = { _, _, _ in
            try session.signOut()
            try await session.signIn(email: "second@example.com", password: "fixture")
        }
        await session.sendVerification(to: "updated@example.com", password: "fixture")
        #expect(session.account?.email == "second@example.com")
        #expect(session.verification.replacement == nil && !session.sendingLink)
        auth.onRefresh = { _ in
            try session.signOut()
            return AuthenticatedAccount(id: "signed-in-account", email: "updated@example.com")
        }
        await session.refreshIdentity()
        #expect(session.account == nil && !session.emailUpdated)
    }
}
