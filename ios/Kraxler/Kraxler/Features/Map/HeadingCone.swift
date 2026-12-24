import UIKit

/// A north-facing image centered on the location dot. Mapbox rotates it with the compass.
enum HeadingCone {
    static let image: UIImage = {
        let radius: CGFloat = 46
        let center = CGPoint(x: radius, y: radius)
        let halfAngle = CGFloat.pi / 10
        let blue = UIColor(red: 0, green: 0.56, blue: 1, alpha: 1)
        let colors = [blue.withAlphaComponent(0.65).cgColor, blue.withAlphaComponent(0).cgColor]
        let size = CGSize(width: 2 * radius, height: 2 * radius)

        return UIGraphicsImageRenderer(size: size).image { renderer in
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil
            ) else { return }

            let context = renderer.cgContext
            context.move(to: center)
            context.addArc(
                center: center, radius: radius,
                startAngle: -.pi / 2 - halfAngle, endAngle: -.pi / 2 + halfAngle, clockwise: false
            )
            context.closePath()
            context.clip()
            context.drawRadialGradient(
                gradient, startCenter: center, startRadius: 11,
                endCenter: center, endRadius: radius, options: []
            )
        }
    }()
}
