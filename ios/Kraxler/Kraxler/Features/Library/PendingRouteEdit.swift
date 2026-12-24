import Foundation

/// A missing flag means "leave this part of the server's state alone".
/// Retain the route even for a removal, which no longer has a visible Library row.
struct PendingRouteEdit: Codable {
    let version: UUID
    let route: ClimbingRoute
    let areaName: String?
    let climbingAreaID: String?
    let saved: Bool?
    let ticked: Bool?

    init(route: ClimbingRoute, areaName: String?, climbingAreaID: String?,
         from previous: PersonalRouteState, to next: PersonalRouteState, replacing older: Self?) {
        version = UUID()
        self.route = route
        self.areaName = areaName ?? older?.areaName
        self.climbingAreaID = climbingAreaID ?? older?.climbingAreaID
        saved = previous.isSaved != next.isSaved ? next.isSaved : older?.saved
        ticked = previous.isTicked != next.isTicked ? next.isTicked : older?.ticked
    }

    func send(using client: APIClient, isCurrent: () -> Bool) async throws -> PersonalRouteState {
        let remote = try await client.personalRouteState(routeID: route.id)
        try Task.checkCancellation()
        guard isCurrent(), remote.routeId == route.id else { throw CancellationError() }

        let desiredSave = saved ?? remote.isSaved
        let desiredTick = ticked ?? remote.isTicked
        // The last PUT may have succeeded even if its response was lost.
        if remote.isSaved == desiredSave && remote.isTicked == desiredTick { return remote }
        let result = try await client.updatePersonalRouteState(
            routeID: route.id, isSaved: desiredSave, isTicked: desiredTick
        )
        guard result.routeId == route.id, result.isSaved == desiredSave,
              result.isTicked == desiredTick else { throw APIClientError.invalidResponse }
        return result
    }
}
