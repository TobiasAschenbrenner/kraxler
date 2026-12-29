import Foundation

/// Only online summaries are reusable. Changes to connectivity invalidate the whole snapshot.
@MainActor
final class DiscoveryCache {
    struct Snapshot {
        let date: Date
        let revision: Int
        let areas: [ClimbingArea]
        let window: MapBounds
        let entries: [MapRoute]

        func prepare(ordered: [(ClimbingArea, Double?)]) async -> SearchDiscovery {
            await SearchDiscovery.prepare(ordered: ordered, entries: entries, source: .remote, window: window)
        }
    }

    private var latest: Snapshot?
    private let lifetime: TimeInterval = 5 * 60

    private func snapshot(for revision: Int) -> Snapshot? {
        guard let latest, latest.revision == revision,
              Date.now.timeIntervalSince(latest.date) < lifetime else { return nil }
        return latest
    }

    func areas(revision: Int, client: APIClient) async throws -> [ClimbingArea] {
        if let cached = snapshot(for: revision) { return cached.areas }
        return try await client.areas(in: .world)
    }

    func summaries(in window: MapBounds, areas: [ClimbingArea], revision: Int,
                   client: APIClient) async throws -> Snapshot {
        if let cached = snapshot(for: revision), cached.window.covers(window) { return cached }
        let entries = try await client.mapRoutes(in: window)
        try Task.checkCancellation()
        let result = Snapshot(date: .now, revision: revision, areas: areas, window: window, entries: entries)
        latest = result
        return result
    }
}
