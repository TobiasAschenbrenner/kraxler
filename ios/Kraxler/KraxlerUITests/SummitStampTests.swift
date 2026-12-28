import XCTest

@MainActor
final class SummitStampTests: XCTestCase {
    func testTickUndoDoneAndUntickKeepAnExistingBookmark() {
        let app = openSavedRoute(extraArguments: ["-ui-test-gallery"])
        XCTAssertTrue(app.otherElements["route-topo-scampi-fritti-0"].waitForExistence(timeout: 5))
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
        let undo = app.buttons["undo-tick"]
        XCTAssertEqual(undo.frame.height, 46, accuracy: 1)
        XCTAssertEqual(done.frame.height, 46, accuracy: 1)
        XCTAssertEqual(undo.frame.width, done.frame.width, accuracy: 1)
        XCTAssertFalse(app.staticTexts["CLIMB LOG"].exists)
        capture("Postmark for a route with a topo")
        // The illustration and blank paper are part of the ticket, not the backdrop.
        XCTAssertFalse(tick.exists && tick.isHittable)
        ticket.tap()
        ticket.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(done.exists)
        undo.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertEqual(bookmark.value as? String, "Selected")

        tick.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(ticket.isHittable)
        XCTAssertFalse(tick.exists && tick.isHittable)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(bookmark.value as? String, "Selected")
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

        tick.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Selected")
        XCTAssertEqual(bookmark.value as? String, "Selected")
    }

    func testConnectionLossKeepsTheTickAndShowsRetryWithoutCelebratingTwice() {
        let app = openSavedRoute(failing: true)
        let tick = app.buttons["route-tick-button"]
        tick.tap()
        let done = app.buttons["stamp-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
        XCTAssertFalse(app.images["route-pending-sync"].exists)
        app.buttons["area-route-close"].tap()
        app.buttons["map-library-button"].tap()
        let retry = app.buttons["library-retry-sync"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Couldn’t sync changes.").count, 1)
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(done.exists)
        XCTAssertTrue(app.buttons["library-route-scampi-fritti"].exists)
    }

    func testPostmarkSupportsLargerText() {
        let app = openSavedRoute(appearance: "light", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        app.buttons["route-tick-button"].tap()
        let done = app.buttons["stamp-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        let undo = app.buttons["undo-tick"]
        XCTAssertLessThan(undo.frame.maxY, done.frame.minY)
        XCTAssertTrue(undo.isHittable)
        XCTAssertTrue(done.isHittable)
        capture("Large text Postmark")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }

    private func openSavedRoute(failing: Bool = false, appearance: String = "dark",
                                extraArguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-appAppearance", appearance] + extraArguments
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
