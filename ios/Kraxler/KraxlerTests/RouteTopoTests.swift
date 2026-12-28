import Foundation
import SwiftData
import Testing
@testable import Kraxler

struct RouteTopoTests {
    private let legacyJSON = """
    {"id":"route-1","areaId":"area-1","name":"Pegasus","location":{"type":"Point","coordinates":[10.901537,45.928681]},"discipline":"sport","grade":{"system":"french","value":"6a+","rank":11},"styles":[]}
    """

    private func view(_ id: String, _ number: String) -> ClimbingRoute.Topo {
        .init(id: id, imageUrl: URL(string: "https://example.com/topo.jpg")!,
              cloudinaryPublicId: nil, routeNumber: number, pixelWidth: 480, pixelHeight: 640)
    }

    @Test func singleLineViewsOmitNumbersVisuallyAndInVoiceOver() throws {
        let single = view("single-line-eu-abcdef-1", "6")
        let other = view("single-line-thecrag-123", "7")
        let encoded = try JSONEncoder().encode([single, other])
        let offline = try JSONDecoder().decode([ClimbingRoute.Topo].self, from: encoded)
        #expect(ClimbingRoute.Topo.captionIDs(for: [single]).isEmpty)
        #expect(ClimbingRoute.Topo.captionIDs(for: offline).isEmpty)
        #expect(offline.first?.imageDescription == "Topo showing the route line")
    }

    @Test func highlightsReplaceNumbersEvenWhenThereAreMultipleRoutes() throws {
        let highlighted = view("highlighted-route-wall", "7")
        let single = view("single-line-eu-abc-1", "3")
        let encoded = try JSONEncoder().encode([highlighted, single])
        let offline = try JSONDecoder().decode([ClimbingRoute.Topo].self, from: encoded)
        #expect(ClimbingRoute.Topo.captionIDs(for: offline).isEmpty)
        #expect(offline.first?.imageDescription == "Topo with the selected route highlighted in yellow")
        let old = view("wall", "7")
        #expect(ClimbingRoute.Topo.captionIDs(for: [old, highlighted]) == [old.id])
    }

    @Test func legacyDownloadsKeepTheirOriginalNumberCaptions() {
        let first = view("overview", "6")
        let second = view("overview-b", "6")
        let third = view("overview-c", "8")
        let single = view("single-line-eu-abcdef-1", "10")
        #expect(first.imageDescription == "Topo showing route number 6")
        #expect(ClimbingRoute.Topo.captionIDs(for: [first]) == [first.id])
        #expect(ClimbingRoute.Topo.captionIDs(for: [first, second]) == [second.id])
        #expect(ClimbingRoute.Topo.captionIDs(for: [first, second, single]) == [second.id])
        #expect(ClimbingRoute.Topo.captionIDs(for: [first, single, third]) == [first.id, third.id])
    }

    @Test func decodesRoutesCreatedBeforeTopoSupport() throws {
        let route = try JSONDecoder().decode(ClimbingRoute.self, from: Data(legacyJSON.utf8))
        #expect(route.topos == nil)
        #expect(route.name == "Pegasus")
    }

    @Test func decodesAndRoundTripsTopoAssociations() throws {
        var json = try #require(JSONSerialization.jsonObject(with: Data(legacyJSON.utf8)) as? [String: Any])
        json["topos"] = [["id": "topo-1", "imageUrl": "https://res.cloudinary.com/demo/image/upload/topo.png", "routeNumber": "15", "pixelWidth": 427, "pixelHeight": 320]]
        let route = try JSONDecoder().decode(ClimbingRoute.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(route.topos?.first?.routeNumber == "15")
        #expect(route.topos?.first?.imageUrl.scheme == "https")
        let decoded = try JSONDecoder().decode(ClimbingRoute.self, from: JSONEncoder().encode(route))
        #expect(decoded == route)
    }

    @MainActor @Test func retainsTopoMetadataInDownloadedRouteData() throws {
        let container = try ModelContainer(
            for: OfflineAreaRecord.self, OfflineRouteRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let store = OfflineClimbingStore(modelContainer: container)
        let base = try JSONDecoder().decode(ClimbingRoute.self, from: Data(legacyJSON.utf8))
        let topo = ClimbingRoute.Topo(id: "topo-1", imageUrl: URL(string: "https://res.cloudinary.com/demo/image/upload/topo.png")!, cloudinaryPublicId: nil, routeNumber: "15", pixelWidth: 427, pixelHeight: 320)
        let route = ClimbingRoute(id: base.id, areaId: base.areaId, name: base.name, location: base.location, discipline: base.discipline, grade: base.grade, styles: base.styles, lengthMeters: nil, pitches: nil, description: nil, topos: [topo])
        let area = ClimbingArea(id: "area-1", name: "Massone", type: .climbingArea, location: base.location)
        try store.save(area: area, routes: [route])
        #expect(try store.route(id: route.id)?.topos == [topo])
    }
}
