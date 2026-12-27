import Foundation

extension ClimbingRoute {
    nonisolated func matches(_ filters: RouteFilters) -> Bool {
        if let discipline = filters.discipline, self.discipline != discipline {
            return false
        }

        if let gradeSystem = filters.gradeSystem, grade.system != gradeSystem {
            return false
        }

        if let gradeMin = filters.gradeMin,
           let rank = grade.system.rank(for: gradeMin),
           grade.rank < rank {
            return false
        }

        if let gradeMax = filters.gradeMax,
           let rank = grade.system.rank(for: gradeMax),
           grade.rank > rank {
            return false
        }

        if !filters.styles.isEmpty,
           !styles.contains(where: filters.styles.contains) {
            return false
        }

        if let lengthMin = filters.lengthMin,
           (lengthMeters ?? 0) < Double(lengthMin) {
            return false
        }

        if let lengthMax = filters.lengthMax,
           (lengthMeters ?? .greatestFiniteMagnitude) > Double(lengthMax) {
            return false
        }

        if let pitchesMin = filters.pitchesMin,
           (pitches ?? 0) < pitchesMin {
            return false
        }

        if let pitchesMax = filters.pitchesMax,
           (pitches ?? .max) > pitchesMax {
            return false
        }

        return true
    }
}

private extension ClimbingRoute.GradeSystem {
    nonisolated func rank(for value: String) -> Int? {
        values.firstIndex(of: value).map { $0 + 1 }
    }
}
