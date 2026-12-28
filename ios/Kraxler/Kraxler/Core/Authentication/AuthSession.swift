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

    let profileIdentity: SessionProfileIdentity
    @ObservationIgnored private var returningPhoto: (photo: SessionProfileIdentity.SignInPhoto, expires: Date)?
    private let client: AuthenticationClient
    private var stopObservingAccount: (() -> Void)?

    init(client: AuthenticationClient, defaults: UserDefaults? = nil, profileDirectory: URL? = nil,
         now: @escaping () -> Date = { Date() }) {
        profileIdentity = SessionProfileIdentity(directory: profileDirectory)
        self.client = client
        self.defaults = defaults
        self.now = now
    }

    convenience init() {
        self.init(client: .firebase, defaults: .standard,
                  profileDirectory: URL.applicationSupportDirectory.appending(path: "PrivateProfilePhoto"))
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
            guard let self else { return }
            let restoring = configurationState == .loading
            configurationState = .ready
            receive(account)
            guard !deleting, let account,
                  defaults?.object(forKey: deletionKey(account.id)) != nil else { return }
            // An interrupted session (including older builds) signs out once.
            // A fresh, explicit sign-in must never resume or force deletion.
            if restoring {
                endUnconfirmedDeletion(account)
            } else {
                defaults?.removeObject(forKey: deletionKey(account.id))
            }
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
    private(set) var erasingAccount = false
    private(set) var deletionNotice: DeletionNotice?
    private(set) var disconnectHelp: AuthenticationClient.DeletionResult?

    enum DeletionNotice {
        case deleted, unconfirmed, localCleanupIncomplete

        var message: String {
            switch self {
            case .deleted: "Your account has been deleted."
            case .unconfirmed: "Couldn’t confirm deletion. Please try again."
            case .localCleanupIncomplete: "Account deleted. Some local data remains."
            }
        }
    }

    func dismissDeletionNotice() {
        deletionNotice = nil
    }

    private func deletionKey(_ id: String) -> String { "pendingDeletion.\(id)" }

    func cancelDeletionConfirmation() {
        guard !deleting else { return }
        showDeletion = false
    }

    private func endUnconfirmedDeletion(_ user: AuthenticatedAccount) {
        defaults?.removeObject(forKey: deletionKey(user.id))
        if identity?.id == user.id {
            do {
                try signOut(allowPhotoPreview: false)
            } catch {
                // Keep the marker so a failed keychain sign-out is retried at launch.
                defaults?.set(true, forKey: deletionKey(user.id))
                receive(nil)
            }
        }
        guard identity == nil else { return }
        signInSuggestion = user.provider == .password ? user.email : nil
        deletionNotice = .unconfirmed
    }

    func deleteAccount(
        _ user: AuthenticatedAccount, removeDownloads: Bool,
        prepareServer: (String) async throws -> Void,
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

        deleting = true
        defer {
            erasingAccount = false
            deleting = false
        }
        do {
            let finishDeletion = try await client.prepareDeletion(user)
            try checkAccount()

            // The UI and private sync leave the account immediately. Only the
            // deletion operations still need the original authenticated session.
            defaults?.set(true, forKey: deletionKey(user.id))
            erasingAccount = true
            showDeletion = false
            let background = DeletionBackgroundTime()
            defer { background.end() }
            try await DeletionRetry.run {
                try checkAccount()
                try await prepareServer(user.id)
            }
            try checkAccount()
            if user.provider != .apple {
                try await DeletionRetry.run {
                    try checkAccount()
                    try await eraseServerIdentity(user.id)
                }
                try checkAccount()
            }
            let result = try await finishDeletion()
            // The identity is gone. Keep local-only edits intact up to this point.
            defaults?.removeObject(forKey: deletionKey(user.id))
            if request == generation, account?.id == user.id { receive(nil) }
            if let defaults {
                ProfileStore.erasePreferences(for: user.id, from: defaults)
                defaults.removeObject(forKey: EmailVerificationState.key(user.id))
                defaults.removeObject(forKey: setupKey(user.id))
            }
            pendingSetup.remove(user.id)
            var notice = DeletionNotice.deleted
            do { try eraseLibrary(user.id) }
            catch { notice = .localCleanupIncomplete }
            // Shared downloads must never be removed for a replacement session.
            guard identity == nil else { return }
            if removeDownloads {
                do { try await eraseDownloads() }
                catch { notice = .localCleanupIncomplete }
            }
            guard identity == nil else { return }
            disconnectHelp = result == .deleted ? nil : result
            deletionNotice = notice
        } catch {
            if !erasingAccount && (error as? AuthenticationClientError == .cancelled || error is CancellationError) {
                showDeletion = false
                return
            }
            if request == generation || identity == nil {
                endUnconfirmedDeletion(user)
            }
            throw error
        }
    }

    func signOut(allowPhotoPreview: Bool = true) throws {
        guard client.isConfigured() else {
            throw AuthSessionError.notConfigured
        }

        // The account observer may clear the identity synchronously during sign-out.
        let preview = allowPhotoPreview && !deleting ? profileIdentity.signInPhoto : nil
        try client.signOut()
        needsSignIn = false
        signInSuggestion = nil
        receive(nil)
        if let preview {
            let lifetime: TimeInterval = 120
            returningPhoto = (preview, now().addingTimeInterval(lifetime))
            let signedOutGeneration = generation
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(lifetime))
                if self?.generation == signedOutGeneration { self?.returningPhoto = nil }
            }
        }
    }

    private func prepareForSignIn() {
        needsSignIn = true
        if let sent = verification.sentAt, (0..<3600).contains(now().timeIntervalSince(sent)) {
            signInSuggestion = verification.replacement
        }
    }

    private func receive(_ user: AuthenticatedAccount?) {
        // Consume once, even if a different or unverified account signs in.
        let preview = returningPhoto.flatMap { now() < $0.expires ? $0.photo : nil }
        if user != nil { returningPhoto = nil }
        profileIdentity.selectAccount(user?.requiresVerification == false ? user?.id : nil, preview: preview)
        if identity?.id != user?.id {
            generation += 1
            showDeletion = false
            if user != nil {
                deletionNotice = nil
                disconnectHelp = nil
            }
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
        guard let user = identity, !sendingLink, !deleting else { return }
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

/// Retry only the interrupted, repeatable step. Never replay a provider prompt,
/// one-use code, local cleanup or the complete sequence.
@MainActor
enum DeletionRetry {
    static func run(_ operation: () async throws -> Void) async throws {
        for delay in [650, 1_500] {
            try Task.checkCancellation()
            do {
                try await operation()
                return
            } catch where isTransient(error) {
                try await Task.sleep(for: .milliseconds(delay))
            }
        }
        try Task.checkCancellation()
        try await operation()
    }

    private static func isTransient(_ error: Error) -> Bool {
        switch error {
        case let APIClientError.httpStatus(code):
            [408, 409, 500, 502, 503, 504].contains(code)
        case VerificationFailure.offline: true
        case let error as URLError:
            [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost,
             .cannotFindHost, .dnsLookupFailed].contains(error.code)
        default: false
        }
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
