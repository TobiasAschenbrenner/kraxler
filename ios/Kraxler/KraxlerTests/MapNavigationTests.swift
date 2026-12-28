import Foundation
import Testing
@testable import Kraxler

@MainActor
struct MapNavigationTests {
    @Test func searchUsesRouteLocationAndFallsBackToAreaForHistoryOnlyEntries() {
        let route = KraxlerTests.offlineRoute
        let parent = ClimbingArea(id: "parent", name: "Area", type: .climbingArea,
                                  location: GeoJSONPoint(type: "Point", coordinates: [10, 50]))
        #expect(SearchRoute(route: route, area: parent).mapLocation == route.location)
        #expect(SearchRoute(route: route, area: nil).mapLocation == route.location)
        let label = SearchHistory.RouteLabel(name: route.name, grade: route.grade.value, areaID: parent.id)
        #expect(SearchRoute(id: route.id, label: label, area: parent).mapLocation == parent.location)
    }

    @Test func recenterPansNearbyAndFliesForLongerTripsOrLargeZoomChanges() {
        #expect(RecenterMotion(distance: 200, zoomChange: -0.5) == .pan)
        #expect(RecenterMotion(distance: 200, zoomChange: 5) == .flight(duration: 1))
        #expect(RecenterMotion(distance: 200, zoomChange: -4) == .flight(duration: 1))
        #expect(RecenterMotion(distance: 9_000, zoomChange: 0) == .flight(duration: 1))
        #expect(RecenterMotion(distance: 800_000, zoomChange: 0) == .flight(duration: 1.5))
    }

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
    func controlsFollowCardDragAndReturnAfterFullHeightDismissal() {
        func layout(_ card: MapCard?, expanded: Bool = false, drag: CGFloat = 0) -> MapControlsLayout {
            MapControlsLayout(card: card, expanded: expanded, drag: drag, height: 800, bottomInset: 34)
        }

        for card in [MapCard.search, .profile, .library, .filters] {
            let resting = layout(card)
            #expect(resting.interactive && resting.buttonOpacity == 1)
            #expect(resting.bottom + 34 == resting.halfHeight + 14)
            #expect(layout(card, drag: -40).bottom == resting.bottom + 40)
            #expect(layout(card, drag: 40).bottom == resting.bottom - 40)
            #expect(layout(card, drag: -100).buttonOpacity == 0)
            #expect(!layout(card, expanded: true).interactive)
            #expect(layout(card, expanded: true).buttonOpacity == 0)
            for distance: CGFloat in [0, 25, 50, 75, 100] {
                let up = layout(card, drag: -distance)
                let down = layout(card, expanded: true, drag: resting.mapHeight - resting.halfHeight - distance)
                #expect(down.buttonOpacity == up.buttonOpacity)
                #expect(down.bottom == up.bottom)
                #expect(!down.interactive)
            }
        }
        let closed = layout(nil, expanded: true)
        #expect(closed.interactive && closed.bottom == 28 && closed.buttonOpacity == 1)
    }

    @Test
    func swipeDismissalOnlyTravelsTheDistanceLeftAtRelease() {
        for card in [MapCard.search, .filters, .library, .profile] {
            let tap = card.dismissal(mapHeight: 874, expanded: false, drag: 0)
            #expect(tap.distance == 437)
            #expect(tap.duration == 0.25)
            for drag: CGFloat in [50, 200, 400] {
                let swipe = card.dismissal(mapHeight: 874, expanded: false, drag: drag)
                #expect(drag + swipe.distance == tap.distance)
                #expect(swipe.duration > 0 && swipe.duration < tap.duration)
            }
            let pastBottom = card.dismissal(mapHeight: 874, expanded: false, drag: 450)
            #expect(pastBottom.distance == 0 && pastBottom.duration == 0)
            let full = card.dismissal(mapHeight: 874, expanded: true, drag: 0)
            #expect(full.distance == 874 && full.duration == tap.duration)
        }
    }

    @Test
    func onlyAnAreaCardSelectsAPin() {
        let area = ClimbingArea(
            id: "cuvier", name: "Cuvier", type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [2.64, 48.45])
        )
        #expect(MapCard.area(area).areaID == area.id)
        #expect(MapCard.area(area).heightFraction == MapCard.search.heightFraction)
        for card in [MapCard.search, .filters, .library, .profile] {
            #expect(card.areaID == nil)
            #expect(card.heightFraction == 0.5)
        }
    }
}
