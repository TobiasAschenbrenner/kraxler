import SwiftUI

#if DEBUG
    extension ClimbingArea {
        fileprivate static let basCuvierPreview = ClimbingArea(
            id: "bas-cuvier",
            name: "Bas Cuvier",
            type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [2.63823, 48.44704])
        )

        fileprivate static let roethelfelsPreview = ClimbingArea(
            id: "roethelfels",
            name: "Röthelfels",
            type: .climbingArea,
            location: GeoJSONPoint(type: "Point", coordinates: [11.24633, 49.74745])
        )
    }

    @MainActor
    private func previewMap(areas: [ClimbingArea] = [], error: String? = nil) -> some View {
        MapCanvas(
            camera: MapCamera(),
            model: MapScreenModel(apiClient: APIClient(), initialAreas: areas, initialErrorMessage: error),
            connectionRevision: 0,
            loadsRemoteAreas: false,
            showsLocation: false,
            selectedAreaID: nil,
            coveredHeight: 0,
            filters: RouteFilters(),
            selectMarker: { _ in },
            onEmptyTap: {}
        )
    }

    #Preview("Areas loaded") {
        previewMap(areas: [.basCuvierPreview, .roethelfelsPreview])
    }

    #Preview("Loading error") {
        previewMap(error: "The preview API is unavailable.")
    }
#endif
