import Foundation

extension ClimbingRoute {
    nonisolated func matches(_ filters: RouteFilters) -> Bool {
        if let discipline = filters.discipline, self.discipline != discipline {
            return false
        }

        guard grade.matches(scale: filters.gradeSystem, minimum: filters.gradeMin, maximum: filters.gradeMax)
        else { return false }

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
