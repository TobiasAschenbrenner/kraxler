import Foundation

nonisolated enum APIClientError: Error, Equatable {
    case invalidURL
    case invalidResponse
    case authenticationRequired
    case httpStatus(Int)
}

nonisolated struct APIClient: Sendable {
    typealias AuthTokenProvider = @MainActor @Sendable () async throws -> String?

    private struct ListResponse<Value: Decodable & Sendable>: Decodable, Sendable {
        let data: [Value]
    }

    private struct ItemResponse<Value: Decodable & Sendable>: Decodable, Sendable {
        let data: Value
    }

    private struct SearchResponse: Decodable, Sendable {
        let data: SearchResults
    }

    private struct PersonalRouteUpdate: Encodable, Sendable {
        let isSaved: Bool
        let isTicked: Bool
    }

    static let defaultBaseURL = URL(string: "https://sound-hotpink-sheep-71.hostingersite.com")!
    let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder
    private let authTokenProvider: AuthTokenProvider
    private let accountIDProvider: (@MainActor @Sendable () -> String?)?

    init(
        baseURL: URL = APIClient.defaultBaseURL,
        session: URLSession = .shared,
        decoder: JSONDecoder = JSONDecoder(),
        accountIDProvider: (@MainActor @Sendable () -> String?)? = nil,
        authTokenProvider: @escaping AuthTokenProvider = { nil }
    ) {
        self.baseURL = baseURL
        self.session = session
        self.decoder = decoder
        self.authTokenProvider = authTokenProvider
        self.accountIDProvider = accountIDProvider
    }

    /// A delayed Library request must never pick up the next user's credentials.
    func forAccount(_ id: String?) -> APIClient {
        guard let accountIDProvider else { return self }
        let tokenForAccount: AuthTokenProvider = {
            guard let id, accountIDProvider() == id else { throw CancellationError() }
            let token = try await authTokenProvider()
            guard accountIDProvider() == id else { throw CancellationError() }
            return token
        }
        return APIClient(baseURL: baseURL, session: session, decoder: decoder, authTokenProvider: tokenForAccount)
    }

    func areas(in bounds: MapBounds) async throws -> [ClimbingArea] {
        try await mapRecords("areas", in: bounds)
    }

    func mapRoutes(in bounds: MapBounds) async throws -> [MapRoute] {
        try await mapRecords("map-routes", in: bounds)
    }

    @concurrent private func mapRecords<Record: Decodable & Identifiable & Sendable>(
        _ path: String, in bounds: MapBounds
    ) async throws -> [Record] {
        var records: [Record] = []
        var seen = Set<Record.ID>()
        for region in bounds.queryRegions {
            try Task.checkCancellation()
            var components = URLComponents(
                url: baseURL.appending(path: "api/v1/\(path)"),
                resolvingAgainstBaseURL: false
            )
            components?.queryItems = [URLQueryItem(name: "bbox", value: region.queryValue)]
            guard let url = components?.url else { throw APIClientError.invalidURL }
            let response: ListResponse<Record> = try await get(url)
            records += response.data.filter { seen.insert($0.id).inserted }
        }
        return records
    }

    func routes(
        for areaID: String,
        filters: RouteFilters = RouteFilters(),
        allowsCellular: Bool = true
    ) async throws -> [ClimbingRoute] {
        var components = URLComponents(
            url: baseURL.appending(path: "api/v1/areas/\(areaID)/routes"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = filters.queryItems.isEmpty ? nil : filters.queryItems

        guard let url = components?.url else {
            throw APIClientError.invalidURL
        }

        let response: ListResponse<ClimbingRoute> = try await get(url, allowsCellular: allowsCellular)
        return response.data
    }

    func route(id: String) async throws -> ClimbingRoute {
        let url = baseURL.appending(path: "api/v1/routes/\(id)")
        let response: ItemResponse<ClimbingRoute> = try await get(url)
        return response.data
    }

    func search(_ query: String) async throws -> SearchResults {
        var components = URLComponents(
            url: baseURL.appending(path: "api/v1/search"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "q", value: query)
        ]

        guard let url = components?.url else {
            throw APIClientError.invalidURL
        }

        let response: SearchResponse = try await get(url)
        return response.data
    }

    func personalRoutes() async throws -> [PersonalRoute] {
        let url = baseURL.appending(path: "api/v1/me/routes")
        let response: ListResponse<PersonalRoute> = try await authenticatedRequest(
            url: url,
            method: "GET"
        )
        return response.data
    }

    struct ProfileResponse: Decodable, Sendable {
        let data: UserProfile
        let supportsPreferences: Bool?
        let supportsAccountDeletion: Bool?
    }

    func userProfile() async throws -> ProfileResponse {
        try await authenticatedRequest(url: baseURL.appending(path: "api/v1/me/profile"), method: "GET")
    }

    // Never fall back to the data-first endpoints on an older deployment.
    func prepareAccountDeletion(apple: Bool) async throws {
        struct Receipt: Decodable, Sendable { let prepared: Bool }
        let path = apple ? "api/v1/me/account/prepare-apple" : "api/v1/me/account/prepare"
        let response: ItemResponse<Receipt> = try await authenticatedRequest(
            url: baseURL.appending(path: path),
            method: "POST", body: ["confirm": true]
        )
        guard response.data.prepared else { throw APIClientError.invalidResponse }
    }

    func eraseServerIdentity() async throws {
        struct Receipt: Decodable, Sendable { let identityDeleted: Bool }
        let response: ItemResponse<Receipt> = try await authenticatedRequest(
            url: baseURL.appending(path: "api/v1/me/account"),
            method: "DELETE", body: ["confirm": true]
        )
        guard response.data.identityDeleted else { throw APIClientError.invalidResponse }
    }

    func updateUserProfile(_ profile: UserProfile) async throws -> UserProfile {
        let response: ItemResponse<UserProfile> = try await authenticatedRequest(
            url: baseURL.appending(path: "api/v1/me/profile"),
            method: "PUT",
            body: profile
        )
        return response.data
    }

    func updatePreferences(_ preferences: ProfilePreferences) async throws {
        let _: ItemResponse<ProfilePreferences> = try await authenticatedRequest(
            url: baseURL.appending(path: "api/v1/me/profile/preferences"),
            method: "PUT",
            body: preferences
        )
    }

    func personalRouteState(routeID: String) async throws -> PersonalRouteState {
        let url = baseURL.appending(path: "api/v1/me/routes/\(routeID)")
        let response: ItemResponse<PersonalRouteState> = try await authenticatedRequest(
            url: url,
            method: "GET"
        )
        return response.data
    }

    func updatePersonalRouteState(
        routeID: String,
        isSaved: Bool,
        isTicked: Bool
    ) async throws -> PersonalRouteState {
        let url = baseURL.appending(path: "api/v1/me/routes/\(routeID)")
        let response: ItemResponse<PersonalRouteState> = try await authenticatedRequest(
            url: url,
            method: "PUT",
            body: PersonalRouteUpdate(isSaved: isSaved, isTicked: isTicked)
        )
        return response.data
    }

    private func get<Response: Decodable & Sendable>(
        _ url: URL, allowsCellular: Bool = true
    ) async throws -> Response {
        var request = URLRequest(url: url)
        request.allowsCellularAccess = allowsCellular
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIClientError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIClientError.httpStatus(httpResponse.statusCode)
        }

        return try decoder.decode(Response.self, from: data)
    }

    private func authenticatedRequest<Response: Decodable & Sendable>(
        url: URL,
        method: String
    ) async throws -> Response {
        try await authenticatedRequest(
            url: url,
            method: method,
            encodedBody: nil
        )
    }

    private func authenticatedRequest<Body: Encodable & Sendable, Response: Decodable & Sendable>(
        url: URL,
        method: String,
        body: Body
    ) async throws -> Response {
        try await authenticatedRequest(
            url: url,
            method: method,
            encodedBody: try JSONEncoder().encode(body)
        )
    }

    private func authenticatedRequest<Response: Decodable & Sendable>(
        url: URL,
        method: String,
        encodedBody: Data?
    ) async throws -> Response {
        guard let idToken = try await authTokenProvider() else {
            throw APIClientError.authenticationRequired
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")

        if let encodedBody {
            request.httpBody = encodedBody
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIClientError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIClientError.httpStatus(httpResponse.statusCode)
        }

        return try decoder.decode(Response.self, from: data)
    }
}
