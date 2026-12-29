import XCTest

@MainActor
final class AccessibilityTests: XCTestCase {
    func testMapActionsAndSettingsAtLargeTextSizes() throws {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        for (id, label) in [
            ("map-search-button", "Search climbing areas and routes"),
            ("map-filter-button", "Filter routes"),
            ("map-library-button", "Library"),
            ("map-profile-button", "Settings")
        ] {
            let button = app.buttons[id]
            XCTAssertEqual(button.label, label)
            XCTAssertTrue(button.isHittable, id)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, id)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, id)
        }
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        openExpandedProfile(in: app)
        let account = app.buttons["profile-account"]
        XCTAssertTrue(account.isHittable)
        XCTAssertFalse(account.label.isEmpty)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
    }
}
