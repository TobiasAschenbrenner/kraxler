import SwiftUI

struct MapMarkerButton: View {
    let marker: ClimbingMarker
    let selectedAreaID: String?
    let selectedRouteID: String?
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
        switch marker {
        case .areas(let areas, let nearby):
            AreaPin(
                count: areas.count, hasNearbyRoutes: !nearby.isEmpty,
                isSelected: areas.contains { $0.id == selectedAreaID }
            )
        case .routes(let routes):
            RouteDot(routes: routes, isSelected: routes.contains { $0.id == selectedRouteID })
        }
    }

    private var label: String {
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

private struct AreaPin: View {
    let count: Int
    let hasNearbyRoutes: Bool
    let isSelected: Bool

    var body: some View {
        ZStack {
            if count > 1 || hasNearbyRoutes {
                pin(.cyan).rotationEffect(.degrees(-26), anchor: .bottom)
                pin(ice).rotationEffect(.degrees(26), anchor: .bottom)
            }
            pin(isSelected ? KraxlerDesign.accent : ink)
                .overlay {
                    if count > 1 || hasNearbyRoutes {
                        Text("×\(count)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .padding(.horizontal, 3)
                            .offset(y: -2)
                    } else {
                        Image("KraxlerMark")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(.white)
                            .frame(width: 16)
                            .offset(y: -2)
                    }
                }
        }
        .animation(.snappy(duration: 0.18), value: isSelected)
    }

    private func pin(_ color: Color) -> some View {
        PinShape().fill(color)
            .overlay { PinShape().stroke(.white, lineWidth: 1.6) }
            .frame(width: symbolSize, height: symbolSize)
    }
}

private struct PinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: rect.midX, startAngle: .degrees(180), endAngle: .zero, clockwise: false)
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY * 0.67))
        path.addQuadCurve(to: CGPoint(x: 0, y: center.y), control: CGPoint(x: 0, y: rect.maxY * 0.67))
        path.closeSubpath()
        return path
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
            Text(stacked ? "×\(routes.count)" : routes[0].route.grade.value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(stacked ? .white : ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 3)
        }
        .frame(width: symbolSize, height: symbolSize)
    }
}
