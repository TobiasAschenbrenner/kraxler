import Foundation
import Testing
@testable import Kraxler

@MainActor
struct ClimbingPreferencesTests {
    @Test func storesAccountSpecificStylesAndResetsBoundsWhenTheScaleChanges() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var preferences = ClimbingPreferences()
        #expect(preferences.summary == "All styles")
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
