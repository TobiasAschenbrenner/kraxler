import Foundation

nonisolated struct ClimbingArea: Codable, Hashable, Identifiable, Sendable {
    enum AreaType: String, Codable, Sendable {
        case region
        case climbingArea
        case sector
    }

    let id: String
    let name: String
    let type: AreaType
    let location: GeoJSONPoint

    // Illustrative, not a claim about the local geology. Avoid the specialty
    // formations until we have explicit information for a particular crag.
    static func illustration(id: String, discipline: ClimbingRoute.Discipline?) -> String {
        let options: [Int] = switch discipline {
        case .bouldering: Array(1...8)
        case .sport: Array(9...16)
        case .trad: Array(17...24)
        case nil: [27, 31, 32, 33, 34, 35, 36, 37]
        }
        let seed = id.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        return "SearchRock\(options[Int(seed) % options.count])"
    }
}
