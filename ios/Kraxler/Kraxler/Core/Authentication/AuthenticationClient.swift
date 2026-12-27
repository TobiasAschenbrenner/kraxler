import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import Security
import UIKit

enum AuthenticationClientError: Error, Equatable {
    case cancelled
    case appleCredentialMissing
    case appleIDTokenInvalid
    case appleIDTokenMissing
    case googleClientIDMissing
    case googleIDTokenMissing
}

@MainActor
struct AuthenticationClient {
    typealias AccountObserver = @MainActor (AuthenticatedAccount?) -> Void

    let isConfigured: () -> Bool
    let observeAccount: (@escaping AccountObserver) -> () -> Void
    let signIn: (_ email: String, _ password: String) async throws -> Void
    // Return the new UID only when Firebase created an account during this sign-in.
    let signInWithApple: (_ presentationAnchor: ASPresentationAnchor) async throws -> String?
    let signInWithGoogle: (_ presentingViewController: UIViewController) async throws -> String?
    let createAccount: (_ email: String, _ password: String) async throws -> AuthenticatedAccount
    let verification: EmailVerificationClient
    // A one-use operation bound to the verified current identity.
    enum DeletionResult: Equatable {
        case deleted
        case deletedNeedsAppleDisconnect
        case deletedNeedsGoogleDisconnect
    }
    typealias FinishDeletion = @MainActor () async throws -> DeletionResult
    let prepareDeletion: (AuthenticatedAccount) async throws -> FinishDeletion
    let signOut: () throws -> Void
    let idToken: (_ accountID: String?) async throws -> String?
}

extension AuthenticationClient {
    static let firebase = AuthenticationClient(
        isConfigured: {
            FirebaseApp.app() != nil
        },
        observeAccount: { observer in
            let handle = Auth.auth().addStateDidChangeListener { _, user in
                Task { @MainActor in
                    guard user?.uid == Auth.auth().currentUser?.uid else { return }
                    observer(user.map { AuthenticatedAccount(firebaseUser: $0) })
                }
            }

            return {
                Auth.auth().removeStateDidChangeListener(handle)
            }
        },
        signIn: { email, password in
            try await Auth.auth().signIn(withEmail: email, password: password)
        },
        signInWithApple: { presentationAnchor in
            let (credential, _) = try await appleCredential(presentationAnchor)
            let signedIn = try await Auth.auth().signIn(with: credential)
            return signedIn.additionalUserInfo?.isNewUser == true ? signedIn.user.uid : nil
        },
        signInWithGoogle: { presentingViewController in
            let credential = try await googleCredential(presentingViewController)
            let signedIn = try await Auth.auth().signIn(with: credential)
            return signedIn.additionalUserInfo?.isNewUser == true ? signedIn.user.uid : nil
        },
        createAccount: { email, password in
            let result = try await Auth.auth().createUser(withEmail: email, password: password)
            return AuthenticatedAccount(firebaseUser: result.user)
        },
        verification: .firebase,
        prepareDeletion: { account in
            try await prepareFirebaseDeletion(account, auth: Auth.auth())
        },
        signOut: {
            GIDSignIn.sharedInstance.signOut()
            try Auth.auth().signOut()
        },
        idToken: { accountID in
            guard let user = Auth.auth().currentUser, user.uid == accountID else {
                return nil
            }

            return try await user.getIDToken()
        }
    )

    private static func appleCredential(_ presentationAnchor: ASPresentationAnchor) async throws -> (AuthCredential, Data?) {
        let nonce = try AppleSignInNonce.make()
        let coordinator = AppleSignInCoordinator(
            presentationAnchor: presentationAnchor,
            nonce: nonce
        )
        let appleCredential = try await coordinator.authorize()

        guard let identityToken = appleCredential.identityToken else {
            throw AuthenticationClientError.appleIDTokenMissing
        }

        guard let idToken = String(data: identityToken, encoding: .utf8) else {
            throw AuthenticationClientError.appleIDTokenInvalid
        }

        let credential = OAuthProvider.appleCredential(
            withIDToken: idToken,
            rawNonce: nonce,
            fullName: appleCredential.fullName
        )
        return (credential, appleCredential.authorizationCode)
    }

    private static func googleCredential(_ presentingViewController: UIViewController) async throws -> AuthCredential {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthenticationClientError.googleClientIDMissing
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(
                withPresenting: presentingViewController
            )
        } catch let error as GIDSignInError where error.code == .canceled {
            throw AuthenticationClientError.cancelled
        }

        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthenticationClientError.googleIDTokenMissing
        }

        return GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
    }

    static func prepareFirebaseDeletion(
        _ account: AuthenticatedAccount, auth: Auth
    ) async throws -> FinishDeletion {
        func currentUser() throws -> FirebaseAuth.User {
            guard let user = auth.currentUser, user.uid == account.id else {
                throw VerificationFailure.expiredSession
            }
            return user
        }

        let owner = try currentUser()
        switch account.provider {
        case .password, .google:
            // Firebase Admin removes the identity after preparation. Calling user.delete()
            // on this device would impose Firebase's recent-login requirement again.
            let googleID = owner.providerData.first { $0.providerID == "google.com" }?.uid
            return {
                if let active = auth.currentUser {
                    guard active.uid == account.id else { throw AuthSessionError.signedOut }
                    try auth.signOut()
                }
                guard account.provider == .google else { return .deleted }
                let google = GIDSignIn.sharedInstance
                return await finishGoogleDeletion(
                    expectedID: googleID,
                    currentID: { google.currentUser?.userID },
                    restore: {
                        guard let clientID = FirebaseApp.app()?.options.clientID,
                              google.hasPreviousSignIn() else { return }
                        google.configuration = GIDConfiguration(clientID: clientID)
                        _ = try await google.restorePreviousSignIn()
                    },
                    disconnect: { try await google.disconnect() },
                    signOut: { google.signOut() }
                )
            }
        case .apple:
            guard let window = UIApplication.shared.kraxlerKeyWindow else { throw VerificationFailure.unavailable }
            let (apple, code) = try await appleCredential(window)
            do {
                _ = try await currentUser().reauthenticate(with: apple)
                _ = try await currentUser().getIDTokenResult(forcingRefresh: true)
            } catch let error as VerificationFailure { throw error }
            catch { throw VerificationFailure(error) }
            return {
                _ = try currentUser()
                return try await finishAppleDeletion(revoke: {
                    guard let code, let value = String(data: code, encoding: .utf8), !value.isEmpty else {
                        throw AuthenticationClientError.appleCredentialMissing
                    }
                    try await auth.revokeToken(withAuthorizationCode: value)
                }, deleteIdentity: {
                    let user = try currentUser()
                    do { try await user.delete() }
                    catch { throw VerificationFailure(error) }
                })
            }
        }
    }

    // Google disconnect needs the original SDK session. It revokes access and
    // signs out in one operation. A restored session may belong to another person.
    static func finishGoogleDeletion(
        expectedID: String?, currentID: () -> String?, restore: () async throws -> Void,
        disconnect: () async throws -> Void, signOut: () -> Void
    ) async -> DeletionResult {
        guard let expectedID, !expectedID.isEmpty else { return .deletedNeedsGoogleDisconnect }
        do {
            if currentID() == nil { try await restore() }
            guard currentID() == expectedID else { return .deletedNeedsGoogleDisconnect }
            try await disconnect()
            return .deleted
        } catch {
            if currentID() == expectedID { signOut() }
            return .deletedNeedsGoogleDisconnect
        }
    }

    // Only called after fresh Apple reauthentication and confirmed server preparation.
    // If Firebase cannot revoke the Apple grant, still delete the Firebase user
    // and explain the manual disconnect (Apple TN3194). Never mask a failed delete.
    static func finishAppleDeletion(
        revoke: () async throws -> Void, deleteIdentity: () async throws -> Void
    ) async throws -> DeletionResult {
        var result = DeletionResult.deleted
        do {
            try await revoke()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            result = .deletedNeedsAppleDisconnect
        }
        // The authorization code above is single-use. Only retry identity removal.
        try await DeletionRetry.run(deleteIdentity)
        return result
    }
}

private enum AppleSignInNonce {
    static func make(length: Int = 32) throws -> String {
        precondition(length > 0)

        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length

        while remainingLength > 0 {
            var randomBytes = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)

            guard status == errSecSuccess else {
                throw NSError(
                    domain: NSOSStatusErrorDomain,
                    code: Int(status)
                )
            }

            for randomByte in randomBytes where remainingLength > 0 {
                if randomByte < characters.count {
                    result.append(characters[Int(randomByte)])
                    remainingLength -= 1
                }
            }
        }

        return result
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

@MainActor
private final class AppleSignInCoordinator: NSObject,
    ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    private let presentationAnchor: ASPresentationAnchor
    private let nonce: String
    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    private var authorizationController: ASAuthorizationController?

    init(presentationAnchor: ASPresentationAnchor, nonce: String) {
        self.presentationAnchor = presentationAnchor
        self.nonce = nonce
    }

    func authorize() async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleSignInNonce.sha256(nonce)

            let controller = ASAuthorizationController(authorizationRequests: [request])
            authorizationController = controller
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        presentationAnchor
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            finish(throwing: AuthenticationClientError.appleCredentialMissing)
            return
        }

        finish(returning: credential)
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        if let authorizationError = error as? ASAuthorizationError,
           authorizationError.code == .canceled {
            finish(throwing: AuthenticationClientError.cancelled)
        } else {
            finish(throwing: error)
        }
    }

    private func finish(returning credential: ASAuthorizationAppleIDCredential) {
        continuation?.resume(returning: credential)
        clearRequest()
    }

    private func finish(throwing error: Error) {
        continuation?.resume(throwing: error)
        clearRequest()
    }

    private func clearRequest() {
        continuation = nil
        authorizationController = nil
    }
}
