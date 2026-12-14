import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func normalizesWorldAndAntimeridianBounds() {
        let world = MapBounds(west: -190, south: -95, east: 190, north: 95)
        #expect(world.queryRegions == [MapBounds(west: -180, south: -90, east: 180, north: 90)])

        let expected = [
            MapBounds(west: 170, south: -10, east: 180, north: 10),
            MapBounds(west: -180, south: -10, east: -170, north: 10)
        ]
        for east in [-170.0, 190.0] {
            let crossing = MapBounds(west: 170, south: -10, east: east, north: 10)
            #expect(crossing.queryRegions == expected)
        }
    }

    @Test
    func anEmptyMapIsNotAnErrorEvenAtTheDateLine() async {
        let requests = ThreadSafeCounter()
        let client = makeClient { request in
            let query = requests.incrementAndGet() == 1
                ? "bbox=170.0,-10.0,180.0,10.0"
                : "bbox=-180.0,-10.0,-170.0,10.0"
            #expect(request.url?.query == query)
            return Self.response(for: request, body: #"{"data":[]}"#)
        }
        let model = MapScreenModel(apiClient: client, initialAreas: [Self.offlineArea])
        await model.loadAreas(in: MapBounds(west: 170, south: -10, east: -170, north: 10))
        #expect(requests.value == 2)
        #expect(model.loadStatus == .loaded)
        #expect(model.contentSource == .remote)
        #expect(model.areas.isEmpty)
    }

    @Test
    func invalidCameraTransitionsDoNotRequestOrEraseAreas() async {
        let client = makeClient { _ in
            Issue.record("Invalid bounds should never be sent")
            throw URLError(.badURL)
        }
        let model = MapScreenModel(apiClient: client, initialAreas: [Self.offlineArea])
        await model.loadAreas(in: MapBounds(west: 0, south: 0, east: 0, north: 0))
        await model.loadAreas(in: MapBounds(west: .nan, south: 0, east: 1, north: 1))
        #expect(model.areas == [Self.offlineArea])
        #expect(model.loadStatus == .loaded)
    }

    @Test
    func distinguishesFailedSearchFromNoMatchesOnlineAndOffline() async throws {
        let store = try makeOfflineStore()
        try store.save(area: Self.offlineArea, routes: [Self.offlineRoute])
        let client = makeClient { request in
            if request.url?.query == "q=timeout" { throw URLError(.timedOut) }
            return Self.response(for: request, body: #"{"data":{"areas":[],"routes":[]}}"#)
        }
        let repository = ClimbingRepository(apiClient: client, offlineStore: store)
        let empty = try await repository.search("missing")
        #expect(empty.source == .remote && empty.value.isEmpty)
        await #expect(throws: URLError.self) { try await repository.search("timeout") }

        let disconnected = ClimbingRepository(apiClient: makeFailingClient(), offlineStore: store)
        let local = try await disconnected.search("missing")
        #expect(local.source == .offline && local.value.isEmpty)
    }
}
