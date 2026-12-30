import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func brandedDeliverySendsOnlyTokenAndOptionalNewAddress() async throws {
        for address in [nil, "new@example.test"] as [String?] {
            let client = BrandedVerificationDelivery { request in
                let url = try #require(request.url)
                #expect(url == APIClient.defaultBaseURL.appending(path: "account/send"))
                #expect(request.httpMethod == "POST")
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
                let body = try #require(request.httpBody)
                let fields = try JSONDecoder().decode([String: String].self, from: body)
                #expect(fields == (address.map { ["newEmail": $0] } ?? [:]))
                return (Data(), HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)!)
            }
            let result = try await client.send(token: "fixture", replacement: address)
            #expect(result == .sent)
        }
    }

    @Test
    func onlyExplicitlyUnavailableSendersDelegateToFirebase() async throws {
        for (status, json) in [(200, #"{"provider":"firebase"}"#), (404, #"{"error":{"code":"route_not_found"}}"#)] {
            let client = BrandedVerificationDelivery { request in
                (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
            let result = try await client.send(token: "fixture", replacement: nil)
            #expect(result == .useFirebase)
        }
    }

    @Test
    func brandedDeliveryRejectsInvalidSessionsAndHonoursFreePlanLimits() async {
        let cases: [(Int, VerificationFailure)] = [
            (401, .expiredSession), (403, .unavailable), (409, .duplicateEmail),
            (429, .throttled), (503, .unavailable), (302, .unavailable), (200, .unavailable), (404, .unavailable)
        ]
        for (status, expected) in cases {
            let client = BrandedVerificationDelivery { request in
                let body = Data(#"{"error":{"code":"invalid_operation"}}"#.utf8)
                return (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
            do {
                _ = try await client.send(token: "fixture", replacement: "next@example.test")
                Issue.record("Unexpected success")
            } catch {
                #expect(error as? VerificationFailure == expected)
            }
        }
    }
}
