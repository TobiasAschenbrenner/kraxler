import Foundation

extension RouteFilters {
    enum Tag: Hashable {
        case discipline, gradeSystem, grade, style(ClimbingRoute.Style), length, pitches
    }

    var activeTags: [Tag] {
        var tags: [Tag] = []
        if discipline != nil { tags.append(.discipline) }
        if gradeSystem != nil { tags.append(.gradeSystem) }
        if gradeMin != nil || gradeMax != nil { tags.append(.grade) }
        for style in ClimbingRoute.Style.allCases where styles.contains(style) {
            tags.append(.style(style))
        }
        if lengthMin != nil || lengthMax != nil { tags.append(.length) }
        if pitchesMin != nil || pitchesMax != nil { tags.append(.pitches) }
        return tags
    }

    mutating func remove(_ tag: Tag) {
        switch tag {
        case .discipline: discipline = nil
        case .gradeSystem:
            gradeSystem = nil
            remove(.grade)
        case .grade:
            gradeMin = nil
            gradeMax = nil
        case .style(let style): styles.remove(style)
        case .length:
            lengthMin = nil
            lengthMax = nil
        case .pitches:
            pitchesMin = nil
            pitchesMax = nil
        }
    }

    func title(for tag: Tag) -> String {
        switch tag {
        case .discipline: return discipline?.displayName ?? ""
        case .gradeSystem: return gradeSystem?.displayName ?? ""
        case .style(let style): return style.displayName
        case .grade: return rangeTitle(gradeMin, gradeMax)
        case .length: return rangeTitle(lengthMin, lengthMax, unit: " m")
        case .pitches:
            let single = pitchesMax == 1 && (pitchesMin == nil || pitchesMin == 1)
            return rangeTitle(pitchesMin, pitchesMax, unit: single ? " pitch" : " pitches")
        }
    }

    private func rangeTitle<Value: Equatable>(_ minimum: Value?, _ maximum: Value?, unit: String = "") -> String {
        switch (minimum, maximum) {
        case let (.some(low), .some(high)) where low == high: "\(low)\(unit)"
        case let (.some(low), .some(high)): "\(low)–\(high)\(unit)"
        case let (.some(low), .none): "From \(low)\(unit)"
        case let (.none, .some(high)): "Up to \(high)\(unit)"
        case (.none, .none): ""
        }
    }
}
