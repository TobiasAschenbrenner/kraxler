import SwiftUI

extension ClimbingRoute.Topo {
    // Older downloads identify the route by a number printed on that image.
    var numberCaption: String? {
        id.hasPrefix("single-line-") || id.hasPrefix("highlighted-") ? nil : routeNumber
    }

    var imageDescription: String {
        if id.hasPrefix("single-line-") { return "Topo showing the route line" }
        if id.hasPrefix("highlighted-") { return "Topo with the selected route highlighted in yellow" }
        return "Topo showing route number \(routeNumber)"
    }
}

struct RouteTopoSection: View {
    @State private var gallery: TopoGallery

    init(photos: [TopoPhoto]) {
        _gallery = State(initialValue: TopoGallery(photos: photos))
    }

    var body: some View {
        let photos = gallery.photos
        let single = photos.count == 1
        CardSection(title: "Route Topo") {
            Color.clear
                .aspectRatio(TopoStripLayout.aspectRatio(for: photos), contentMode: .fit)
                .overlay { TopoStrip(gallery: gallery) }
                .padding(.horizontal, single ? 0 : -KraxlerDesign.pagePadding)
                .environment(\.isScrollEnabled, true)

            if photos.contains(where: { $0.topo.numberCaption != nil }) {
                let caption = photos[gallery.index].topo.numberCaption
                Label("Route number \(caption ?? "")", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .opacity(caption == nil ? 0 : 1)
                    .accessibilityHidden(caption == nil)
            }
        }
    }
}
