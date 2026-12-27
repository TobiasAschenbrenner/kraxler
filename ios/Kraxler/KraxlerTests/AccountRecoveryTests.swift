import FirebaseAuth
import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func signInMessagesHideFirebaseDetails() {
        let cases: [(AuthErrorCode, String)] = [
            (.invalidCredential, "Incorrect email or password."),
            (.wrongPassword, "Incorrect email or password."),
            (.userNotFound, "Incorrect email or password."),
            (.emailAlreadyInUse, "This email is already in use."),
            (.invalidEmail, "Enter a valid email address."),
            (.weakPassword, "Use at least 15 characters."),
            (.networkError, "Check your internet connection."),
            (.tooManyRequests, "Too many attempts. Try again later.")
        ]
        for (code, message) in cases {
            let error = NSError(domain: AuthErrors.domain, code: code.rawValue,
                                userInfo: [NSLocalizedDescriptionKey: "private details"])
            #expect(CredentialFailure(error).localizedDescription == message)
        }
        #expect(CredentialFailure(AuthSessionError.signedOut).localizedDescription == "Something went wrong. Try again.")
    }

    @Test
    func onlyAnInterruptedChangeSuggestsAnAddressOnce() async throws {
        for explicit in [false, true] {
            let auth = AuthenticationClientSpy(account: AuthenticatedAccount(id: "one", email: "old@example.test"))
            let session = AuthSession(client: auth.client)
            var sent = 0
            auth.onSend = { _, _, password in
                #expect(password == nil)
                sent += 1
            }
            session.start()
            await session.sendVerification(to: "next@example.test", password: "")
            #expect(session.verificationError == .recentLogin)
            #expect(sent == 0)
            await session.sendVerification(to: "next@example.test")
            #expect(session.verificationError == nil)
            #expect(sent == 1)
            if explicit {
                try session.signOut()
            } else {
                auth.onRefresh = { _ in throw VerificationFailure.expiredSession }
                await session.refreshIdentity()
            }
            #expect(session.takeSignInSuggestion() == (explicit ? nil : "next@example.test"))
            #expect(session.takeSignInSuggestion() == nil)
        }
    }

    @Test
    func resetOnlySendsTrimmedAddressAndAcceptsQueuedResponse() async throws {
        let auth = AuthenticationClientSpy(account: nil)
        var addresses = [String]()
        auth.onReset = { email in addresses.append(email) }
        let session = AuthSession(client: auth.client)
        await #expect(throws: CredentialFailure.invalidEmail) {
            try await session.requestPasswordReset(email: "invalid@")
        }
        try await session.requestPasswordReset(email: " user@example.test ")
        #expect(addresses == ["user@example.test"])
        let responses: [(Int, VerificationFailure?)] = [(202, nil), (400, .invalidEmail),
                                  (429, .throttled), (503, .unavailable), (302, .unavailable)]
        for (status, failure) in responses {
            let client = BrandedVerificationDelivery { request in
                #expect(request.url == APIClient.defaultBaseURL.appending(path: "account/password-reset"))
                #expect(request.httpMethod == "POST")
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
                #expect(!request.httpShouldHandleCookies)
                let fields = try JSONDecoder().decode([String: String].self, from: request.httpBody!)
                #expect(fields == ["email": "user@example.test"])
                return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
            do {
                try await client.requestPasswordReset(email: "user@example.test")
                #expect(failure == nil)
            } catch {
                #expect(error as? VerificationFailure == failure)
            }
        }
    }
}
