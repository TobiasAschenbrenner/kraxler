import Foundation
import Observation

@MainActor
@Observable
final class MapMarkerStore {
    private(set) var markers: [ClimbingMarker] = []
    private(set) var areaBounds: MapBounds?
    private(set) var routeBounds: MapBounds?
    private(set) var routeStatus = MapScreenModel.LoadStatus.idle
    private(set) var zoom = 4.75

    private var filters = RouteFilters()
    private var areas: [ClimbingArea] = []
    private var routes: [MapRoute] = []
    private var requestID = UUID()

    var needsRoutes: Bool { zoom >= MarkerLayout.prefetchZoom || !filters.isEmpty }

    func updateAreas(_ areas: [ClimbingArea]) {
        self.areas = areas
        refreshMarkers()
    }

    func updateFilters(_ filters: RouteFilters) {
        guard filters != self.filters else { return }
        self.filters = filters
        refreshMarkers()
    }

    func updateZoom(_ zoom: Double) {
        guard zoom.isFinite else { return }
        // A pan can produce dozens of callbacks per second. Layout only changes
        // at quarter zoom steps, independently of camera center and bearing.
        let step = floor(zoom * 4) / 4
        guard self.zoom != step else { return }
        self.zoom = step
        refreshMarkers()
    }

    func updateWindow(_ visible: MapBounds) {
        guard !visible.queryRegions.isEmpty else { return }
        // Request the next window before the visible screen reaches an edge.
        let needed = visible.padded(by: 0.15)
        if areaBounds?.covers(needed) != true {
            areaBounds = visible.padded(by: 0.5)
        }
        guard needsRoutes, routeBounds?.covers(needed) != true else { return }
        routeBounds = visible.padded(by: 0.5)
        requestID = UUID()
    }

    func loadRoutes(in bounds: MapBounds, fetch: (MapBounds) async throws -> [MapRoute]) async {
        guard bounds == routeBounds else { return }
        let id = UUID()
        requestID = id
        routeStatus = .loading
        do {
            let response = try await fetch(bounds)
            guard !Task.isCancelled, id == requestID else { return }
            routes = response
            refreshMarkers()
            routeStatus = .loaded
        } catch {
            guard !Task.isCancelled, id == requestID else { return }
            routeStatus = .failed("Couldn’t load routes.")
        }
    }

    private func refreshMarkers() {
        markers = MarkerLayout.markers(areas: areas, routes: routes, filters: filters, zoom: zoom)
    }
}
