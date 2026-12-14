import SwiftUI

struct SummitArtwork: View {
    let stamp: SummitStamp
    @State private var downloadedImage: UIImage?

    var body: some View {
        ridge
            .overlay {
                if let downloadedImage {
                    Image(uiImage: downloadedImage).resizable().scaledToFill()
                } else if stamp.localTopo == nil, let topo = stamp.route.topos?.first {
                    AsyncImage(url: topo.imageUrl) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: stamp.localTopo) {
                guard let url = stamp.localTopo else { return }
                let data = await Task.detached(priority: .utility) {
                    try? Data(contentsOf: url, options: .mappedIfSafe)
                }.value
                guard !Task.isCancelled, let data else { return }
                downloadedImage = UIImage(data: data)
            }
    }

    // The illustrated ridge also fills the ticket for routes without a photo.
    private var ridge: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 300, y: size.height / 190)
            func face(_ color: Color, _ points: [CGPoint]) {
                var outline = Path()
                outline.addLines(points)
                outline.closeSubpath()
                context.fill(outline, with: .color(color))
            }
            let sky = Gradient(colors: [
                Color(red: 0.41, green: 0.77, blue: 0.91),
                Color(red: 1, green: 0.89, blue: 0.69),
            ])
            context.fill(Path(CGRect(x: 0, y: 0, width: 300, height: 190)),
                         with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 135)))
            let ivory = Color(red: 1, green: 0.98, blue: 0.87)
            let distant = Color(red: 0.42, green: 0.66, blue: 0.74)
            let rock = Color(red: 0.11, green: 0.39, blue: 0.51)
            let near = Color(red: 0.04, green: 0.2, blue: 0.3)
            context.fill(Path(ellipseIn: CGRect(x: 189, y: 19, width: 58, height: 58)), with: .color(ivory))
            face(distant, [.init(x: 0, y: 78), .init(x: 35, y: 56), .init(x: 125, y: 127),
                           .init(x: 202, y: 68), .init(x: 225, y: 91), .init(x: 278, y: 51),
                           .init(x: 300, y: 73), .init(x: 300, y: 190), .init(x: 0, y: 190)])
            face(rock, [.init(x: 0, y: 140), .init(x: 71, y: 81), .init(x: 89, y: 85),
                        .init(x: 134, y: 32), .init(x: 160, y: 66), .init(x: 172, y: 69),
                        .init(x: 274, y: 166), .init(x: 0, y: 190)])
            face(near, [.init(x: 134, y: 32), .init(x: 151, y: 97), .init(x: 173, y: 123),
                        .init(x: 215, y: 157), .init(x: 260, y: 153), .init(x: 172, y: 69),
                        .init(x: 160, y: 66)])
            face(ivory, [.init(x: 101, y: 71), .init(x: 134, y: 32), .init(x: 160, y: 66),
                         .init(x: 138, y: 54), .init(x: 125, y: 73), .init(x: 124, y: 57)])
            face(near, [.init(x: 0, y: 99), .init(x: 87, y: 144), .init(x: 129, y: 156),
                        .init(x: 226, y: 120), .init(x: 300, y: 85), .init(x: 300, y: 190),
                        .init(x: 0, y: 190)])
        }
    }
}
