import Foundation
import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct ClimbingPreferencesTests {
    @Test func areaSummariesUseThePreferenceIconOfTheLeadingDiscipline() {
        typealias Discipline = ClimbingRoute.Discipline
        #expect(Discipline.dominant(in: [.sport, .bouldering, .bouldering])?.icon == .boulder)
        #expect(Discipline.dominant(in: [.sport, .trad, .sport])?.icon == .quickdraw)
        #expect(Discipline.dominant(in: [.trad])?.icon == .wiredNut)
        #expect(Discipline.dominant(in: [.sport, .trad]) == nil)
        #expect(Discipline.dominant(in: [Discipline]()) == nil)
    }

    @Test func storesAccountSpecificStylesAndResetsBoundsWhenTheScaleChanges() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var preferences = ClimbingPreferences()
        #expect(preferences.summary == "All Disciplines")
        preferences.toggle(.bouldering)
        preferences.toggle(.sport)
        #expect(preferences.choices[.sport]?.scale == .french)
        #expect(preferences.choices[.bouldering]?.summary == "Any")
        preferences.set(.init(scale: .fontainebleau, minimum: "6A"), for: .bouldering)
        try preferences.save(for: "first", in: defaults)
        #expect(ClimbingPreferences.load(for: "first", from: defaults) == preferences)
        #expect(ClimbingPreferences.load(for: "second", from: defaults).choices.isEmpty)
        preferences.set(.init(scale: .vScale, minimum: "6A"), for: .bouldering)
        #expect(preferences.choices[.bouldering]?.minimum == nil)
        preferences.toggle(.sport)
        #expect(preferences.summary == "Bouldering")
    }
}
