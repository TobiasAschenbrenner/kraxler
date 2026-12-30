#if DEBUG
    import Foundation
    import UIKit

    // Deterministic content for UI verification. Release builds never include this transport.
    extension APIClient {
        static func uiTestCapture(authTokenProvider: @escaping AuthTokenProvider) -> APIClient {
            return APIClient(
                baseURL: URL(string: "http://localhost:3000")!,
                session: uiTestCaptureSession(),
                authTokenProvider: authTokenProvider
            )
        }

        static func uiTestCaptureSession() -> URLSession {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CaptureURLProtocol.self]
            return URLSession(configuration: configuration)
        }
    }

    nonisolated private final class CaptureURLProtocol: URLProtocol, @unchecked Sendable {
        private static let fixtures = CaptureFixtures()
        fileprivate static let topoImage = Data(
            base64Encoded:
                "iVBORw0KGgoAAAANSUhEUgAAAFAAAAA8CAIAAAB+RarbAAAA5ElEQVR4nO3YwQ2DQAxEUYpIsdSwpaS1NJFDpCgCbBDKjGPyV3scrf0uCM00B2cE52D+dn+8ruj90/kJMOCzA3IzYMDtwLkZsAssHfwG+2FRXgtOzIABNwWPj08XYMDXAG+ay8Cewes/EDUsygOWLbQwAwbcHbwwAwYsApsHl7eZgAF/faHaNhMwYMVChfXt/4GlsChf2FfXgBMzYMBNwaOozQQMWAfeNMvBHliU99e3gL3gtRkw4O7g2dtmAr482AlL8rY2EzBgD3jXDBhwO3BuBnwWXAKL8oa++rfAiRkw4GP5J3pWcNGS+ivzAAAAAElFTkSuQmCC"
        )!

        // A tall second photo makes cropping and changes in gallery height visible in tests.
        fileprivate static let portraitTopo: Data = {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 96, height: 160), format: format).pngData { drawing in
                let context = drawing.cgContext
                context.setFillColor(UIColor.darkGray.cgColor)
                context.fill(CGRect(x: 0, y: 0, width: 96, height: 160))
                context.setStrokeColor(UIColor.yellow.cgColor)
                context.setLineWidth(4)
                context.addLines(between: [CGPoint(x: 48, y: 154), CGPoint(x: 74, y: 90),
                                           CGPoint(x: 35, y: 50), CGPoint(x: 48, y: 6)])
                context.strokePath()
            }
        }()

        override class func canInit(with request: URLRequest) -> Bool {
            request.url?.host == "localhost"
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            do {
                let isTopo = request.url?.path == "/test-topo.png"
                let data: Data
                if isTopo {
                    data = Self.topoImage
                } else {
                    let body = try Self.fixtures.response(for: request)
                    var response: [String: Any] = ["data": body]
                    if request.url?.path == "/api/v1/me/profile" {
                        response["supportsPreferences"] = true
                        response["supportsAccountDeletion"] = true
                    }
                    data = try JSONSerialization.data(withJSONObject: response)
                }
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: 200, httpVersion: nil,
                    headerFields: ["Content-Type": isTopo ? "image/png" : "application/json"])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    nonisolated private final class CaptureFixtures: @unchecked Sendable {
        private let lock = NSLock()
        private var climbLog = UITestClimbLog()
        private var failDeletionOnce = ProcessInfo.processInfo.arguments.contains("-ui-test-fail-deletion-once")
        private var failProfileOnce = ProcessInfo.processInfo.arguments.contains("-ui-test-fail-profile-once")
        private var profile: [String: Any] = [
            "displayName": ProcessInfo.processInfo.arguments.contains("-ui-test-new-provider")
                || ProcessInfo.processInfo.arguments.contains("-ui-test-setup-relaunch")
                ? NSNull() as Any : "Tobias Aschenbrenner",
            "avatarBase64": ProcessInfo.processInfo.arguments.contains("-ui-test-profile-photo")
                ? CaptureURLProtocol.topoImage.base64EncodedString() as Any : NSNull(),
            "usesDefaultAvatar": false,
        ]

        private static var cuvierName: String {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-ui-test-wrapped-area") { return "Richard-Wagner-Fels" }
            if arguments.contains("-ui-test-long-area-name") { return "Cuvier — Secteur de la Marie-Rose" }
            return "Cuvier"
        }

        private let areas: [[String: Any]] = [
            [
                "id": "cuvier", "type": "climbingArea",
                "name": CaptureFixtures.cuvierName,
                "location": ["type": "Point", "coordinates": [2.63823, 48.44704]],
            ],
            [
                "id": "roethelfels", "name": "Röthelfels", "type": "climbingArea",
                "location": ["type": "Point", "coordinates": [11.301, 49.79]],
            ],
        ]

        // Synthetic points are confined to the marker interaction test.
        private var markerTest: Bool { ProcessInfo.processInfo.arguments.contains("-ui-test-markers") }

        private var mapAreas: [[String: Any]] {
            if ProcessInfo.processInfo.arguments.contains("-ui-test-edge-fan") {
                return (0..<48).map { index in
                    let longitude = index == 0 ? 6.9 : 7.9
                    return ["id": "edge-\(index)", "name": "Area \(index)", "type": "climbingArea",
                            "location": ["type": "Point", "coordinates": [longitude, 51.25]]]
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-ui-test-deep-fan") {
                return [9.700, 9.709, 9.718].enumerated().map { index, longitude in
                    ["id": "deep-\(index)", "name": "Crag \(index)", "type": "climbingArea",
                     "location": ["type": "Point", "coordinates": [longitude, 45.55]]]
                }
            }
            guard markerTest else { return areas }
            func group(_ name: String, longitude: Double, count: Int) -> [[String: Any]] {
                (0..<count).map { index in
                    ["id": count == 1 ? name : "\(name)-\(index)", "name": name, "type": "climbingArea",
                     "location": ["type": "Point", "coordinates": [longitude, 48.44704]]]
                }
            }
            let largeFan = ProcessInfo.processInfo.arguments.contains("-ui-test-large-fan")
            return areas + group("neighbor", longitude: 2.63741, count: 1)
                + group("west", longitude: 2.63173, count: largeFan ? 349 : 5)
                + group("east", longitude: 2.64473, count: 12)
        }

        private var mapRoutes: [[String: Any]] {
            var entries = routes
            if markerTest, ProcessInfo.processInfo.arguments.contains("-ui-test-long-marker-list") {
                entries += (1...14).map { route("long-\($0)", "Traverse \($0)", "6A", 22, "slab", 4) }
            }
            return entries.compactMap { original in
                guard let parent = original["areaId"] as? String else { return nil }
                return ["climbingAreaId": parent, "route": original]
            }
        }

        private var routes: [[String: Any]] {
            [
                route("marie-rose", ProcessInfo.processInfo.arguments.contains("-ui-test-long-name")
                    ? "La Marie-Rose par la traversée de Cuvier" : "La Marie-Rose", "6A", 22, "overhang", 5),
                route("dernier-jeu", "Le Dernier Jeu", "6A", 22, "slab", 4),
                route("scampi-fritti", "Scampi Fritti", "6C", 26, "vertical", 5),
                route("dalle-marbre", "La Dalle de Marbre", "6C+", 27, "slab", 6),
                [
                    "id": "fight-gravity", "areaId": "roethelfels", "name": "Fight Gravity",
                    "location": ["type": "Point", "coordinates": [11.301, 49.79]],
                    "discipline": "sport", "grade": ["system": "uiaa", "value": "7−", "rank": 14],
                    "styles": ["vertical"], "lengthMeters": 24, "pitches": 1,
                ],
            ]
        }

        private func route(
            _ id: String, _ name: String, _ grade: String, _ rank: Int,
            _ style: String, _ length: Int
        ) -> [String: Any] {
            var result: [String: Any] = [
                "id": id, "areaId": "cuvier", "name": name,
                "location": ["type": "Point", "coordinates": [2.63823, 48.44704]],
                "discipline": "bouldering",
                "grade": ["system": "fontainebleau", "value": grade, "rank": rank],
                "styles": [style], "lengthMeters": length, "pitches": 1,
                "description": String(
                    repeating: "A historic, slightly overhanging problem with polished holds. ",
                    count: ProcessInfo.processInfo.arguments.contains("-ui-test-long-route") ? 28 : 1
                ).trimmingCharacters(in: .whitespaces),
                "topos": topos(for: id),
            ]
            if id == "marie-rose", ProcessInfo.processInfo.arguments.contains("-ui-test-many-route-styles") {
                result["styles"] = ClimbingRoute.Style.allCases.map(\.rawValue)
            }
            if markerTest {
                let longitude = id == "marie-rose" ? 2.63780 : 2.63865
                result["location"] = ["type": "Point", "coordinates": [longitude, 48.44704]]
                result["locationPrecision"] = "route"
            }
            return result
        }

        private func topos(for id: String) -> [[String: Any]] {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-ui-test-gallery") {
                let numbers: [String] = switch id {
                case "marie-rose": ["14", "14", "14"]
                case "dernier-jeu": ["14", "15", "16", "17"]
                case "scampi-fritti": ["16"]
                default: []
                }
                return numbers.enumerated().map { index, number in
                    let image = index == 1 ? CaptureURLProtocol.portraitTopo : CaptureURLProtocol.topoImage
                    return [
                        "id": "\(id)-\(index)",
                        "imageUrl": "data:image/png;base64," + image.base64EncodedString(),
                        "routeNumber": number, "pixelWidth": index == 1 ? 96 : 80, "pixelHeight": index == 1 ? 160 : 60,
                    ]
                }
            }
            guard id == "marie-rose", arguments.contains("-ui-test-offline") else { return [] }
            return [[
                "id": "test-topo", "imageUrl": "https://localhost/test-topo.png",
                "routeNumber": "11", "pixelWidth": 80, "pixelHeight": 60,
            ]]
        }

        func response(for request: URLRequest) throws -> Any {
            try lock.withLock {
                let path = request.url!.path
                if path == "/api/v1/me/account", request.httpMethod == "DELETE" {
                    climbLog = UITestClimbLog()
                    profile = ["usesDefaultAvatar": false]
                    return ["identityDeleted": true]
                }
                if ["/api/v1/me/account/prepare-apple", "/api/v1/me/account/prepare"].contains(path),
                   request.httpMethod == "POST" {
                    if failDeletionOnce {
                        failDeletionOnce = false
                        throw URLError(.notConnectedToInternet)
                    }
                    return ["prepared": true]
                }
                if path == "/api/v1/me/profile/preferences", request.httpMethod == "PUT" {
                    let update: [String: Any] = try request.fixtureBody()
                    profile["preferences"] = update
                    return update
                }
                if path == "/api/v1/me/profile" {
                    if request.httpMethod == "PUT" {
                        if failProfileOnce {
                            failProfileOnce = false
                            throw URLError(.notConnectedToInternet)
                        }
                        let update: [String: Any] = try request.fixtureBody()
                        profile.merge(update) { _, value in value }
                    }
                    return profile
                }
                if path == "/api/v1/areas" { return mapAreas }
                if path == "/api/v1/map-routes" { return mapRoutes }
                if path.hasSuffix("/routes"), path.contains("/areas/") {
                    let areaID = String(path.split(separator: "/")[3])
                    var matches = routes.filter { ($0["areaId"] as? String) == areaID }
                    if areaID == "cuvier" {
                        let arguments = ProcessInfo.processInfo.arguments
                        let extra = arguments.contains("-ui-test-wrapped-area") ? 6
                            : arguments.contains("-ui-test-long-area") ? 18 : 0
                        matches += (0..<extra).map { route("long-\($0 + 1)", "Traverse \($0 + 1)", "6A", 22, "slab", 4) }
                    }
                    return matches
                }
                if path == "/api/v1/me/routes" {
                    if ProcessInfo.processInfo.arguments.contains("-ui-test-empty-library") { return [] }
                    var library = routes
                    if ProcessInfo.processInfo.arguments.contains("-ui-test-long-library") {
                        for i in 1...18 {
                            let id = "saved-\(i)"
                            climbLog.seedLibraryRoute(id)
                            library.append(route(id, "Traverse \(i)", "6A", 22, "slab", 4))
                        }
                    }
                    return climbLog.entries(for: library)
                }
                if path.contains("/me/routes/") {
                    return try climbLog.status(for: request)
                }
                if path == "/api/v1/search" {
                    let query =
                        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "q" })?.value ?? ""
                    let matchingAreas = areas.filter {
                        ($0["name"] as? String)?.localizedCaseInsensitiveContains(query) == true
                    }
                    let matchingRoutes = routes.filter { route in
                        (route["name"] as? String)?.localizedCaseInsensitiveContains(query) == true
                            || (query.lowercased() == "cuvier"
                                && route["areaId"] as? String == "cuvier")
                    }
                    return ["areas": matchingAreas, "routes": matchingRoutes]
                }
                if path.contains("/api/v1/routes/"),
                    let route = routes.first(where: {
                        $0["id"] as? String == path.split(separator: "/").last.map(String.init)
                    })
                {
                    return route
                }
                throw URLError(.resourceUnavailable)
            }
        }
    }
#endif
