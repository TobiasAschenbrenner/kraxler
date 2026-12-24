import XCTest

@MainActor
final class OfflineLibraryTests: XCTestCase {
    func testTickOnUndownloadedRouteIsRetainedWhenConnectivityReturns() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-ui-test-offline"]
        app.launch()
        let offline = app.descendants(matching: .any)["map-offline-indicator"].firstMatch
        XCTAssertTrue(offline.waitForExistence(timeout: 12))
        app.buttons["map-library-button"].tap()
        app.buttons["library-grabber"].tap()
        let row = app.buttons["library-route-fight-gravity"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Not downloaded"))
        XCTAssertFalse(app.buttons["library-route-marie-rose"].label.contains("Not downloaded"))
        row.tap()
        let unavailable = app.descendants(matching: .any)["route-download-required"].firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["route-show-area"].exists)
        let tick = app.buttons["route-tick-button"]
        tick.tap()
        let done = app.buttons["stamp-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        let pending = app.images["route-pending-sync"]
        XCTAssertTrue(pending.waitForExistence(timeout: 5))
        XCTAssertTrue(pending.waitForNonExistence(timeout: 45))
        XCTAssertTrue(unavailable.waitForNonExistence(timeout: 5))
        XCTAssertFalse(done.exists)
        XCTAssertEqual(tick.value as? String, "Selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
        XCTAssertTrue(app.buttons["route-show-area"].waitForExistence(timeout: 5))
    }
}
