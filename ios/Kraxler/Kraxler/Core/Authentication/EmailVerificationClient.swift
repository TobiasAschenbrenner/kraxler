import FirebaseAuth
import Foundation

extension AuthenticatedAccount {
    init(firebaseUser user: FirebaseAuth.User) {
        let providers = Set(user.providerData.map(\.providerID))
        let provider: Provider
        if providers.contains("password") {
            provider = .password
        } else if providers.contains("apple.com") {
            provider = .apple
        } else if providers.contains("google.com") {
            provider = .google
        } else {
            // An incomplete provider list must never bypass verification.
            provider = .password
        }
        let names = [user.displayName] + user.providerData.map(\.displayName)
        let suppliedName = names.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        self.init(
            id: user.uid, email: user.email, displayName: suppliedName,
            photoURL: user.photoURL ?? user.providerData.compactMap(\.photoURL).first,
            provider: provider, emailVerified: user.isEmailVerified
        )
    }
}

enum VerificationFailure: LocalizedError, Equatable {
    case recentLogin, wrongPassword, unavailable, invalidEmail, duplicateEmail, throttled, offline, expiredSession

    var errorDescription: String? {
        switch self {
        case .recentLogin: "Confirm your password to change your email."
        case .wrongPassword: "Incorrect password."
        case .invalidEmail: "Enter a valid email address."
        case .duplicateEmail: "That email can’t be used. Try a different address."
        case .throttled: "Too many attempts. Try again later."
        case .offline: "Check your internet connection."
        case .expiredSession: "Please sign in again."
        case .unavailable: "Something went wrong. Try again."
        }
    }

    init(_ error: Error) {
        let underlying = error as NSError
        guard underlying.domain == AuthErrors.domain else { self = .unavailable; return }
        switch AuthErrorCode(rawValue: underlying.code) {
        case .requiresRecentLogin: self = .recentLogin
        case .wrongPassword, .invalidCredential: self = .wrongPassword
        case .invalidEmail: self = .invalidEmail
        case .emailAlreadyInUse: self = .duplicateEmail
        case .tooManyRequests: self = .throttled
        case .networkError: self = .offline
        case .invalidUserToken, .userTokenExpired, .userDisabled, .userNotFound: self = .expiredSession
        default: self = .unavailable
        }
    }
}

@MainActor
struct EmailVerificationClient {
    let send: (_ id: String, _ replacement: String?, _ password: String?) async throws -> Void
    let requestReset: (_ email: String) async throws -> Void
    let refresh: (_ previous: AuthenticatedAccount) async throws -> AuthenticatedAccount

    static let firebase = forFirebase(branded: BrandedVerificationDelivery()) { Auth.auth().currentUser }

    static func forFirebase(
        branded: BrandedVerificationDelivery? = nil,
        userForSession: @escaping () -> FirebaseAuth.User?
    ) -> Self {
        func currentUser(_ id: String) throws -> FirebaseAuth.User {
            guard let user = userForSession(), user.uid == id else {
                throw VerificationFailure.expiredSession
            }
            return user
        }

        return EmailVerificationClient(
            send: { id, replacement, password in
                let user = try currentUser(id)
                do {
                    // Send with the existing session first. Only a recent-login
                    // challenge from the server or Firebase needs a credential.
                    if replacement != nil, let password {
                        guard !password.isEmpty, let email = user.email else {
                            throw VerificationFailure.recentLogin
                        }
                        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
                        _ = try await user.reauthenticate(with: credential)
                    }
                    if let branded {
                        let token = try await currentUser(id).getIDToken(forcingRefresh: true)
                        _ = try currentUser(id)
                        if try await branded.send(token: token, replacement: replacement) == .sent { return }
                    }
                    if let replacement {
                        try await currentUser(id).sendEmailVerification(beforeUpdatingEmail: replacement)
                    } else {
                        try await currentUser(id).sendEmailVerification()
                    }
                } catch let error as VerificationFailure { throw error }
                catch { throw VerificationFailure(error) }
            },
            requestReset: { email in
                guard let branded else { throw VerificationFailure.unavailable }
                try await branded.requestPasswordReset(email: email)
            },
            refresh: { previous in
                let user = try currentUser(previous.id)
                do {
                    try await user.reload()
                    let refreshed = AuthenticatedAccount(firebaseUser: user)
                    if previous.requiresVerification != refreshed.requiresVerification || previous.email != refreshed.email {
                        // The cached token may still carry the old email_verified claim.
                        _ = try await user.getIDToken(forcingRefresh: true)
                    }
                    return refreshed
                } catch { throw VerificationFailure(error) }
            }
        )
    }
}
