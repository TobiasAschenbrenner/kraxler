import XCTest

@MainActor
final class SummitStampTests: XCTestCase {
    func testTickUndoDoneAndUntickKeepAnExistingBookmark() {
        let app = openSavedRoute()
        let tick = app.buttons["route-tick-button"]
        let bookmark = app.buttons["route-save-button"]
        XCTAssertEqual(bookmark.value as? String, "Selected")
        XCTAssertEqual(tick.value as? String, "Not selected")
        capture("Half-height route")

        tick.tap()
        let done = app.buttons["stamp-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        let ticket = app.descendants(matching: .any)["summit-stamp"].firstMatch
        XCTAssertTrue(ticket.label.contains("Scampi Fritti"))
        XCTAssertTrue(ticket.label.contains("6C"))
        XCTAssertTrue(ticket.label.contains("Cuvier"))
        capture("Summit stamp")
        app.buttons["undo-tick"].tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertEqual(bookmark.value as? String, "Selected")

        tick.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Selected")
        app.buttons["area-route-back"].tap()
        let row = app.buttons["route-link-scampi-fritti"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Saved"))
        XCTAssertTrue(row.label.contains("Ticked"))
        row.tap()
        XCTAssertTrue(tick.waitForExistence(timeout: 5))
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertFalse(done.exists)
        XCTAssertEqual(bookmark.value as? String, "Selected")
    }

    func testFailedTickDoesNotCelebrateOrChangeExistingBookmark() {
        let app = openSavedRoute(failing: true)
        let tick = app.buttons["route-tick-button"]
        tick.tap()
        let error = app.descendants(matching: .any)["personal-route-error"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["stamp-done"].exists)
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
    }

    private func openSavedRoute(failing: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-ui-test-capture", "-appAppearance", "dark"]
        if failing { app.launchArguments.append("-ui-test-log-failure") }
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 12))
        app.buttons["map-search-button"].tap()
        let query = app.textFields["map-search-field"]
        XCTAssertTrue(query.waitForExistence(timeout: 5))
        query.tap()
        query.typeText("cuvier\n")
        let area = app.buttons["search-area-cuvier"]
        XCTAssertTrue(area.waitForExistence(timeout: 6))
        area.tap()
        let row = app.buttons["route-link-scampi-fritti"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let tick = app.buttons["route-tick-button"]
        XCTAssertTrue(tick.waitForExistence(timeout: 6))
        XCTAssertTrue(tick.isHittable)
        assertRouteHeader(in: app, origin: "area")
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
