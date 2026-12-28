import SwiftUI

extension ClimbingRoute.Topo {
    // Each rendered view has a distinct ID for offline caching. Downloads
    // saved before the line overlays still need their printed route numbers.
    private var needsNumber: Bool {
        !id.hasPrefix("single-line-") && !id.hasPrefix("highlighted-")
    }

    var imageDescription: String {
        if id.hasPrefix("single-line-") { return "Topo showing the route line" }
        if id.hasPrefix("highlighted-") { return "Topo with the selected route highlighted in yellow" }
        return "Topo showing route number \(routeNumber)"
    }

    static func captionIDs(for topos: [Self]) -> Set<String> {
        let numbered = topos.filter { $0.needsNumber }
        guard let last = numbered.last else { return [] }
        if numbered.allSatisfy({ $0.routeNumber == last.routeNumber }) {
            return [last.id]
        }
        return Set(numbered.map(\.id))
    }
}

struct RouteTopoSection: View {
    let topos: [ClimbingRoute.Topo]
    let localImageURLs: [String: URL]

    var body: some View {
        let captions = ClimbingRoute.Topo.captionIDs(for: topos)
        CardSection(title: "Route topo") {
            ForEach(topos) { topo in
                RouteTopoCard(
                    topo: topo, showNumber: captions.contains(topo.id),
                    localImageURL: localImageURLs[topo.id]
                )
            }
        }
    }
}

private struct TopoNumber: View {
    let number: String

    var body: some View {
        Label("Route number \(number)", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
    }
}

private struct RouteTopoCard: View {
    let topo: ClimbingRoute.Topo
    let showNumber: Bool
    var localImageURL: URL? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: KraxlerDesign.sectionHeadingGap) {
            Group {
                if let localImageURL {
                    LocalTopoImage(url: localImageURL, imageDescription: topo.imageDescription)
                } else {
                    remoteImage
                }
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius))

            if showNumber { TopoNumber(number: topo.routeNumber) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("route-topo-\(topo.id)")
    }

    private var remoteImage: some View {
        AsyncImage(url: topo.imageUrl) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(topo.imageDescription)
            case .failure:
                ContentUnavailableView(
                    "Topo unavailable",
                    systemImage: "photo",
                    description: Text("Connect to the internet to load this image.")
                )
                .frame(minHeight: 160)
            default:
                TopoPlaceholder()
            }
        }
    }
}

private struct LocalTopoImage: View {
    let url: URL
    let imageDescription: String
    @State private var imageData: Data?
    @State private var failed = false

    var body: some View {
        Group {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(imageDescription)
                    .accessibilityValue("Available offline")
                    .accessibilityIdentifier("offline-topo-image")
            } else if failed {
                ContentUnavailableView("Topo unavailable", systemImage: "photo")
                    .frame(minHeight: 160)
            } else {
                TopoPlaceholder()
            }
        }
        .task(id: url) {
            imageData = nil
            failed = false
            do {
                let file = url
                let data = try await Task.detached(priority: .userInitiated) {
                    try Data(contentsOf: file, options: .mappedIfSafe)
                }.value
                guard !Task.isCancelled else { return }
                if UIImage(data: data) == nil { failed = true } else { imageData = data }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

private struct TopoPlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
            .fill(.quaternary)
            .frame(height: 160)
            .accessibilityLabel("Loading topo")
    }
}
