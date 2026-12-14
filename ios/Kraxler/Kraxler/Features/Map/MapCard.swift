import Foundation

enum MapCard: Hashable {
    case search
    case area(ClimbingArea)
    case markers(ClimbingMarker)
    case library
    case profile

    var areaID: String? {
        if case .area(let area) = self { return area.id }
        return nil
    }

    var identifier: String {
        switch self {
        case .search: "map-search"
        case .area: "area-detail"
        case .markers(.areas): "area-group"
        case .markers(.routes(let routes)): routes.count == 1 ? "map-route" : "route-group"
        case .library: "library"
        case .profile: "profile"
        }
    }

    var heightFraction: CGFloat {
        switch self {
        case .search, .area, .markers: 0.56
        case .library: 0.64
        case .profile: 0.8
        }
    }
}
