import Foundation
import Testing
@testable import Kraxler

@MainActor
struct MapNavigationTests {
    @Test
    func compassHidesAtNorthAndHandlesNegativeBearings() {
        let camera = MapCamera()
        #expect(camera.bearing == 0)
        camera.updateBearing(-90)
        #expect(camera.bearing == 270)
        camera.updateBearing(361)
        #expect(camera.bearing == 1)
        camera.updateBearing(359.9)
        #expect(camera.bearing == 0)
        camera.updateBearing(720)
        #expect(camera.bearing == 0)
    }

    @Test
    func onlyAnAreaCardSelectsAPin() {
        let area = ClimbingArea(
            id: "cuvier", name: "Cuvier", type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [2.64, 48.45])
        )
        #expect(MapCard.area(area).areaID == area.id)
        #expect(MapCard.area(area).heightFraction == MapCard.search.heightFraction)
        for card in [MapCard.search, .library, .profile] {
            #expect(card.areaID == nil)
            #expect(card.heightFraction > 0 && card.heightFraction < 1)
        }
    }
}
