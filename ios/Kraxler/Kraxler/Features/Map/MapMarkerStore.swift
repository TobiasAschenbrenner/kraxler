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

    var target: RouteMapTarget? {
        didSet {
            if oldValue?.start != target?.start { refreshMarkers() }
        }
    }

    private var visibleBounds: MapBounds?
    private var markerBounds: MapBounds?
    @ObservationIgnored private var layout: MarkerLayout?
    private var visibleMarkerIDs: Set<String> = []
    var showsFilterPreview = false {
        didSet {
            if showsFilterPreview, let visibleBounds { updateWindow(visibleBounds) }
        }
    }

    private var filters = RouteFilters()
    private var areas: [ClimbingArea] = []
    private var routes: [MapRoute] = []
    private var requestID = UUID()

    var needsRoutes: Bool { showsFilterPreview || zoom >= MarkerLayout.prefetchZoom || !filters.isEmpty }

    var filterPreview: RouteFilterPreview {
        if case .failed = routeStatus { return .unavailable }
        guard markerBounds != nil, routeStatus == .loaded else { return .loading }
        return .map(
            markers: markers, visibleIDs: visibleMarkerIDs, routes: routes, showsStarts: zoom >= MarkerLayout.routeZoom
        )
    }

    func setMarkerVisible(_ visible: Bool, id: String) {
        if visible {
            visibleMarkerIDs.insert(id)
        } else {
            visibleMarkerIDs.remove(id)
        }
    }

    func discardRemoteContent() {
        requestID = UUID()
        routes = []
        areas = []
        layout = nil
        target = nil
        markers = []
        visibleMarkerIDs.removeAll()
        routeStatus = .idle
    }

    func updateAreas(_ areas: [ClimbingArea]) {
        self.areas = areas
        layout = nil
        refreshMarkers()
    }

    func updateFilters(_ filters: RouteFilters) {
        guard filters != self.filters else { return }
        self.filters = filters
        layout = nil
        refreshMarkers()
    }

    func updateWindow(_ visible: MapBounds, zoom cameraZoom: Double? = nil) {
        let step = floor((cameraZoom ?? zoom) * 4) / 4
        guard step.isFinite, !visible.queryRegions.isEmpty else { return }
        let zoomChanged = zoom != step
        if zoomChanged { zoom = step }
        if visibleBounds != visible { visibleBounds = visible }
        let needed = visible.padded(by: 0.15)
        let needsAreas = areaBounds?.covers(needed) != true
        // A cached region can span Europe. Shrink the drawing window before
        // switching to dots, even if all the data is already available.
        if zoomChanged || markerBounds?.covers(needed) != true {
            markerBounds = visible.padded(by: 0.5)
            if zoomChanged || !needsAreas || areaBounds == nil { refreshMarkers() }
        }
        if needsAreas {
            areaBounds = visible.padded(by: 0.5)
        }
        guard routeBounds?.covers(needed) != true else { return }
        guard needsRoutes else {
            // Moving away at area zoom also invalidates any late route response.
            if routeBounds != nil {
                requestID = UUID()
                routeBounds = nil
                routes = []
                layout = nil
                routeStatus = .idle
            }
            return
        }
        routeBounds = visible.padded(by: 0.5)
        routeStatus = .loading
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
            layout = nil
            if zoom >= MarkerLayout.routeZoom || !filters.isEmpty {
                refreshMarkers()
            }
            routeStatus = .loaded
        } catch {
            guard !Task.isCancelled, id == requestID else { return }
            routeStatus = .failed("Couldn’t load routes.")
        }
    }

    private func refreshMarkers() {
        let layout = self.layout ?? MarkerLayout(areas: areas, routes: routes, filters: filters)
        self.layout = layout
        let next = layout.markers(in: markerBounds ?? .world, zoom: zoom, focusedStart: target?.start)
        guard markers != next else { return }
        markers = next
        visibleMarkerIDs.formIntersection(markers.lazy.map(\.id))
    }
}
