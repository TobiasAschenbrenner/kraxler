import Foundation

/// The app never receives a Resend credential or a confirmation link.
struct BrandedVerificationDelivery {
    enum Result { case sent, useFirebase }
    private struct Provider: Decodable { let provider: String }
    private struct Payload: Encodable { let newEmail: String? }
    private struct Failure: Decodable {
        struct Detail: Decodable { let code: String }
        let error: Detail
    }

    private let transport: (URLRequest) async throws -> (Data, URLResponse)

    init(transport: @escaping (URLRequest) async throws -> (Data, URLResponse) = {
        try await URLSession.shared.data(for: $0, delegate: NoRedirect())
    }) {
        self.transport = transport
    }

    func requestPasswordReset(email: String) async throws {
        var request = makeRequest(path: "account/password-reset")
        request.httpBody = try JSONEncoder().encode(["email": email])
        do {
            let (_, response) = try await transport(request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 202: return
            case 400: throw VerificationFailure.invalidEmail
            case 429: throw VerificationFailure.throttled
            default: throw VerificationFailure.unavailable
            }
        } catch is URLError {
            throw VerificationFailure.offline
        }
    }

    func send(token: String, replacement: String?) async throws -> Result {
        var request = makeRequest(path: "account/send")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(Payload(newEmail: replacement))

        do {
            let (data, response) = try await transport(request)
            guard let http = response as? HTTPURLResponse else { throw VerificationFailure.unavailable }
            switch http.statusCode {
            case 204: return .sent
            case 200 where (try? JSONDecoder().decode(Provider.self, from: data))?.provider == "firebase":
                return .useFirebase
            // The currently deployed API predates the delivery route.
            case 404 where (try? JSONDecoder().decode(Failure.self, from: data))?.error.code == "route_not_found":
                return .useFirebase
            case 400: throw VerificationFailure.invalidEmail
            case 401: throw VerificationFailure.expiredSession
            case 403:
                let detail = try? JSONDecoder().decode(Failure.self, from: data)
                throw detail?.error.code == "recent_login" ? VerificationFailure.recentLogin : .unavailable
            case 409: throw VerificationFailure.duplicateEmail
            case 429: throw VerificationFailure.throttled
            default: throw VerificationFailure.unavailable
            }
        } catch is URLError {
            throw VerificationFailure.offline
        }
    }

    private func makeRequest(path: String) -> URLRequest {
        let endpoint = APIClient.defaultBaseURL.appending(path: path)
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        nonisolated func urlSession(
            _ session: URLSession, task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
