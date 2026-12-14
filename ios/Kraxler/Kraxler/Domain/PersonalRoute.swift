import Foundation

nonisolated struct PersonalRouteState: Codable, Equatable, Sendable {
    let routeId: String
    let isSaved: Bool
    let isTicked: Bool
    let tickedAt: String?

    static func empty(routeID: String) -> PersonalRouteState {
        PersonalRouteState(
            routeId: routeID,
            isSaved: false,
            isTicked: false,
            tickedAt: nil
        )
    }
}

nonisolated struct PersonalRoute: Codable, Hashable, Identifiable, Sendable {
    let route: ClimbingRoute
    let areaName: String?
    let climbingAreaId: String?
    let routeId: String
    let isSaved: Bool
    let isTicked: Bool
    let tickedAt: String?

    init(
        route: ClimbingRoute,
        areaName: String? = nil,
        climbingAreaId: String? = nil,
        routeId: String,
        isSaved: Bool,
        isTicked: Bool,
        tickedAt: String?
    ) {
        self.route = route
        self.areaName = areaName
        self.climbingAreaId = climbingAreaId
        self.routeId = routeId
        self.isSaved = isSaved
        self.isTicked = isTicked
        self.tickedAt = tickedAt
    }

    var id: String { routeId }

    var state: PersonalRouteState {
        PersonalRouteState(
            routeId: routeId,
            isSaved: isSaved,
            isTicked: isTicked,
            tickedAt: tickedAt
        )
    }
}
