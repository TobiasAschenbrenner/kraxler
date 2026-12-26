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
        try await client.send(verified.id, replacement, password)
        #expect(result.user.email == address)
        try await applyLink("VERIFY_AND_CHANGE_EMAIL")
        let changed = try await client.refresh(verified)
        #expect(changed.id == pending.id)
        #expect(changed.email == replacement)
        try auth.signOut()
        let login = try await auth.signIn(withEmail: replacement, password: password)
        #expect(login.user.uid == pending.id)
        let delete = try await AuthenticationClient.prepareFirebaseDeletion(
            AuthenticatedAccount(firebaseUser: login.user), password: password, auth: auth
        )
        try await delete()
        #expect(auth.currentUser == nil)
        let reused = try await auth.createUser(withEmail: replacement, password: password)
        #expect(reused.user.uid != pending.id)
        #expect(AuthenticatedAccount(firebaseUser: reused.user).requiresVerification)
        try await reused.user.delete()
    }
}
#endif
