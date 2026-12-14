import MapboxMaps
import SwiftUI

struct MapCanvas: View {
    @Bindable var camera: MapCamera
    let model: MapScreenModel
    let connectionRevision: Int
    let loadsRemoteAreas: Bool
    let showsLocation: Bool
    let selectedAreaID: String?
    let coveredHeight: CGFloat
    let selectArea: (ClimbingArea) -> Void
    let onEmptyTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var requestedBounds = MapBounds(west: 1.65, south: 48.05, east: 12.15, north: 50.15)

    var body: some View {
        GeometryReader { geometry in
            MapReader { proxy in
                MapboxMaps.Map(viewport: $camera.viewport) {
                    ForEvery(model.visibleAreas) { area in
                        MapViewAnnotation(coordinate: area.location.coordinate) {
                            Button {
                                selectArea(area)
                            } label: {
                                MapAreaMarker(isSelected: selectedAreaID == area.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(area.name)
                            .accessibilityIdentifier("map-area-\(area.id)")
                        }
                        .allowOverlap(false)
                        .priority(area.type.annotationPriority)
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
                }
                .onMapIdle { _ in
                    updateVisibleBounds(using: proxy, mapSize: geometry.size)
                }
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            MapLoadStatusView(status: model.loadStatus) {
                Task { await model.loadAreas(in: requestedBounds, force: true) }
            }
        }
        .task(id: MapRequestKey(bounds: requestedBounds, connectionRevision: connectionRevision)) {
            guard loadsRemoteAreas else { return }
            await model.loadAreas(in: requestedBounds, force: true)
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

    private func updateVisibleBounds(using proxy: MapProxy, mapSize: CGSize) {
        guard mapSize.width > 0, mapSize.height > 0, let map = proxy.map else { return }

        let bounds = map.coordinateBounds(for: CGRect(origin: .zero, size: mapSize))
        requestedBounds = MapBounds(southwest: bounds.southwest, northeast: bounds.northeast)
        let state = map.cameraState
        camera.scale = CompactMapScale(latitude: state.center.latitude, zoom: state.zoom)
    }
}

extension ClimbingArea.AreaType {
    fileprivate var annotationPriority: Int {
        switch self {
        case .region:
            0
        case .climbingArea:
            2
        case .sector:
            1
        }
    }
}

private struct MapRequestKey: Hashable {
    let bounds: MapBounds
    let connectionRevision: Int
}
