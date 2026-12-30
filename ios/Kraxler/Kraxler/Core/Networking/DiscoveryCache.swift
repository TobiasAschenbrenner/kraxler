import Foundation

/// Reuse the area index even if Search closed before route summaries arrived.
@MainActor
final class DiscoveryCache {
    struct Snapshot {
        let date: Date
        let revision: Int
        let areas: [ClimbingArea]
        let window: MapBounds?
        let entries: [MapRoute]

        func covers(_ bounds: MapBounds) -> Bool {
            window?.covers(bounds) == true
        }
    }

    // A name search returns area IDs. Reuse the index already loaded for
    // suggestions, including the parent crag for routes inside sectors.
    func area(for route: ClimbingRoute) -> ClimbingArea? {
        guard let latest else { return nil }
        let parent = latest.entries.first { $0.id == route.id }?.climbingAreaId
        return latest.areas.first { $0.id == (parent ?? route.areaId) }
    }

    private var latest: Snapshot?
    private var pending: (revision: Int, task: Task<Snapshot, Error>)?
    private let lifetime: TimeInterval = 5 * 60

    func index(revision: Int, client: APIClient) async throws -> Snapshot {
        if let latest, latest.revision == revision,
           Date.now.timeIntervalSince(latest.date) < lifetime { return latest }
        if let pending, pending.revision == revision { return try await pending.task.value }

        // A first tap can join the map's request. Closing Search only cancels its route work.
        pending?.task.cancel()
        let task = Task {
            defer { if pending?.revision == revision { pending = nil } }
            let areas = try await client.areas(in: .world)
            try Task.checkCancellation()
            let result = Snapshot(date: .now, revision: revision, areas: areas, window: nil, entries: [])
            latest = result
            return result
        }
        pending = (revision, task)
        return try await task.value
    }

    func summaries(in window: MapBounds, for index: Snapshot, client: APIClient) async throws -> Snapshot {
        if index.covers(window) { return index }
        let entries = try await client.mapRoutes(in: window)
        try Task.checkCancellation()
        let result = Snapshot(date: index.date, revision: index.revision, areas: index.areas,
                              window: window, entries: entries)
        if latest?.date == index.date { latest = result }
        return result
    }
}
