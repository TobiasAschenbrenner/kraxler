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
                updateAccount(
                    AuthenticatedAccount(id: "ui-test-account", email: email)
                )
            },
            signInWithApple: { [self] _ in
                updateAccount(
                    AuthenticatedAccount(
                        id: "ui-test-apple-account",
                        email: "climber@icloud.com", provider: .apple
                    )
                )
            },
            signInWithGoogle: { [self] _ in
                updateAccount(
                    AuthenticatedAccount(
                        id: "ui-test-google-account",
                        email: "climber@gmail.com", provider: .google
                    )
                )
            },
            createAccount: { [self] email, _ in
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
                refresh: { [self] previous in
                    guard ProcessInfo.processInfo.arguments.contains("-ui-test-confirm-email"),
                          previous.requiresVerification || replacement != nil else { return previous }
                    checks += 1
                    guard checks >= 2 else { return previous }
                    let result = AuthenticatedAccount(id: previous.id, email: replacement ?? previous.email)
                    account = result
                    replacement = nil
                    return result
                }
            ),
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
