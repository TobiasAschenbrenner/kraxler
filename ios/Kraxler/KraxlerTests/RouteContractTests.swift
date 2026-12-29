import Foundation
import Testing
@testable import Kraxler

private final class RouteFixtureBundle {}

extension KraxlerTests {
    @Test
    func convertedGradeFiltersMatchTheSameRoutesAfterGoingOffline() async throws {
        let bundle = Bundle(for: RouteFixtureBundle.self)
        let url = try #require(bundle.url(forResource: "area-routes", withExtension: "json"))
        let response = try String(contentsOf: url, encoding: .utf8)
        let area = ClimbingArea(
            id: "000000000000000000000010", name: "Test wall", type: .climbingArea,
            location: .init(type: "Point", coordinates: [11.24633, 49.74745])
        )
        let client = makeClient { request in
            #expect(request.url?.path == "/api/v1/areas/" + area.id + "/routes")
            #expect(request.url?.query == nil)
            return Self.response(for: request, body: response)
        }
        let store = try makeOfflineStore()
        let connection = ConnectivityMonitor()
        let repository = ClimbingRepository(apiClient: client, offlineStore: store, connectivity: connection)
        let routes = try await repository.routes(for: area.id).value
        #expect(routes.count == 4)
        #expect(routes.first?.hasVerifiedStart == true)
        #expect(routes.first?.topos?.first?.routeNumber == "1")
        try store.save(area: area, routes: routes)

        let cases: [(RouteFilters, Set<String>)] = [
            (.init(gradeSystem: .fontainebleau, gradeMin: "6A", gradeMax: "6A"), ["Granite", "Quartz"]),
            (.init(gradeSystem: .french, gradeMin: "6a", gradeMax: "6a"), ["Gneiss", "Slate"])
        ]
        for (filter, expected) in cases {
            connection.update(isConnected: true)
            let online = try await repository.routes(for: area.id, filters: filter)
            #expect(online.source == .remote)
            #expect(Set(online.value.map(\.name)) == expected)
            connection.update(isConnected: false)
            let offline = try await repository.routes(for: area.id, filters: filter)
            #expect(offline.source == .offline)
            #expect(Set(offline.value) == Set(online.value))
        }
    }
}
