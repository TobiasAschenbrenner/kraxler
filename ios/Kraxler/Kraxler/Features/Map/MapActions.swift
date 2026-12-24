import SwiftUI

struct MapActions: View {
    let camera: MapCamera
    let locationAccess: LocationAccessAction
    let hasFilters: Bool
    let onSearch: () -> Void
    let onFilters: () -> Void
    let onLibrary: () -> Void
    let onLocate: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: KraxlerDesign.controlSpacing) {
            VStack(spacing: KraxlerDesign.sectionSpacing) {
                MapCompass(camera: camera)
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search climbing areas and routes")
                .accessibilityIdentifier("map-search-button")

                Button(action: onFilters) {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(KraxlerIconButtonStyle(
                    foregroundStyle: hasFilters ? KraxlerDesign.actionColor : .primary
                ))
                .accessibilityLabel("Filter routes")
                .accessibilityValue(hasFilters ? "Filters active" : "No filters")
                .accessibilityIdentifier("map-filter-button")

                Button(action: onLibrary) {
                    Image(systemName: "bookmark")
                }
                .accessibilityLabel("Library")
                .accessibilityIdentifier("map-library-button")

                Button(action: onLocate) {
                    Image(systemName: locationIcon)
                }
                .buttonStyle(KraxlerIconButtonStyle())
                .accessibilityLabel(locationLabel)
                .accessibilityIdentifier(
                    locationAccess == .requestLocation
                        ? "map-user-location-button" : "map-location-permission-button"
                )
            }
            .buttonStyle(KraxlerIconButtonStyle(foregroundStyle: .primary))
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, 28)
    }

    private var locationIcon: String {
        switch locationAccess {
        case .requestAuthorization: "location"
        case .requestLocation: "location.fill"
        case .openSettings: "location.slash"
        }
    }

    private var locationLabel: String {
        switch locationAccess {
        case .requestAuthorization: "Allow location access"
        case .requestLocation: "Show my location"
        case .openSettings: "Open location settings"
        }
    }
}

private struct MapCompass: View {
    let camera: MapCamera
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if camera.bearing != 0 {
            Button {
                camera.resetNorth(animated: !reduceMotion)
            } label: {
                ZStack {
                    Circle()
                        .stroke(.secondary, style: StrokeStyle(lineWidth: 3, dash: [1, 4]))
                        .frame(width: 38, height: 38)
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                        .offset(y: -15)
                        .rotationEffect(.degrees(-Double(camera.bearing)))
                    Text("N").font(.subheadline.bold())
                }
            }
            .accessibilityLabel("Reset map to north")
            .accessibilityValue("\(camera.bearing) degrees")
            .accessibilityIdentifier("map-compass")
        }
    }
}
