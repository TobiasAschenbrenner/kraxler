import Foundation

nonisolated struct SearchResults: Codable, Equatable, Sendable {
    let areas: [ClimbingArea]
    let routes: [ClimbingRoute]

    // A downloaded route can belong to a saved parent whose name didn't
    // match the query. Keep that context out of the list of area matches.
    var downloadedParents: [String: ClimbingArea] = [:]
    private enum CodingKeys: String, CodingKey { case areas, routes }

    var isEmpty: Bool {
        areas.isEmpty && routes.isEmpty
    }
}
