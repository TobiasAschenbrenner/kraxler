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
                        email: "climber@icloud.com"
                    )
                )
            },
            signInWithGoogle: { [self] _ in
                updateAccount(
                    AuthenticatedAccount(
                        id: "ui-test-google-account",
                        email: "climber@gmail.com"
                    )
                )
            },
            createAccount: { [self] email, _ in
                updateAccount(
                    AuthenticatedAccount(id: "ui-test-account", email: email)
                )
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
