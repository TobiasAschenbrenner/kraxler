import SwiftUI

extension ClimbingRoute.Discipline {
    var icon: ImageResource {
        switch self {
        case .bouldering: .boulder
        case .sport: .quickdraw
        case .trad: .wiredNut
        }
    }
}
