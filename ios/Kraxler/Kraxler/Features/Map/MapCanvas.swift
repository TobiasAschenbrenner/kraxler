import MapboxMaps
import SwiftUI

struct MapCanvas: View {
    @Bindable var camera: MapCamera
    let model: MapScreenModel
    let connectionRevision: Int
    let loadsRemoteAreas: Bool
    let showsLocation: Bool
    let selectedAreaID: String?
    var selectedRouteID: String? = nil
    let coveredHeight: CGFloat
    let filters: RouteFilters
    let selectMarker: (ClimbingMarker) -> Void
    let onEmptyTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var retry = 0

    private var store: MapMarkerStore { model.markerStore }

    private var status: MapScreenModel.LoadStatus {
        if case .failed = model.loadStatus { return model.loadStatus }
        if store.needsRoutes, case .failed = store.routeStatus { return store.routeStatus }
        if !filters.isEmpty, store.markers.isEmpty, store.routeStatus == .loading { return .loading }
        return model.loadStatus
    }

    var body: some View {
        GeometryReader { geometry in
            MapReader { proxy in
                MapboxMaps.Map(viewport: $camera.viewport) {
                    ForEvery(store.markers) { marker in
                        MapViewAnnotation(coordinate: marker.coordinate) {
                            MapMarkerButton(
                                marker: marker, selectedAreaID: selectedAreaID,
                                selectedRouteID: selectedRouteID, select: selectMarker
                            )
                        }
                        // We resolve collisions as groups. Mapbox must not discard
                        // interactive pins near padding, other pins or the puck.
                        .allowOverlap(true)
                        .allowOverlapWithPuck(true)
                        .ignoreCameraPadding(true)
                    }

                    if showsLocation {
                        Puck2D(bearing: .heading)
                    }

                    TapInteraction { _ in
                        onEmptyTap()
                        return true
                    }
                }
                .mapStyle(mapStyle)
                .ornamentOptions(ornaments)
                .onCameraChanged { event in
                    camera.updateBearing(event.cameraState.bearing)
                    store.updateZoom(event.cameraState.zoom)
                    updateWindow(using: proxy, mapSize: geometry.size)
                }
                .onMapIdle { _ in
                    guard let state = proxy.map?.cameraState else { return }
                    store.updateZoom(state.zoom)
                    updateWindow(using: proxy, mapSize: geometry.size)
                    camera.scale = CompactMapScale(latitude: state.center.latitude, zoom: state.zoom)
                }
                .onAppear { camera.locationProvider = proxy.location }
                .onChange(of: filters, initial: true) { _, value in
                    store.updateFilters(value)
                    updateWindow(using: proxy, mapSize: geometry.size)
                }
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            MapLoadStatusView(status: status) { retry += 1 }
        }
        .onChange(of: connectionRevision) { model.prepareForOfflineWindow() }
        // A brief debounce skips intermediate windows during camera animations.
        .task(id: MapRequestKey(connection: connectionRevision, retry: retry, bounds: store.areaBounds)) {
            guard loadsRemoteAreas, let bounds = store.areaBounds else { return }
            try? await Task.sleep(for: .milliseconds(130))
            guard !Task.isCancelled else { return }
            await model.loadAreas(in: bounds, force: true)
        }
        .task(id: MapRequestKey(connection: connectionRevision, retry: retry, bounds: store.routeBounds)) {
            guard loadsRemoteAreas, let bounds = store.routeBounds else { return }
            try? await Task.sleep(for: .milliseconds(130))
            guard !Task.isCancelled else { return }
            await model.loadMapRoutes(in: bounds)
        }
    }

    private var mapStyle: MapStyle {
        .standard(
            theme: .faded,
            lightPreset: colorScheme == .dark ? .night : .day,
            showPointOfInterestLabels: false,
            showTransitLabels: false,
            showPlaceLabels: true,
            showRoadLabels: true,
            show3dObjects: false
        )
    }

    private var ornaments: OrnamentOptions {
        // Move only the credits, never the camera, when a card covers the map.
        let margin = coveredHeight + 12
        return OrnamentOptions(
            scaleBar: ScaleBarViewOptions(visibility: .hidden),
            compass: CompassViewOptions(visibility: .hidden),
            logo: LogoViewOptions(position: .bottomLeading, margins: CGPoint(x: 16, y: margin)),
            attributionButton: AttributionButtonOptions(
                position: .bottomLeading,
                margins: CGPoint(x: 110, y: margin),
                tintColor: .label
            )
        )
    }

    private func updateWindow(using proxy: MapProxy, mapSize: CGSize) {
        guard mapSize.width > 0, mapSize.height > 0, let map = proxy.map else { return }
        let bounds = map.coordinateBounds(for: CGRect(origin: .zero, size: mapSize))
        store.updateWindow(MapBounds(southwest: bounds.southwest, northeast: bounds.northeast))
    }
}

private struct MapRequestKey: Hashable {
    let connection: Int
    let retry: Int
    let bounds: MapBounds?
}
