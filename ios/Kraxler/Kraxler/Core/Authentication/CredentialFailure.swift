import FirebaseAuth
import Foundation

enum CredentialFailure: LocalizedError, Equatable, CaseIterable {
    case incorrect, inUse, invalidEmail, shortPassword, offline, throttled, unavailable

    init(_ error: Error) {
        if let failure = error as? Self { self = failure; return }
        if case AccountCreationError.passwordTooShort = error { self = .shortPassword; return }
        if let failure = error as? VerificationFailure {
            switch failure {
            case .invalidEmail: self = .invalidEmail
            case .throttled: self = .throttled
            case .offline: self = .offline
            default: self = .unavailable
            }
            return
        }
        let ns = error as NSError
        guard ns.domain == AuthErrors.domain else { self = .unavailable; return }
        switch AuthErrorCode(rawValue: ns.code) {
        case .wrongPassword, .invalidCredential, .userNotFound: self = .incorrect
        case .emailAlreadyInUse: self = .inUse
        case .invalidEmail: self = .invalidEmail
        case .weakPassword: self = .shortPassword
        case .networkError: self = .offline
        case .tooManyRequests: self = .throttled
        default: self = .unavailable
        }
    }

    var errorDescription: String? {
        switch self {
        case .incorrect: "Incorrect email or password."
        case .inUse: "This email is already in use."
        case .invalidEmail: "Enter a valid email address."
        case .shortPassword: "Use at least \(AccountPasswordPolicy.minimumLength) characters."
        case .offline: "Check your internet connection."
        case .throttled: "Too many attempts. Try again later."
        case .unavailable: "Something went wrong. Try again."
        }
    }
}
