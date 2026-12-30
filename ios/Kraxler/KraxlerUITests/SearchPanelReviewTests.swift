import XCTest

final class SearchPanelReviewTests: XCTestCase {
    @MainActor
    func testAreaAndRouteKeepSearchHeightAndReturnToResults() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-search-button"].tap()
        let field = app.textFields["map-search-field"]
        waitForStablePosition(of: field)
        field.tap()
        field.typeText("cuvier")
        let handle = app.buttons["Sheet Grabber"].firstMatch
        let area = app.buttons["search-area-cuvier"]
        let route = app.buttons["search-route-marie-rose"]
        XCTAssertTrue(route.waitForExistence(timeout: 6))

        for height in ["Expanded", "Collapsed"] {
            if height == "Collapsed" { handle.tap() }
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, height)
            let top = handle.frame.minY
            for (result, backID, detailID) in [
                (area, "search-area-back", "route-link-marie-rose"),
                (route, "search-route-back", "route-show-area")
            ] {
                let rowTop = result.frame.minY
                result.tap()
                let back = app.buttons[backID]
                waitForStablePosition(of: back)
                assertCardButton(back)
                XCTAssertFalse(field.exists)
                XCTAssertFalse(app.keyboards.firstMatch.exists)
                XCTAssertTrue(app.buttons[detailID].waitForExistence(timeout: 5))
                XCTAssertEqual(handle.value as? String, height)
                XCTAssertEqual(handle.frame.minY, top, accuracy: 1)
                if backID == "search-area-back" {
                    let start = app.coordinate(withNormalizedOffset: .zero)
                        .withOffset(CGVector(dx: app.frame.midX, dy: back.frame.midY))
                    for dx: CGFloat in [-132, 100] {
                        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                                    withVelocity: XCUIGestureVelocity(rawValue: 160), thenHoldForDuration: 0.8)
                        XCTAssertTrue(back.isHittable)
                        XCTAssertEqual(handle.frame.minY, top, accuracy: 1)
                    }
                }
                back.tap()
                waitForStablePosition(of: field)
                XCTAssertEqual(field.value as? String, "cuvier")
                XCTAssertFalse(app.keyboards.firstMatch.exists)
                XCTAssertEqual(handle.frame.minY, top, accuracy: 1)
                XCTAssertEqual(result.frame.minY, rowTop, accuracy: 1)
                XCTAssertFalse(app.buttons[detailID].exists)
            }
        }

        route.tap()
        let close = app.buttons["search-route-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        close.tap()
        XCTAssertTrue(handle.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["map-search-button"].isHittable)
    }

    @MainActor
    func testFloatingSearchInBothAppearances() throws {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-authenticated", "-appAppearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
            app.buttons["map-search-button"].tap()
            let panel = app.otherElements["map-search-panel"].firstMatch
            XCTAssertTrue(panel.waitForExistence(timeout: 8))
            assertCollapsedCardInsets(panel, in: app)
            let search = app.textFields["map-search-field"]
            let close = app.buttons["map-search-close"]
            XCTAssertTrue(search.exists)
            assertCardButton(close)
            XCTAssertGreaterThan(close.frame.minX, search.frame.maxX)
            XCTAssertFalse(app.staticTexts["Search"].exists)
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            captureCard("\(appearance)-search-idle")

            let handle = app.buttons["Sheet Grabber"].firstMatch
            XCTAssertTrue(handle.exists)
            let collapsedTop = handle.frame.minY
            let restingBottom = panel.frame.maxY
            drag(handle, by: -220)
            XCTAssertLessThan(handle.frame.minY, collapsedTop - 100)
            waitForStablePosition(of: handle)
            let expandedTop = handle.frame.minY
            XCTAssertEqual(panel.frame.width, app.frame.width, accuracy: 2)
            drag(handle, by: 220)
            expectation(for: NSPredicate { _, _ in
                abs(handle.frame.minY - collapsedTop) <= 2
            }, evaluatedWith: handle)
            waitForExpectations(timeout: 3)
            close.tap()
            XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 5))
            app.buttons["map-search-button"].tap()

            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            search.typeText("cuvier")
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
            XCTAssertGreaterThan(close.frame.minX, search.frame.maxX)
            XCTAssertFalse(app.staticTexts["Search"].exists)
            XCTAssertLessThan(handle.frame.minY, collapsedTop - 100)
            XCTAssertEqual(panel.frame.maxY, restingBottom + 8, accuracy: 2)
            XCTAssertEqual(panel.frame.maxY, app.frame.maxY, accuracy: 1)
            XCTAssertEqual(handle.frame.minY, expandedTop, accuracy: 2)
            let area = app.buttons["search-area-cuvier"]
            let route = app.buttons["search-route-marie-rose"]
            XCTAssertEqual(area.frame.height, route.frame.height, accuracy: 1)
            captureCard("\(appearance)-search-typing")
            // With a hardware keyboard, XCTest still exposes an off-screen keyboard.
            let keyboard = app.keyboards.firstMatch.frame.intersection(app.frame)
            if !keyboard.isEmpty {
                XCTAssertGreaterThan(panel.frame.maxY, keyboard.minY)
                XCTAssertLessThanOrEqual(app.buttons["search-area-cuvier"].frame.maxY, keyboard.minY)
            }
            app.buttons["map-search-clear"].tap()
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForNonExistence(timeout: 3))
            XCTAssertTrue(app.keyboards.firstMatch.exists)
            XCTAssertTrue(close.exists)
            close.tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["map-search-button"].isHittable)

            app.buttons["map-search-button"].tap()
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText("cuvier\n")
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
            captureCard("\(appearance)-search-results")
            app.buttons["search-route-marie-rose"].tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 8))
            assertRouteHeader(in: app, origin: "search")
            app.buttons["search-route-back"].tap()
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            XCTAssertEqual(search.value as? String, "cuvier")
            search.tap()
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(close.exists)
            search.typeText("cuvier\n")
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
            close.tap()
            app.buttons["map-search-button"].tap()
            XCTAssertEqual(search.value as? String, "cuvier")
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
            app.buttons["search-area-cuvier"].tap()
            XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 8))
            app.terminate()
        }
    }

    @MainActor
    private func drag(_ handle: XCUIElement, by distance: CGFloat) {
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }

}
