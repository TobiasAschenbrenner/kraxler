import SwiftUI

struct RouteTopoSection: View {
    let topos: [ClimbingRoute.Topo]
    let localImageURLs: [String: URL]

    private var commonNumber: String? {
        guard topos.count > 1, let first = topos.first,
              topos.allSatisfy({ $0.routeNumber == first.routeNumber }) else { return nil }
        return first.routeNumber
    }

    var body: some View {
        let number = commonNumber
        VStack(alignment: .leading, spacing: KraxlerDesign.sectionHeadingGap) {
            HStack {
                CardSectionHeading(title: "Route topo")
                if let number {
                    Spacer()
                    TopoNumber(number: number)
                        .padding(.trailing, KraxlerDesign.pagePadding)
                }
            }
            ForEach(topos) { topo in
                RouteTopoCard(topo: topo, showNumber: number == nil, localImageURL: localImageURLs[topo.id])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if let localImageURL {
                    LocalTopoImage(url: localImageURL, routeNumber: topo.routeNumber)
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
                    .accessibilityLabel("Topo showing route number \(topo.routeNumber)")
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
    let routeNumber: String
    @State private var imageData: Data?
    @State private var failed = false

    var body: some View {
        Group {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("Topo showing route number \(routeNumber)")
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
