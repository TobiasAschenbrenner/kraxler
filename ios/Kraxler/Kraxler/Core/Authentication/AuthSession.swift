import AuthenticationServices
import Foundation
import Observation
import UIKit

struct AuthenticatedAccount: Equatable, Sendable {
    enum Provider: Equatable, Sendable {
        case password, apple, google
    }

    let id: String
    let email: String?
    var displayName: String? = nil
    var photoURL: URL? = nil
    var provider: Provider = .password
    var emailVerified = true

    var requiresVerification: Bool { provider == .password && !emailVerified }
}

enum AuthSessionError: Error {
    case notConfigured
    case signedOut
}

@MainActor
@Observable
final class AuthSession {
    enum ConfigurationState: Equatable {
        case loading
        case ready
        case notConfigured
    }

    // Keep an unverified Firebase identity out of the map, private cache and sync queue.
    private var identity: AuthenticatedAccount?
    // The provider listener can fire before its sign-in result tells us whether this is a new user.
    private var resolvingProvider = false
    var account: AuthenticatedAccount? {
        !resolvingProvider && identity?.requiresVerification == false ? identity : nil
    }
    private var pendingSetup: Set<String> = []
    private func setupKey(_ id: String) -> String { "pendingOnboarding.\(id)" }

    var needsOnboarding: Bool {
        guard let id = account?.id else { return false }
        return pendingSetup.contains(id)
    }

    private func beginOnboarding(for id: String) {
        pendingSetup.insert(id)
        defaults?.set(true, forKey: setupKey(id))
    }

    func finishOnboarding(for id: String) {
        guard id == account?.id else { return }
        defaults?.removeObject(forKey: setupKey(id))
        pendingSetup.remove(id)
    }

    var registration: AuthenticatedAccount? { identity?.requiresVerification == true ? identity : nil }
    private(set) var verification = EmailVerificationState()
    private(set) var sendingLink = false
    private(set) var verificationError: VerificationFailure?
    private(set) var emailUpdated = false
    private(set) var needsSignIn = false
    // A one-use suggestion for the next sign-in, never proof of a completed change.
    private var signInSuggestion: String?

    func takeSignInSuggestion() -> String? {
        defer { signInSuggestion = nil }
        return signInSuggestion
    }

    func requestPasswordReset(email: String) async throws {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard EmailVerificationState.isValidAddress(address) else { throw CredentialFailure.invalidEmail }
        guard client.isConfigured() else { throw CredentialFailure.unavailable }
        try await client.verification.requestReset(address)
    }
    private(set) var confirmingChange = false
    private var generation = 0
    private let defaults: UserDefaults?
    private let now: () -> Date
    private(set) var configurationState: ConfigurationState = .loading

    private let client: AuthenticationClient
    private var stopObservingAccount: (() -> Void)?

    init(client: AuthenticationClient, defaults: UserDefaults? = nil, now: @escaping () -> Date = { Date() }) {
        self.client = client
        self.defaults = defaults
        self.now = now
    }

    convenience init() {
        self.init(client: .firebase, defaults: .standard)
    }

    var isAuthenticated: Bool {
        account != nil
    }

    func start() {
        guard stopObservingAccount == nil else {
            return
        }

        guard client.isConfigured() else {
            configurationState = .notConfigured
            return
        }

        stopObservingAccount = client.observeAccount { [weak self] account in
            // Firebase can revoke a session as part of applying a new address.
            if account == nil, self?.verification.replacement != nil { self?.prepareForSignIn() }
            self?.receive(account)
            self?.configurationState = .ready
        }
    }

    func signIn(email: String, password: String) async throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        try await client.signIn(email, password)
    }

    func signInWithGoogle(presentingViewController: UIViewController) async throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        try await resolveProvider { try await client.signInWithGoogle(presentingViewController) }
    }

    func signInWithApple(presentationAnchor: ASPresentationAnchor) async throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        try await resolveProvider { try await client.signInWithApple(presentationAnchor) }
    }

    private func resolveProvider(_ signIn: () async throws -> String?) async throws {
        resolvingProvider = true
        defer { resolvingProvider = false }
        if let newID = try await signIn() { beginOnboarding(for: newID) }
    }

    func createAccount(email: String, password: String) async throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        guard AccountPasswordPolicy.accepts(password) else {
            throw AccountCreationError.passwordTooShort
        }

        let request = generation
        let created = try await client.createAccount(email, password)
        beginOnboarding(for: created.id)
        // The Firebase listener may arrive first. Never restore a signed-out identity.
        if generation == request { receive(created) }
        guard registration?.id == created.id else { return }
        await sendVerification()
    }

    var showDeletion = false
    private(set) var deleting = false
    private(set) var deletionProblem: DeletionProblem?
    private(set) var needsAppleDisconnect = false

    enum DeletionProblem {
        case signIn, unavailable, busy, offline, throttled, failed, signOut

        var message: String {
            switch self {
            case .signIn: "Please sign in again to delete your account."
            case .unavailable: "Account deletion is temporarily unavailable."
            case .busy: "A save is still in progress. Try again shortly."
            case .offline: "Check your internet connection."
            case .throttled: "Too many attempts. Try again later."
            case .failed: "Couldn’t delete your account. Please try again."
            case .signOut: "Couldn’t sign out. Try again."
            }
        }
    }

    func reportDeletionError(_ error: Error, for id: String) {
        guard account?.id == id else { return }
        switch error {
        case AuthenticationClientError.cancelled, is CancellationError: return
        case VerificationFailure.recentLogin, VerificationFailure.expiredSession:
            deletionProblem = .signIn
        case APIClientError.httpStatus(404), APIClientError.httpStatus(412):
            deletionProblem = .unavailable
        case APIClientError.httpStatus(409): deletionProblem = .busy
        case VerificationFailure.offline, is URLError: deletionProblem = .offline
        case VerificationFailure.throttled: deletionProblem = .throttled
        default: deletionProblem = .failed
        }
    }

    func leaveDeletion() {
        guard !deleting else { return }
        do { try signOutForDeletionRetry() }
        catch { deletionProblem = .signOut }
    }

    // nil means deletion hasn't been confirmed. Persist the download choice only,
    // never a password, token or provider authorization code.
    private(set) var pendingRemoval: Bool?
    private func deletionKey(_ id: String) -> String { "pendingDeletion.\(id)" }

    func cancelDeletionConfirmation() {
        guard !deleting, pendingRemoval == nil else { return }
        showDeletion = false
        deletionProblem = nil
    }

    func deleteAccount(
        _ user: AuthenticatedAccount, removeDownloads: Bool,
        eraseData: (String) async throws -> Void,
        eraseServerIdentity: (String) async throws -> Void,
        eraseLibrary: (String) throws -> Void,
        eraseDownloads: () async throws -> Void
    ) async throws {
        guard !deleting, user == account else { throw AuthSessionError.signedOut }
        let request = generation
        func checkAccount() throws {
            try Task.checkCancellation()
            guard request == generation, user.id == account?.id else { throw AuthSessionError.signedOut }
        }

        deletionProblem = nil
        deleting = true
        defer { deleting = false }
        let finishDeletion = try await client.prepareDeletion(user)
        try checkAccount()

        let wasPending = pendingRemoval != nil
        let removeLocalAreas = pendingRemoval ?? removeDownloads
        defaults?.set(removeLocalAreas, forKey: deletionKey(user.id))
        pendingRemoval = removeLocalAreas
        showDeletion = false
        // Keep the authenticated session for cleanup, but remove the map and
        // block new sign-ins until the original identity has been deleted.
        let background = DeletionBackgroundTime()
        defer { background.end() }
        do {
            try await eraseData(user.id)
        } catch where Self.canRetryErasure(error) {
            // A lost response may mean erasure already started. A rejected
            // retry must never reopen the map or resume pending writes.
            try await Task.sleep(for: .milliseconds(650))
            try checkAccount()
            do {
                try await eraseData(user.id)
            } catch APIClientError.httpStatus(401), APIClientError.authenticationRequired {
                throw VerificationFailure.expiredSession
            }
        } catch let error as APIClientError {
            // These responses are issued before erasure starts, including when
            // the backend is still awaiting its Firebase permission.
            let expired = error == .httpStatus(401) || error == .authenticationRequired
            guard expired || [.httpStatus(403), .httpStatus(404), .httpStatus(412)].contains(error) else {
                throw error
            }
            if !wasPending {
                defaults?.removeObject(forKey: deletionKey(user.id))
                if account?.id == user.id {
                    pendingRemoval = nil
                    showDeletion = true
                }
            }
            if expired { throw VerificationFailure.expiredSession }
            throw error
        }
        try checkAccount()
        try eraseLibrary(user.id)
        if let defaults {
            ProfileStore.erasePreferences(for: user.id, from: defaults)
            defaults.removeObject(forKey: EmailVerificationState.key(user.id))
        }
        finishOnboarding(for: user.id)
        if removeLocalAreas {
            try await eraseDownloads()
            try checkAccount()
        }
        // Keep the sign-in identity available for retry until cleanup is confirmed.
        if user.provider != .apple {
            do {
                try await eraseServerIdentity(user.id)
            } catch APIClientError.httpStatus(401), APIClientError.authenticationRequired {
                throw VerificationFailure.expiredSession
            }
        }
        try checkAccount()
        let result = try await finishDeletion()
        defaults?.removeObject(forKey: deletionKey(user.id))
        if account?.id == user.id { receive(nil) }
        // Firebase can sign out through its listener before delete() returns.
        if identity == nil { needsAppleDisconnect = result == .deletedNeedsAppleDisconnect }
    }

    private static func canRetryErasure(_ error: Error) -> Bool {
        switch error {
        case APIClientError.httpStatus(409), APIClientError.httpStatus(502),
             APIClientError.httpStatus(503), APIClientError.httpStatus(504): true
        case let error as URLError: [.networkConnectionLost, .cannotConnectToHost].contains(error.code)
        default: false
        }
    }

    func signOutForDeletionRetry() throws {
        let email = account?.provider == .password ? account?.email : nil
        try signOut()
        signInSuggestion = email
    }

    func signOut() throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        try client.signOut()
        needsSignIn = false
        signInSuggestion = nil
        receive(nil)
    }

    private func prepareForSignIn() {
        needsSignIn = true
        if let sent = verification.sentAt, (0..<3600).contains(now().timeIntervalSince(sent)) {
            signInSuggestion = verification.replacement
        }
    }

    private func receive(_ user: AuthenticatedAccount?) {
        if identity?.id != user?.id {
            generation += 1
            pendingRemoval = user.flatMap { defaults?.object(forKey: deletionKey($0.id)) as? Bool }
            showDeletion = false
            deletionProblem = nil
            if user != nil { needsAppleDisconnect = false }
            // Keep only an unexpired registration cooldown across sign-out. A
            // pending replacement address must never persist beyond the session.
            if let identity, !identity.requiresVerification || verification.remaining(at: now()) == 0 {
                defaults?.removeObject(forKey: EmailVerificationState.key(identity.id))
            }
            verification = EmailVerificationState.restore(for: user, defaults: defaults, now: now())
            sendingLink = false
            verificationError = nil
            emailUpdated = false
            confirmingChange = false
            if let user {
                if defaults?.bool(forKey: setupKey(user.id)) == true {
                    pendingSetup.insert(user.id)
                }
                needsSignIn = false
                signInSuggestion = nil
            }
        }
        if let user, let previous = identity, user.id == previous.id,
           user.email != previous.email || (previous.requiresVerification && !user.requiresVerification) {
            if user.email != previous.email && !user.requiresVerification { emailUpdated = true }
            generation += 1
            verification = EmailVerificationState()
            verificationError = nil
            sendingLink = false
            defaults?.removeObject(forKey: EmailVerificationState.key(user.id))
        }
        identity = user
    }

    func showChangeScreen(_ visible: Bool) {
        confirmingChange = visible
    }

    func clearEmailFeedback() {
        verificationError = nil
        emailUpdated = false
    }

    func sendVerification(to newAddress: String? = nil, password: String? = nil) async {
        guard let user = identity, user.provider == .password, !sendingLink,
              verification.remaining(at: now()) == 0 else { return }
        let replacement = newAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.requiresVerification {
            guard replacement == nil else { return }
        } else {
            guard let replacement, EmailVerificationState.isNewAddress(replacement, current: user.email) else {
                verificationError = .invalidEmail
                return
            }
            // nil uses the current session. An explicit challenge needs an answer.
            if password?.isEmpty == true {
                verificationError = .recentLogin
                return
            }
        }
        let request = generation
        sendingLink = true
        clearEmailFeedback()
        defer { if generation == request { sendingLink = false } }
        do {
            try await client.verification.send(user.id, replacement, password)
            guard request == generation else { return }
            verification = EmailVerificationState(replacement: replacement, sentAt: now())
            verification.save(for: user.id, defaults: defaults)
        } catch {
            guard request == generation else { return }
            handleVerificationError(error)
        }
    }

    func refreshIdentity() async {
        guard let user = identity, !sendingLink, !deleting, pendingRemoval == nil else { return }
        let request = generation
        do {
            let refreshed = try await client.verification.refresh(user)
            guard !Task.isCancelled, generation == request, refreshed.id == user.id else { return }
            receive(refreshed)
        } catch {
            // A network failure must not lock a verified user out of offline areas.
            guard !Task.isCancelled, generation == request,
                  error as? VerificationFailure == .expiredSession else { return }
            handleVerificationError(error)
        }
    }

    private func handleVerificationError(_ error: Error) {
        let failure = error as? VerificationFailure ?? .unavailable
        if failure == .expiredSession {
            prepareForSignIn()
            try? client.signOut()
            receive(nil)
        } else {
            verificationError = failure
        }
    }

    func idTokenIfAvailable() async throws -> String? {
        guard client.isConfigured() else {
            return nil
        }

        guard let id = account?.id else { return nil }
        let token = try await client.idToken(id)
        return account?.id == id ? token : nil
    }
}

enum AccountCreationError: LocalizedError {
    case passwordTooShort

    var errorDescription: String? {
        "Use at least \(AccountPasswordPolicy.minimumLength) characters."
    }
}

/// Give a confirmed deletion time to finish if the user switches apps.
/// Expiration leaves the existing per-account recovery marker intact.
@MainActor
private final class DeletionBackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Delete Kraxler account") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
