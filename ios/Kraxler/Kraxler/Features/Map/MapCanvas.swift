import Combine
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
    var hand: MapHand = .right
    let filters: RouteFilters
    let selectMarker: (ClimbingMarker) -> Void
    let onEmptyTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var retry = 0
    @State private var hasHeading = false

    private var store: MapMarkerStore { model.markerStore }

    private var status: MapScreenModel.LoadStatus {
        if case .failed = model.loadStatus { return model.loadStatus }
        if store.needsRoutes, case .failed = store.routeStatus { return store.routeStatus }
        return model.loadStatus
    }

    var body: some View {
        GeometryReader { geometry in
            MapReader { proxy in
                MapboxMaps.Map(viewport: $camera.viewport) {
                    ForEvery(store.markers) { marker in
                        let focus = marker.focusedStart(id: store.target?.start?.id)
                        MapViewAnnotation(coordinate: focus?.route.location.coordinate ?? marker.coordinate) {
                            MapMarkerButton(
                                marker: marker, selectedAreaID: selectedAreaID,
                                selectedRouteID: selectedRouteID, focus: focus, select: selectMarker
                            )
                        }
                        // We resolve collisions as groups. Mapbox must not discard
                        // interactive pins near padding, other pins or the puck.
                        .allowOverlap(true)
                        .allowOverlapWithPuck(true)
                        .ignoreCameraPadding(true)
                        .onVisibilityChanged { [weak store, id = marker.id] visible in
                            store?.setMarkerVisible(visible, id: id)
                        }
                    }

                    if showsLocation {
                        Puck2D(bearing: .heading)
                            .bearingImage(hasHeading ? HeadingCone.image : nil)
                    }

                    TapInteraction { _ in
                        onEmptyTap()
                        return true
                    }
                }
                .mapStyle(mapStyle)
                .gestureOptions(GestureOptions(pitchEnabled: false))
                .ornamentOptions(ornaments)
                .onCameraChanged { event in
                    camera.updateBearing(event.cameraState.bearing)
                    updateWindow(using: proxy, mapSize: geometry.size)
                }
                .onMapIdle { _ in
                    guard let state = proxy.map?.cameraState else { return }
                    updateWindow(using: proxy, mapSize: geometry.size)
                    camera.scale = CompactMapScale(latitude: state.center.latitude, zoom: state.zoom)
                }
                .onAppear { camera.mapProxy = proxy }
                .task(id: showsLocation) {
                    hasHeading = false
                    guard showsLocation, let location = proxy.location else { return }
                    // Without a heading Mapbox defaults to north. Show just the dot until a reading arrives.
                    let availability = location.onHeadingChange
                        .map { $0.direction.isFinite && $0.accuracy >= 0 }
                        .removeDuplicates()
                    for await available in availability.values {
                        hasHeading = available
                    }
                }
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
#if DEBUG
        // A fresh test device has no cached basemap. Load a local style so Mapbox can place real annotations.
        if AppServices.usesLocalTestMap { return .empty }
#endif
        return .standard(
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
        // Cards overlay the map. Its ornaments keep their original anchors.
        let margin: CGFloat = 12
        let side: OrnamentPosition = hand == .left ? .bottomTrailing : .bottomLeading
        return OrnamentOptions(
            scaleBar: ScaleBarViewOptions(visibility: .hidden),
            compass: CompassViewOptions(visibility: .hidden),
            logo: LogoViewOptions(position: side, margins: CGPoint(x: 16, y: margin)),
            attributionButton: AttributionButtonOptions(
                position: side,
                margins: CGPoint(x: 110, y: margin),
                tintColor: .label
            )
        )
    }

    private func updateWindow(using proxy: MapProxy, mapSize: CGSize) {
        guard mapSize.width > 0, mapSize.height > 0, let map = proxy.map else { return }
        // Two opposite screen corners miss part of the window after rotation.
        let state = map.cameraState
        let bounds = map.coordinateBoundsUnwrapped(for: CameraOptions(
            center: state.center, padding: state.padding, zoom: state.zoom, bearing: state.bearing, pitch: state.pitch
        ))
        store.updateWindow(MapBounds(southwest: bounds.southwest, northeast: bounds.northeast), zoom: state.zoom)
    }
}

private struct MapRequestKey: Hashable {
    let connection: Int
    let retry: Int
    let bounds: MapBounds?
}
