import Foundation

// A route may belong to a sector. Map filtering needs the parent crag's ID.
nonisolated struct MapRoute: Codable, Hashable, Identifiable, Sendable {
    let climbingAreaId: String
    let route: ClimbingRoute

    var id: String { route.id }
    var hasVerifiedStart: Bool { route.locationPrecision == .route }
}
