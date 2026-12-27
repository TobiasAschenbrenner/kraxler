#if targetEnvironment(simulator)
import FirebaseAuth
import FirebaseCore
import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    /// A named, disposable Firebase application keeps the simulator's default session untouched.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KRAXLER_AUTH_EMULATOR"] == "1"))
    func firebaseRegistrationAndEmailChange() async throws {
        let options = FirebaseOptions(googleAppID: "1:123456789:ios:123456abcdef", gcmSenderID: "123456789")
        options.apiKey = "demo-key"
        options.projectID = "demo-kraxler-phase15"
        let name = "Test" + UUID().uuidString
        FirebaseApp.configure(name: name, options: options)
        let app = try #require(FirebaseApp.app(name: name))
        let auth = Auth.auth(app: app)
        auth.useEmulator(withHost: "127.0.0.1", port: 9515)
        let address = UUID().uuidString.lowercased() + "@example.test"
        let replacement = "updated-" + address
        let password = UUID().uuidString
        let client = EmailVerificationClient.forFirebase { auth.currentUser }
        let result = try await auth.createUser(withEmail: address, password: password)
        defer { try? auth.signOut() }

        func applyLink(_ type: String) async throws {
            struct Inbox: Decodable {
                struct Link: Decodable {
                    let email: String
                    let requestType: String
                    let oobCode: String
                }
                let oobCodes: [Link]
            }
            let url = try #require(URL(string: "http://127.0.0.1:9515/emulator/v1/projects/demo-kraxler-phase15/oobCodes"))
            let (data, _) = try await URLSession.shared.data(from: url)
            let links = try JSONDecoder().decode(Inbox.self, from: data).oobCodes
            let link = try #require(links.last { $0.requestType == type && [address, replacement].contains($0.email) })
            try await auth.applyActionCode(link.oobCode)
        }

        let pending = AuthenticatedAccount(firebaseUser: result.user)
        #expect(pending.requiresVerification)
        try await client.send(pending.id, nil, nil)
        try await applyLink("VERIFY_EMAIL")
        let verified = try await client.refresh(pending)
        #expect(!verified.requiresVerification)
        let claims = try await result.user.getIDTokenResult()
        #expect(claims.claims["email_verified"] as? Bool == true)
        try await client.send(verified.id, replacement, nil)
        #expect(result.user.email == address)
        try await applyLink("VERIFY_AND_CHANGE_EMAIL")
        let changed = try await client.refresh(verified)
        #expect(changed.id == pending.id)
        #expect(changed.email == replacement)
        try auth.signOut()
        let login = try await auth.signIn(withEmail: replacement, password: password)
        #expect(login.user.uid == pending.id)
        let finish = try await AuthenticationClient.prepareFirebaseDeletion(
            AuthenticatedAccount(firebaseUser: login.user), auth: auth
        )
        // Simulate the server deleting this disposable account while the phone
        // still holds its local sign-in. The app must only sign out from here.
        let endpoint = try #require(URL(string: "http://127.0.0.1:9515/identitytoolkit.googleapis.com/v1/accounts:delete?key=demo"))
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = try await login.user.getIDToken()
        request.httpBody = try JSONEncoder().encode(["idToken": token])
        let (_, deletion) = try await URLSession.shared.data(for: request)
        try #require((deletion as? HTTPURLResponse)?.statusCode == 200)
        #expect(try await finish() == .deleted)
        #expect(auth.currentUser == nil)
        let reused = try await auth.createUser(withEmail: replacement, password: password)
        #expect(reused.user.uid != pending.id)
        #expect(AuthenticatedAccount(firebaseUser: reused.user).requiresVerification)
        // Exercise the real Firebase deletion call with an unavailable Apple
        // revocation service. No real Apple account or credential is used.
        let outcome = try await AuthenticationClient.finishAppleDeletion(
            revoke: { throw VerificationFailure.unavailable },
            deleteIdentity: { try await reused.user.delete() }
        )
        #expect(outcome == .deletedNeedsAppleDisconnect)
        #expect(auth.currentUser == nil)
        let fresh = try await auth.createUser(withEmail: replacement, password: password)
        #expect(fresh.user.uid != reused.user.uid)
        try await fresh.user.delete()
    }
}
#endif
