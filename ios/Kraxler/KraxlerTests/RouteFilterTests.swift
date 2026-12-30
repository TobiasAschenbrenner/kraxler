import Foundation
import Testing
@testable import Kraxler

@MainActor
struct RouteFilterTests {
    private let view = MapBounds(west: 10, south: 48, east: 12, north: 50)

    @Test
    func overviewCountsDistinctVisibleAreasAndExcludesThePrefetchBuffer() {
        let routes = [
            entry("a", parent: "one", style: .slab),
            entry("b", parent: "one", style: .slab),
            entry("c", parent: "two", style: .roof),
            entry("d", parent: "outside", style: .slab),
        ]
        let areas = [area("one"), area("two", longitude: 12.01), area("outside", longitude: 15)]
        func count(_ filters: RouteFilters) -> FilterResult {
            let markers = MarkerLayout(areas: areas, routes: routes, filters: filters).markers(in: .world, zoom: 4.75)
            let preview = RouteFilterPreview.map(
                markers: markers, visibleIDs: ["map-area-group-one", "map-area-one"], routes: routes, showsStarts: false
            )
            return preview.result(for: filters)
        }
        #expect(count(.init()) == .areas(2))
        #expect(count(.init(styles: [.slab])).title == "Show 1 Area")
        #expect(count(.init(styles: [.slab, .roof])).title == "Show 2 Areas")
        #expect(count(.init(styles: [.chimney])).title == "Done")
    }

    @Test
    func closeZoomUsesVerifiedPositionsAndKeepsInheritedRoutesWithTheirCrag() {
        let routes = [
            entry("precise", longitude: 11, precision: .route),
            entry("offscreen", longitude: 12.3, precision: .route),
            entry("inherited", longitude: 12.3, precision: .sector),
            entry("different-crag", parent: "outside", longitude: 11, precision: .route),
            entry("legacy", parent: "outside", longitude: 11),
        ]
        let layout = MarkerLayout(areas: [area("one")], routes: routes, filters: .init())
        let markers = layout.markers(in: .world, zoom: MarkerLayout.routeZoom)
        let preview = RouteFilterPreview.map(
            markers: markers, visibleIDs: ["map-area-group-one"], routes: routes, showsStarts: true
        )
        #expect(preview.result(for: .init()) == .routes(3))
        let none = RouteFilterPreview.map(markers: markers, visibleIDs: [], routes: routes, showsStarts: true)
        #expect(none.result(for: .init()) == .routes(0))
    }

    @Test
    func aVisibleStackIncludesEveryRouteAndExcludesHiddenNeighbors() {
        let routes = [
            entry("a", longitude: 11.9999, precision: .route),
            entry("b", longitude: 12.0001, precision: .route),
            entry("c", longitude: 12.3, precision: .route),
        ]
        let layout = MarkerLayout(areas: [], routes: routes, filters: .init())
        let markers = layout.markers(in: .world, zoom: MarkerLayout.routeZoom)
        let preview = RouteFilterPreview.map(
            markers: markers, visibleIDs: ["map-route-group-a"], routes: routes, showsStarts: true
        )
        #expect(preview.result(for: .init()) == .routes(2))
    }

    @Test
    func changingFiltersUpdatesPinsAndCountsInTheSameWindow() async throws {
        let store = MapMarkerStore()
        store.updateAreas([area("one"), area("two", longitude: 10.1)])
        store.updateWindow(view, zoom: 12)
        #expect(store.routeBounds == nil)
        store.showsFilterPreview = true
        let request = try #require(store.routeBounds)
        #expect(store.filterPreview.result(for: .init()) == .loading)
        await store.loadRoutes(in: request) { _ in
            [entry("slab"), entry("roof", parent: "two", style: .roof)]
        }
        let selection = RouteFilters(styles: [.slab])
        #expect(store.markers.count == 2)
        store.setMarkerVisible(true, id: "map-area-one")
        store.setMarkerVisible(true, id: "map-area-two")
        #expect(store.filterPreview.result(for: .init()) == .areas(2))
        store.updateFilters(selection)
        #expect(store.filterPreview.result(for: selection) == .areas(1))
        store.showsFilterPreview = false
        #expect(store.needsRoutes)
        store.updateWindow(view)
        #expect(store.routeBounds == request)
        #expect(store.markers.map(\.id) == ["map-area-one"])
        store.updateFilters(.init())
        #expect(!store.needsRoutes)
        #expect(store.markers.count == 2)
        #expect(store.filterPreview.result(for: .init()) == .areas(1))
        store.setMarkerVisible(true, id: "map-area-two")
        #expect(store.filterPreview.result(for: .init()) == .areas(2))
    }

    @Test
    func appliedFiltersSurviveAnEmptyWindow() async throws {
        let store = MapMarkerStore()
        let roof = RouteFilters(styles: [.roof])
        store.updateFilters(roof)
        store.updateWindow(MapBounds(west: 1, south: 48, east: 3, north: 50))
        let emptyBounds = try #require(store.routeBounds)
        await store.loadRoutes(in: emptyBounds) { _ in [] }
        #expect(store.filterPreview.result(for: roof) == .areas(0))
        #expect(store.markers.isEmpty)

        store.updateWindow(view)
        let newBounds = try #require(store.routeBounds)
        #expect(newBounds != emptyBounds)
        store.updateAreas([area("one"), area("two")])
        await store.loadRoutes(in: newBounds) { _ in
            [entry("slab", precision: .route), entry("roof", parent: "two", style: .roof, precision: .route)]
        }
        #expect(store.markers.map(\.id) == ["map-area-two"])
        store.updateWindow(view, zoom: MarkerLayout.routeZoom)
        #expect(store.markers.map(\.id) == ["map-route-roof"])
    }

    @Test
    func previewTracksPansInsideOneLoadedWindowAndChangedSelections() async throws {
        let store = MapMarkerStore()
        store.updateAreas([area("one"), area("two", longitude: 10.1)])
        store.showsFilterPreview = true
        store.updateWindow(view, zoom: 12)
        let bounds = try #require(store.routeBounds)
        await store.loadRoutes(in: bounds) { _ in
            [entry("slab"), entry("roof", parent: "two", style: .roof)]
        }
        let roof = RouteFilters(styles: [.roof])
        store.updateFilters(roof)
        store.setMarkerVisible(true, id: "map-area-two")
        let first = FilterCountRequest(preview: store.filterPreview, filters: roof)
        #expect(await first.count() == .areas(1))
        store.updateWindow(MapBounds(west: 10.2, south: 48, east: 12, north: 50))
        store.setMarkerVisible(false, id: "map-area-two")
        #expect(store.routeBounds == bounds)
        let second = FilterCountRequest(preview: store.filterPreview, filters: roof)
        #expect(first != second)
        #expect(await second.count() == .areas(0))
        let selection = RouteFilters(styles: [.slab])
        store.updateFilters(selection)
        store.setMarkerVisible(true, id: "map-area-one")
        let slab = FilterCountRequest(preview: store.filterPreview, filters: selection)
        #expect(second != slab)
        #expect(await slab.count() == .areas(1))
    }

    @Test
    func areaPreviewUsesTheSameInclusiveRangesAndStylesAsTheMap() {
        let route = entry("a").route
        let preview = RouteFilterPreview.routes([route, entry("b", style: .roof).route])
        var draft = RouteFilters(
            discipline: .sport, gradeSystem: .french, gradeMin: "6a", gradeMax: "6b",
            styles: [.slab], lengthMin: 4, lengthMax: 29, pitchesMin: 1, pitchesMax: 2
        )
        #expect(preview.result(for: draft).title == "Show 1 Route")
        draft.styles.insert(.roof)
        #expect(preview.result(for: draft).title == "Show 2 Routes")
        draft.lengthMax = 28
        #expect(preview.result(for: draft) == .routes(0))
        draft.remove(.length)
        draft.pitchesMax = 1
        #expect(preview.result(for: draft) == .routes(0))
        draft.remove(.pitches)
        draft.gradeSystem = .uiaa
        #expect(preview.result(for: draft) == .routes(0))
    }

    @Test
    func removableTagsIncludeValuesAndClearOnlyTheirOwnBounds() {
        var filters = RouteFilters(
            gradeSystem: .fontainebleau, gradeMin: "4A", gradeMax: "6A",
            styles: [.overhang, .slab], lengthMin: 4, lengthMax: 29, pitchesMin: 1, pitchesMax: 3
        )
        #expect(filters.activeTags.map { filters.title(for: $0) } == [
            "Fontainebleau", "4A–6A", "Slab", "Overhang", "4–29 m", "1–3 pitches",
        ])
        filters.remove(.length)
        #expect(filters.lengthMin == nil && filters.lengthMax == nil)
        #expect(filters.pitchesMin == 1 && filters.pitchesMax == 3)
        filters.remove(.grade)
        #expect(filters.gradeSystem == .fontainebleau)
        filters.gradeMin = "6A+"
        #expect(filters.title(for: .grade) == "From 6A+")
        filters.remove(.gradeSystem)
        #expect(filters.gradeMin == nil && filters.gradeSystem == nil)
        filters.pitchesMax = 1
        #expect(filters.title(for: .pitches) == "1 pitch")
        for tag in filters.activeTags { filters.remove(tag) }
        #expect(filters.isEmpty)
    }

    @Test
    func unavailableCountsAreDifferentFromAnEmptyResult() {
        let preview = RouteFilterPreview.unavailable
        #expect(preview.result(for: .init()).title == "Retry Count")
        #expect(FilterResult.loading.title == "Done")
        #expect(FilterResult.areas(0).title == "Done")
        #expect(FilterResult.routes(0).title == "Done")
    }

    private func area(_ id: String, longitude: Double = 11) -> ClimbingArea {
        ClimbingArea(
            id: id, name: id, type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [longitude, 49])
        )
    }

    private func entry(
        _ id: String, parent: String = "one", longitude: Double = 11,
        style: ClimbingRoute.Style = .slab, precision: ClimbingRoute.LocationPrecision? = nil
    ) -> MapRoute {
        MapRoute(climbingAreaId: parent, route: ClimbingRoute(
            id: id, areaId: "sector", name: id,
            location: GeoJSONPoint(type: "Point", coordinates: [longitude, 49]),
            discipline: .sport, grade: .init(system: .french, value: "6a", rank: 10),
            styles: [style], lengthMeters: 29, pitches: 2, description: nil,
            locationPrecision: precision
        ))
    }
}
