import Foundation

enum MapCard: Hashable {
    case search
    case area(ClimbingArea)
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
        case .library: "library"
        case .profile: "profile"
        }
    }

    var heightFraction: CGFloat {
        switch self {
        case .search, .area: 0.56
        case .library: 0.64
        case .profile: 0.8
        }
    }
}
