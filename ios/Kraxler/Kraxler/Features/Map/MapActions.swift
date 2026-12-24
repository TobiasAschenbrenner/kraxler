import SwiftUI

struct MapActions: View {
    let camera: MapCamera
    let card: MapCard?
    let hand: MapHand
    let availableHeight: CGFloat
    let locationAccess: LocationAccessAction
    let hasFilters: Bool
    let onSearch: () -> Void
    let onFilters: () -> Void
    let onLibrary: () -> Void
    let onLocate: () -> Void

    var body: some View {
        let count = card == nil || card == .profile ? 4 : 3
        let rotated = camera.bearing != 0
        let slots = count + (rotated ? 1 : 0)
        let size = KraxlerDesign.controlSize
        let space = availableHeight - (card == .profile ? 12 : 86)
        let gap = min(KraxlerDesign.sectionSpacing, max(8, (space - CGFloat(slots) * size) / CGFloat(slots - 1)))
        let moveCompass = rotated && space < CGFloat(slots) * (size + gap) - gap
        GlassEffectContainer(spacing: min(gap, KraxlerDesign.controlSpacing)) {
            VStack(spacing: gap) {
                if rotated && !moveCompass { MapCompass(camera: camera) }
                if card != .search {
                    Button(action: onSearch) {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search climbing areas and routes")
                    .accessibilityIdentifier("map-search-button")
                }
                if card?.showsMapFilter ?? true {
                    Button(action: onFilters) {
                        Image(systemName: KraxlerDesign.filterIcon)
                    }
                    .buttonStyle(KraxlerIconButtonStyle(
                        foregroundStyle: hasFilters ? KraxlerDesign.actionColor : .primary
                    ))
                    .accessibilityLabel("Filter routes")
                    .accessibilityValue(hasFilters ? "Filters active" : "No filters")
                    .accessibilityIdentifier("map-filter-button")
                }
                if card != .library {
                    Button(action: onLibrary) {
                        Image(systemName: "bookmark")
                    }
                    .accessibilityLabel("Library")
                    .accessibilityIdentifier("map-library-button")
                }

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
            .overlay(alignment: .top) {
                if moveCompass {
                    MapCompass(camera: camera)
                        .offset(x: (hand == .left ? 1 : -1) * (size + gap))
                }
            }
            .buttonStyle(KraxlerIconButtonStyle(foregroundStyle: .primary))
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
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
