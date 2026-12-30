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
        let grabber = app.buttons["library-grabber"]
        waitForStablePosition(of: grabber)
        grabber.tap()
        waitForStablePosition(of: grabber)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        let row = app.buttons["library-route-fight-gravity"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(row.label.contains("Sport climbing · 24 m · Not downloaded"))
        XCTAssertFalse(app.buttons["library-retry-sync"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["library-pending"].exists)
        XCTAssertFalse(app.buttons["library-route-marie-rose"].label.contains("Not downloaded"))
        row.tap()
        let unavailable = app.descendants(matching: .any)["route-download-required"].firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["route-show-area"].exists)
        let tick = app.buttons["route-tick-button"]
        tick.tap()
        let done = app.buttons["stamp-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let ticket = app.descendants(matching: .any)["summit-stamp"].firstMatch
        XCTAssertTrue(ticket.label.contains("Fight Gravity"))
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Offline sport Postmark"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        done.tap()
        XCTAssertFalse(app.images["route-pending-sync"].exists)
        XCTAssertEqual(tick.value as? String, "Selected")
        reconnectOfflineFixture(app)
        XCTAssertTrue(unavailable.waitForNonExistence(timeout: 10))
        XCTAssertFalse(done.exists)
        XCTAssertEqual(tick.value as? String, "Selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
        XCTAssertTrue(app.buttons["route-show-area"].waitForExistence(timeout: 5))
    }
}
