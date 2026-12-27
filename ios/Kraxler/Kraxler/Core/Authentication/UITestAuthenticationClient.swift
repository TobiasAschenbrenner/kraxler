#if DEBUG
import Foundation

extension AuthenticationClient {
    static func uiTest(account: AuthenticatedAccount?) -> AuthenticationClient {
        let state = UITestAuthenticationState(account: account)
        return state.client
    }
}

@MainActor
private final class UITestAuthenticationState {
    private var account: AuthenticatedAccount?
    private var replacement: String?
    private var checks = 0
    private let newProvider = ProcessInfo.processInfo.arguments.contains("-ui-test-new-provider")
    private var observer: AuthenticationClient.AccountObserver?

    init(account: AuthenticatedAccount?) {
        self.account = account
    }

    var client: AuthenticationClient {
        AuthenticationClient(
            isConfigured: { true },
            observeAccount: { [self] observer in
                self.observer = observer
                observer(account)
                return { [weak self] in
                    self?.observer = nil
                }
            },
            signIn: { [self] email, _ in
                if ProcessInfo.processInfo.arguments.contains("-ui-test-invalid-login") {
                    throw CredentialFailure.incorrect
                }
                updateAccount(
                    AuthenticatedAccount(id: "ui-test-account", email: email)
                )
            },
            signInWithApple: { [self] _ in
                updateAccount(
                    AuthenticatedAccount(
                        id: "ui-test-apple-account",
                        email: "climber@icloud.com",
                        displayName: newProvider ? "Alex" : nil, provider: .apple
                    )
                )
                return newProvider ? "ui-test-apple-account" : nil
            },
            signInWithGoogle: { [self] _ in
                updateAccount(
                    AuthenticatedAccount(
                        id: "ui-test-google-account",
                        email: "climber@gmail.com",
                        displayName: newProvider ? "Alex" : nil, provider: .google
                    )
                )
                return newProvider ? "ui-test-google-account" : nil
            },
            createAccount: { [self] email, _ in
                if ProcessInfo.processInfo.arguments.contains("-ui-test-duplicate-email") {
                    throw CredentialFailure.inUse
                }
                let created = AuthenticatedAccount(id: "ui-test-account", email: email, emailVerified: false)
                updateAccount(created)
                return created
            },
            verification: EmailVerificationClient(
                send: { [self] _, address, password in
                    if ProcessInfo.processInfo.arguments.contains("-ui-test-reauth"), password == nil {
                        throw VerificationFailure.recentLogin
                    }
                    replacement = address
                    checks = 0
                },
                requestReset: { _ in },
                refresh: { [self] previous in
                    guard ProcessInfo.processInfo.arguments.contains("-ui-test-confirm-email"),
                          previous.requiresVerification || replacement != nil else { return previous }
                    if replacement != nil && ProcessInfo.processInfo.arguments.contains("-ui-test-email-revoked") {
                        throw VerificationFailure.expiredSession
                    }
                    checks += 1
                    guard checks >= 2 else { return previous }
                    let result = AuthenticatedAccount(id: previous.id, email: replacement ?? previous.email)
                    account = result
                    replacement = nil
                    return result
                }
            ),
            prepareDeletion: { [self] user in
                guard user.id == account?.id else { throw AuthSessionError.signedOut }
                if ProcessInfo.processInfo.arguments.contains("-ui-test-expired-deletion") {
                    throw VerificationFailure.expiredSession
                }
                return { [self] in
                    let flags = ProcessInfo.processInfo.arguments
                    if flags.contains("-ui-test-slow-deletion") { try await Task.sleep(for: .seconds(2)) }
                    if user.provider == .apple && flags.contains("-ui-test-apple-revoke-failure") {
                        return try await AuthenticationClient.finishAppleDeletion(
                            revoke: { throw VerificationFailure.unavailable },
                            deleteIdentity: { self.updateAccount(nil) }
                        )
                    }
                    updateAccount(nil)
                    return .deleted
                }
            },
            signOut: { [self] in
                updateAccount(nil)
            },
            idToken: { [self] _ in
                account == nil ? nil : "ui-test-token"
            }
        )
    }

    private func updateAccount(_ account: AuthenticatedAccount?) {
        self.account = account
        observer?(account)
    }
}
#endif
