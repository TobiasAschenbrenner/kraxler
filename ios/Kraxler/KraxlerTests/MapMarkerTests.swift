import CoreLocation
import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func onlySmallRouteGroupsUseAMultiplier() {
        for count in [2, 9, 10, 12, 99] {
            #expect(MarkerCount.label(for: count, kind: .areaPin) == String(count))
            #expect(MarkerCount.label(for: count, kind: .routeDot) == "×" + String(count))
        }
    }

    @Test
    func markerCountsPreserveThreeAndFourDigits() {
        for kind in [MarkerCount.Kind.areaPin, .routeDot] {
            for count in [100, 349, 5432, 9999] {
                #expect(MarkerCount.label(for: count, kind: kind) == String(count))
            }
            #expect(MarkerCount.label(for: 12_500, kind: kind) == "12k")
        }
    }

    @Test
    func routeActionOnlyTargetsAnActualStart() throws {
        let area = crag("crag", 11)
        let exact = mapRoute("test", 11.004)
        let selected = try #require(RouteMapTarget(route: exact.route, area: area))
        #expect(selected == .start(exact))
        #expect(selected.start?.route.location == exact.route.location)
        #expect(RouteMapTarget(route: exact.route, area: nil, climbingAreaID: area.id) == selected)
        for precision: ClimbingRoute.LocationPrecision? in [nil, .area, .sector] {
            let inherited = mapRoute("test", 11.002, precision: precision)
            #expect(RouteMapTarget(route: inherited.route, area: area) == .area(area))
            #expect(RouteMapTarget(route: inherited.route, area: nil) == nil)
        }
    }

    @Test
    func lastPinRevealsDistantStartsAndRespectsFilters() {
        let area = crag("crag", 11)
        let close = mapRoute("local", 11.0002).route
        let far = mapRoute("far", 11.012, style: .crack).route
        let sector = mapRoute("sector", 11.0001, precision: .sector).route
        #expect(MarkerLayout.areaDetailZoom >= MarkerLayout.routeZoom)
        #expect(MarkerLayout.startZoom > MarkerLayout.areaDetailZoom)
        #expect(MarkerLayout.areaCenter(area, routes: [], filters: .init()) == area.location)
        #expect(MarkerLayout.areaCenter(area, routes: [close, far], filters: .init()) == area.location)
        #expect(MarkerLayout.areaCenter(area, routes: [sector, far], filters: .init()) == far.location)
        #expect(MarkerLayout.areaCenter(area, routes: [close, far], filters: .init(), zoom: 20) == close.location)
        let cracks = RouteFilters(styles: [.crack])
        #expect(MarkerLayout.areaCenter(area, routes: [close, far], filters: cracks) == far.location)
    }

    @Test
    func focusedStartIsTheAnchorAndKeepsItsNeighborsReachable() {
        let area = crag("crag", 11)
        let a = mapRoute("a", 11.000001)
        let b = mapRoute("b", 11.000002)
        let inherited = mapRoute("legacy", 11, precision: .area)
        let layout = MarkerLayout(areas: [area], routes: [a, b, inherited], filters: .init())
        let markers = layout.markers(in: .world, zoom: MarkerLayout.startZoom, focusedStart: b)
        #expect(markers == [.areas([area], nearby: [b, a])])
        #expect(markers.first?.focusedStart(id: b.id) == b)
        #expect(markers.first?.focusedStart(id: nil) == nil)
        let store = MapMarkerStore()
        store.updateWindow(.world, zoom: MarkerLayout.startZoom)
        store.updateFilters(.init(styles: [.crack]))
        store.target = .start(b)
        #expect(store.markers == [.routes([b])])
        store.target = nil
        #expect(store.markers.isEmpty)
        store.target = .start(b)
        store.discardRemoteContent()
        #expect(store.target == nil)
        #expect(store.markers.isEmpty)
    }

    @Test
    func deepFanTargetsEveryMemberAtTheFirstReadableSplit() throws {
        let areas = [crag("a", 9.700), crag("b", 9.709), crag("c", 9.718)]
        let start = 4.75
        let layout = MarkerLayout(areas: areas, routes: [], filters: .init())
        let fan = layout.markers(in: .world, zoom: start)
        #expect(fan == [.areas(areas)])
        let split = try #require(MarkerLayout.expansion(for: areas, zoom: start))
        #expect(abs(split.center.longitude - 9.709) < 0.000001)
        #expect(split.zoom > start + 7)
        let markers = layout.markers(in: .world, zoom: split.zoom)
        #expect(markers.count == 3)
    }

    @Test
    func nearbyAreasFanOutAtTheNextUsefulZoom() throws {
        let areas = [crag("a", 11.25), crag("b", 11.27)]
        let layout = MarkerLayout(areas: areas.reversed(), routes: [], filters: .init())
        let fan = layout.markers(in: .world, zoom: 9)
        #expect(fan == [.areas(areas)])
        let next = try #require(MarkerLayout.expansion(for: areas, zoom: 9))
        #expect(next.zoom > 9 && next.zoom < MarkerLayout.routeZoom)
        #expect(abs(next.center.longitude - 11.26) < 0.00001)
        let split = layout.markers(in: .world, zoom: next.zoom)
        #expect(split.map(\.id) == ["map-area-a", "map-area-b"])
    }

    @Test
    func coincidentCragsStayReachableAndDateLineGroupsZoomLocally() throws {
        let areas = [crag("a", 11), crag("b", 11)]
        let model = MapScreenModel(apiClient: APIClient(), initialAreas: areas)
        #expect(model.markerStore.markers == [.areas(areas)])
        #expect(MarkerLayout.expansion(for: areas, zoom: 10) == nil)

        let wrapping = [crag("a", 179.99), crag("b", -179.99)]
        let markers = MarkerLayout(areas: wrapping, routes: [], filters: .init()).markers(in: .world, zoom: 9)
        #expect(markers == [.areas(wrapping)])
        let next = try #require(MarkerLayout.expansion(for: wrapping, zoom: 9))
        #expect(abs(next.center.longitude) > 179.9)
    }

    @Test
    func exactRoutesSplitWithZoomAndFiltersChangeTheStackCount() {
        let area = crag("crag", 11)
        let a = mapRoute("a", 11, style: .slab)
        let b = mapRoute("b", 11, style: .crack)
        let c = mapRoute("c", 11.0004, style: .slab)
        func layout(_ zoom: Double, _ filters: RouteFilters = .init()) -> [ClimbingMarker] {
            MarkerLayout(areas: [area], routes: [b, c, a], filters: filters).markers(in: .world, zoom: zoom)
        }
        #expect(layout(15.75) == [.areas([area])])
        #expect(layout(16) == [.routes([a, b, c])])
        #expect(layout(18) == [.routes([a, b]), .routes([c])])
        #expect(layout(18, .init(styles: [.slab])) == [.routes([a]), .routes([c])])
        #expect(layout(18, .init(styles: [.roof])).isEmpty)
        #expect(layout(10, .init(lengthMin: 12)).isEmpty)
        #expect(layout(10, .init(pitchesMin: 2)).isEmpty)
        #expect(layout(10, .init(styles: [.slab])) == [.areas([area])])
    }

    @Test
    func unverifiedLocationsNeverBecomeGradeDots() {
        let area = crag("crag", 11)
        let inherited = [
            mapRoute("legacy", 11, precision: nil),
            mapRoute("sector", 11.002, precision: .sector),
            mapRoute("area", 11, precision: .area),
        ]
        func layout(_ routes: [MapRoute]) -> [ClimbingMarker] {
            MarkerLayout(areas: [area], routes: routes, filters: .init()).markers(in: .world, zoom: 19)
        }
        #expect(layout(inherited) == [.areas([area])])
        let separate = mapRoute("exact", 11.008)
        #expect(layout(inherited + [separate]) == [.areas([area]), .routes([separate])])
        // The parent crag can be outside the buffered viewport.
        let remote = MarkerLayout(areas: [], routes: [separate], filters: .init()).markers(in: .world, zoom: 19)
        #expect(remote == [.routes([separate])])
        let same = mapRoute("same", 11)
        #expect(layout(inherited + [same]) == [.areas([area], nearby: [same])])
    }

    @Test
    func zoomingIntoAWideFilterCacheOnlyDrawsLocalMarkers() async throws {
        let store = MapMarkerStore()
        store.updateWindow(.world, zoom: 5)
        store.updateAreas([crag("crag", 11), crag("distant", 14)])
        store.showsFilterPreview = true
        let wide = try #require(store.routeBounds)
        let here = mapRoute("here", 11)
        let there = mapRoute("there", 12)
        let distant = (0..<1_000).map { mapRoute("distant-\($0)", 14 + Double($0) * 0.001) }
        await store.loadRoutes(in: wide) { _ in [here, there] + distant }
        store.updateFilters(.init(styles: [.slab]))
        store.showsFilterPreview = false
        let first = MapBounds(west: 10.999, south: 48.999, east: 11.001, north: 49.001)
        let second = MapBounds(west: 11.999, south: 48.999, east: 12.001, north: 49.001)
        store.updateWindow(first, zoom: MarkerLayout.routeZoom)
        #expect(store.markers == [.routes([here])])
        store.updateWindow(.world, zoom: 5)
        store.updateFilters(.init())
        store.updateWindow(first, zoom: MarkerLayout.areaDetailZoom)
        #expect(store.markers == [.routes([here])])
        store.updateWindow(second, zoom: MarkerLayout.areaDetailZoom)
        #expect(store.markers == [.routes([there])])
        store.updateWindow(first, zoom: MarkerLayout.areaDetailZoom)
        #expect(store.markers == [.routes([here])])
        #expect(store.routeBounds == wide)
    }

    @Test
    func routeWindowPrefetchesBeforeEdgesWithoutRequeryingSmallPans() throws {
        let store = MapMarkerStore()
        let visible = MapBounds(west: 10, south: 10, east: 12, north: 12)
        store.updateWindow(visible)
        #expect(store.routeBounds == nil)
        let areaWindow = try #require(store.areaBounds)
        #expect(areaWindow.covers(visible.padded(by: 0.5)))
        store.updateWindow(MapBounds(west: 10.1, south: 10, east: 12.1, north: 12))
        #expect(store.areaBounds == areaWindow)
        store.updateFilters(.init(styles: [.slab]))
        store.updateWindow(visible)
        let first = try #require(store.routeBounds)
        #expect(first == MapBounds(west: 9, south: 9, east: 13, north: 13))
        store.updateWindow(MapBounds(west: 10.1, south: 10, east: 12.1, north: 12))
        #expect(store.routeBounds == first)
        let nearEdge = MapBounds(west: 10.9, south: 10, east: 12.9, north: 12)
        #expect(first.covers(nearEdge))
        store.updateWindow(nearEdge)
        #expect(store.routeBounds != first)
        #expect(store.areaBounds != areaWindow)

        let crossing = MapBounds(west: 179, south: 85, east: -179, north: 90)
        let buffered = crossing.padded(by: 0.5)
        #expect(buffered.covers(crossing))
        #expect(buffered.queryRegions.count == 2)
        #expect(buffered.north == 90)
        #expect(MapBounds.world.padded(by: 0.5).queryRegions == [.world])
    }

    @Test
    func lateResultCannotOverwriteNewerMapOrErasePinsDuringPan() async throws {
        let store = MapMarkerStore()
        store.updateAreas([crag("crag", 11)])
        let old = mapRoute("old", 11)
        let current = mapRoute("current", 12)
        store.updateWindow(MapBounds(west: 10.9, south: 48.9, east: 11.1, north: 49.1), zoom: 18)
        let first = try #require(store.routeBounds)
        await store.loadRoutes(in: first) { _ in [old] }

        await store.loadRoutes(in: first) { _ in
            store.updateWindow(MapBounds(west: 11.9, south: 48.9, east: 12.1, north: 49.1))
            #expect(store.markers == [.routes([old])])
            let second = try #require(store.routeBounds)
            await store.loadRoutes(in: second) { _ in [current] }
            return [old]
        }
        #expect(store.markers == [.routes([current])])
        #expect(store.routeStatus == .loaded)
    }

    @Test
    func movingAwayFromRouteZoomDiscardsStaleRoutesButKeepsAreaPins() async throws {
        let store = MapMarkerStore()
        let area = crag("crag", 11)
        store.updateAreas([area])
        let close = MapBounds(west: 10.99, south: 48.99, east: 11.01, north: 49.01)
        store.updateWindow(close, zoom: 17)
        let first = try #require(store.routeBounds)
        let route = mapRoute("old", 11)
        await store.loadRoutes(in: first) { _ in [route] }
        #expect(store.markers == [.routes([route])])

        await store.loadRoutes(in: first) { _ in
            store.updateWindow(.world, zoom: 9)
            return [route]
        }
        #expect(store.routeBounds == nil)
        #expect(store.routeStatus == .idle)
        #expect(store.markers == [.areas([area])])

        store.updateWindow(close, zoom: 17)
        #expect(store.routeStatus == .loading)
        #expect(store.markers == [.areas([area])])
    }

    @Test
    func mapRoutesKeepTheParentAndPrecisionOffline() throws {
        let store = try makeOfflineStore()
        let area = crag("crag", 11)
        let route = mapRoute("a", 11.3)
        try store.save(area: area, routes: [route.route])
        #expect(try store.mapRoutes(in: .world) == [route])
        let routeOnly = MapBounds(west: 11.2, south: 48, east: 11.4, north: 50)
        #expect(try store.mapRoutes(in: routeOnly) == [route])
        let sector = ClimbingArea(id: "sector", name: "Sector", type: .sector, location: route.route.location)
        try store.save(area: sector, routes: [route.route])
        #expect(try store.mapRoutes(in: .world) == [route])
        try store.remove(areaID: area.id)
        #expect(try store.mapRoutes(in: .world).map(\.climbingAreaId) == [sector.id])
        try store.remove(areaID: sector.id)
        #expect(try store.mapRoutes(in: .world).isEmpty)
    }

    @Test
    func dateLineRequestsDeduplicateRouteSummariesByID() async throws {
        let route = mapRoute("shared", 179)
        let body = String(decoding: try JSONEncoder().encode(["data": [route]]), as: UTF8.self)
        let calls = ThreadSafeCounter()
        let client = makeClient { request in
            _ = calls.incrementAndGet()
            #expect(request.url?.path == "/api/v1/map-routes")
            return Self.response(for: request, body: body)
        }
        let bounds = MapBounds(west: 170, south: -60, east: -170, north: 60)
        let routes = try await client.mapRoutes(in: bounds)
        #expect(calls.value == 2)
        #expect(routes == [route])
    }

    private func crag(_ id: String, _ longitude: Double) -> ClimbingArea {
        ClimbingArea(
            id: id, name: id, type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [longitude, 49])
        )
    }

    private func mapRoute(
        _ id: String, _ longitude: Double, style: ClimbingRoute.Style = .slab,
        precision: ClimbingRoute.LocationPrecision? = .route
    ) -> MapRoute {
        MapRoute(climbingAreaId: "crag", route: ClimbingRoute(
            id: id, areaId: "sector", name: id,
            location: GeoJSONPoint(type: "Point", coordinates: [longitude, 49]),
            discipline: .sport, grade: .init(system: .french, value: "6a", rank: 10),
            styles: [style], lengthMeters: 10, pitches: 1, description: nil,
            locationPrecision: precision
        ))
    }
}
