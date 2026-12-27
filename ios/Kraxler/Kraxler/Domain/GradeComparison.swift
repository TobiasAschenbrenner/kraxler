import Foundation

extension ClimbingRoute.Grade {
    /// Keep exact ranks on the route's own scale. For a bounded search on
    /// another scale, compare approximate difficulty bands within one sport.
    nonisolated func matches(scale: ClimbingRoute.GradeSystem?, minimum: String?, maximum: String?) -> Bool {
        guard let scale else { return true }
        guard minimum != nil || maximum != nil else { return scale == system }

        func level(_ text: String, on source: ClimbingRoute.GradeSystem) -> Int? {
            guard source == system || source.isBoulderScale == system.isBoulderScale else { return nil }
            let key = text.replacingOccurrences(of: "−", with: "-")
            if scale == system { return source.values.firstIndex(of: key) }
            return source.comparisonBands[key]
        }

        guard let actual = level(value, on: system) else { return false }
        if let minimum {
            guard let lower = level(minimum, on: scale), actual >= lower else { return false }
        }
        if let maximum {
            guard let upper = level(maximum, on: scale), actual <= upper else { return false }
        }
        return true
    }
}

private extension ClimbingRoute.GradeSystem {
    nonisolated var isBoulderScale: Bool { self == .fontainebleau || self == .vScale }

    // Rough equivalents, never used to relabel a route. Each column in a
    // pair shares a band. Wider grades can cover several finer steps.
    nonisolated var comparisonBands: [String: Int] {
        switch self {
        case .fontainebleau: Self.font
        case .vScale: Self.hueco
        case .french: Self.frenchRope
        case .uiaa: Self.germanRope
        }
    }

    nonisolated static func bands(_ groups: [String]) -> [String: Int] {
        var result: [String: Int] = [:]
        for (index, group) in groups.enumerated() {
            for grade in group.split(separator: " ") { result[String(grade)] = index }
        }
        return result
    }

    nonisolated static let font = bands([
        "1A 1B 1C 2A 2B 2C 3A", "3B 3C", "4A 4A+ 4B", "4B+ 4C 4C+", "5A 5A+ 5B", "5B+ 5C 5C+",
        "6A 6A+", "6B 6B+", "6C 6C+", "7A", "7A+", "7B 7B+", "7C", "7C+", "8A", "8A+",
        "8B", "8B+", "8C", "8C+", "9A"
    ])
    nonisolated static let hueco = bands(ClimbingRoute.GradeSystem.vScale.values)
    nonisolated static let frenchRope = bands([
        "1", "2", "3", "4a", "4b", "4c", "5a", "5b", "5c", "6a", "6a+", "6b", "6b+ 6c",
        "6c+", "7a", "7a+", "7b 7b+", "7c", "7c+ 8a", "8a+", "8b", "8b+ 8c", "8c+",
        "9a", "9a+ 9b", "9b+ 9c", "9c+"
    ])
    nonisolated static let germanRope = bands([
        "1", "2 2+", "3- 3 3+", "4- 4", "4+", "5-", "5", "5+", "6- 6", "6+", "7-", "7", "7+",
        "8-", "8", "8+", "9-", "9", "9+", "10-", "10", "10+", "11-", "11", "11+", "12-", "12"
    ])
}
