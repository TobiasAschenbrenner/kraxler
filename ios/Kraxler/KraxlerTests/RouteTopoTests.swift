import UIKit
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
        #expect(single.numberCaption == nil)
        #expect(offline.compactMap(\.numberCaption).isEmpty)
        #expect(offline.first?.imageDescription == "Topo showing the route line")
    }

    @Test func highlightsReplaceNumbersEvenWhenThereAreMultipleRoutes() throws {
        let highlighted = view("highlighted-route-wall", "7")
        let single = view("single-line-eu-abc-1", "3")
        let encoded = try JSONEncoder().encode([highlighted, single])
        let offline = try JSONDecoder().decode([ClimbingRoute.Topo].self, from: encoded)
        #expect(offline.compactMap(\.numberCaption).isEmpty)
        #expect(offline.first?.imageDescription == "Topo with the selected route highlighted in yellow")
        let old = view("wall", "7")
        #expect([old, highlighted].compactMap(\.numberCaption) == ["7"])
    }

    @Test func legacyDownloadsKeepTheirOriginalNumberCaptions() {
        let first = view("overview", "6")
        let second = view("overview-b", "6")
        let third = view("overview-c", "8")
        let single = view("single-line-eu-abcdef-1", "10")
        #expect(first.imageDescription == "Topo showing route number 6")
        #expect([first, second, single, third].map(\.numberCaption) == ["6", "6", nil, "8"])
    }

    private func photo(_ id: String, _ width: Int, _ height: Int) -> TopoPhoto {
        let topo = ClimbingRoute.Topo(
            id: id, imageUrl: URL(string: "https://example.com/\(id).jpg")!, cloudinaryPublicId: nil,
            routeNumber: id, pixelWidth: width, pixelHeight: height
        )
        return TopoPhoto(topo: topo, localURL: nil)
    }

    @Test func stripFitsMixedPhotosAndKeepsEveryPageReachable() {
        let photos = [photo("a", 960, 540), photo("b", 898, 1200), photo("c", 960, 720)]
        let width: CGFloat = 430
        let ratio = TopoStripLayout.aspectRatio(for: photos)
        let size = CGSize(width: width, height: width / ratio)
        let layout = TopoStripLayout(photos: photos, size: size)
        #expect(TopoStripLayout.aspectRatio(for: photos.reversed()) == ratio)
        #expect(layout.frames[1].minX < width)
        #expect(layout.frames[1].midX - layout.offsets[1] == width / 2)
        for i in photos.indices {
            let frame = layout.frames[i]
            #expect(abs(frame.width / frame.height - photos[i].aspectRatio) < 0.001)
            #expect(frame.minX >= layout.offsets[i])
            #expect(frame.maxX <= layout.offsets[i] + width)
            #expect(layout.nearest(to: layout.offsets[i]) == i)
        }
        let tall = [photo("d", 300, 1200), photo("e", 240, 1200)]
        let tallSize = CGSize(width: width, height: width / TopoStripLayout.aspectRatio(for: tall))
        let offsets = TopoStripLayout(photos: tall, size: tallSize).offsets
        #expect(offsets[0] < offsets[1])
        #expect(TopoStripLayout.aspectRatio(for: [tall[0]]) == 0.25)
        #expect(photo("invalid", 0, 0).aspectRatio == 4.0 / 3)
    }

    private actor Requests {
        var ids: [String] = []
        func record(_ id: String) { ids.append(id) }
    }

    @MainActor @Test func loadsSelectedPhotoFirstAndReusesAlreadyPreparedNeighbors() async {
        let requests = Requests()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let store = TopoImageStore { item in
            await requests.record(item.topo.id)
            return image
        }
        let photos = [photo("a", 800, 600), photo("b", 300, 600), photo("c", 800, 600)]
        let gallery = TopoGallery(photos: photos, store: store)
        gallery.prepare()
        await gallery.preparation?.value
        #expect(await requests.ids == ["a", "b"])
        #expect(gallery.images[1] === image)
        gallery.select(1)
        await gallery.preparation?.value
        #expect(gallery.images[2] === image)
        gallery.select(2)
        await gallery.preparation?.value
        #expect(gallery.images[0] == nil)
        gallery.select(1)
        await gallery.preparation?.value
        #expect(gallery.images[0] === image)
        #expect(await requests.ids == ["a", "b", "c"])
    }

    @MainActor @Test func retryLoadsTheFailedPhotoWithoutReloadingItsNeighbor() async {
        let requests = Requests()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let store = TopoImageStore { item in
            await requests.record(item.topo.id)
            if await requests.ids.count == 1 { throw URLError(.timedOut) }
            return image
        }
        let gallery = TopoGallery(photos: [photo("a", 600, 400), photo("b", 400, 600)], store: store)
        gallery.prepare()
        await gallery.preparation?.value
        #expect(gallery.failures == [0])
        #expect(gallery.images[1] === image)
        gallery.prepare()
        await gallery.preparation?.value
        #expect(gallery.failures.isEmpty)
        #expect(gallery.images[0] === image)
        #expect(await requests.ids == ["a", "b", "a"])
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
