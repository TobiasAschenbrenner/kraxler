import SwiftUI

struct MapMarkerButton: View {
    let marker: ClimbingMarker
    let selectedAreaID: String?
    let selectedRouteID: String?
    let focus: MapRoute?
    let select: (ClimbingMarker) -> Void

    var body: some View {
        Button {
            select(marker)
        } label: {
            symbol
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(marker.id)
    }

    @ViewBuilder
    private var symbol: some View {
        if let focus {
            RouteDot(routes: [focus], isSelected: true)
        } else {
            switch marker {
            case .areas(let areas, let nearby):
                AreaPin(
                    count: areas.count + nearby.count,
                    isSelected: areas.contains { $0.id == selectedAreaID }
                )
            case .routes(let routes):
                RouteDot(routes: routes, isSelected: routes.contains { $0.id == selectedRouteID })
            }
        }
    }

    private var label: String {
        if let focus { return "\(focus.route.name), \(focus.route.grade.value)" }
        switch marker {
        case .areas(let areas, let nearby):
            if !nearby.isEmpty { return "\(areas.count) climbing areas and \(nearby.count) routes" }
            return areas.count == 1 ? areas[0].name : "\(areas.count) climbing areas"
        case .routes(let routes):
            guard routes.count == 1 else { return "\(routes.count) routes" }
            let route = routes[0].route
            return "\(route.name), \(route.grade.value)"
        }
    }
}

private let symbolSize: CGFloat = 26
private let ink = Color(red: 0.035, green: 0.18, blue: 0.31)
private let ice = Color(red: 0.62, green: 0.91, blue: 1)

struct AreaPin: View {
    let count: Int
    let isSelected: Bool

    private let width: CGFloat = 22.6
    private var isFan: Bool { count > 1 }

    var body: some View {
        ZStack {
            if isFan {
                pin(.cyan).offset(x: -6, y: 1)
                pin(ice).offset(x: 6, y: 1)
            }
            pin(isSelected ? KraxlerDesign.accent : ink)
                .overlay {
                    Group {
                        if isFan {
                            MarkerCount(count: count, kind: .areaPin)
                        } else {
                            Image("KraxlerMark")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 14)
                        }
                    }
                    .foregroundStyle(.white)
                    .offset(y: (width - symbolSize) / 2)
                }
        }
        .animation(.snappy(duration: 0.18), value: isSelected)
    }

    private func pin(_ color: Color) -> some View {
        PinShape().fill(color)
            .overlay { PinShape().stroke(.white, lineWidth: 1.4) }
            .frame(width: width, height: symbolSize)
    }
}

/// A circular head with two tangent sides and a small rounded tip.
private struct PinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2
        let center = CGPoint(x: rect.midX, y: rect.minY + radius)
        // The straight edges meet both circles at 45 degrees.
        let diagonal = CGFloat(2).squareRoot()
        let tipRadius = max(0, (radius * diagonal - (rect.maxY - center.y)) / (diagonal - 1))
        var path = Path()
        path.addArc(
            center: center, radius: radius,
            startAngle: .degrees(135), endAngle: .degrees(405), clockwise: false
        )
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.maxY - tipRadius), radius: tipRadius,
            startAngle: .degrees(45), endAngle: .degrees(135), clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

struct MarkerCount: View {
    enum Kind { case areaPin, routeDot }

    let count: Int
    let kind: Kind

    // Small route counts need to stand apart from individual route grades.
    static func label(for count: Int, kind: Kind) -> String {
        switch count {
        case ..<100 where kind == .routeDot: "×\(count)"
        case ..<10_000: String(count)
        case ..<1_000_000: "\(count / 1_000)k"
        default: "1M+"
        }
    }

    var body: some View {
        Text(verbatim: Self.label(for: count, kind: kind))
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .padding(.horizontal, 2)
    }
}

private struct RouteDot: View {
    let routes: [MapRoute]
    let isSelected: Bool
    private var stacked: Bool { routes.count > 1 }

    var body: some View {
        ZStack {
            if stacked {
                Circle().fill(ice).offset(x: -5, y: -3)
                Circle().fill(KraxlerDesign.accent).offset(x: 5, y: -3)
            }
            Circle().fill(isSelected ? KraxlerDesign.accent : (stacked ? ink : ice))
                .overlay { Circle().stroke(stacked ? .white : ink, lineWidth: 1.6) }
            if stacked {
                MarkerCount(count: routes.count, kind: .routeDot)
            } else {
                Text(routes[0].route.grade.value)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 3)
            }
        }
        .frame(width: symbolSize, height: symbolSize)
    }
}
