import XCTest

extension XCTestCase {
    @MainActor
    func launchApp(appearance: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-appAppearance", appearance] + extra
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func openCuvierFromSearch(in app: XCUIApplication) -> CGFloat {
        app.buttons["map-search-button"].tap()
        let search = app.textFields["map-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let searchTop = app.buttons["Sheet Grabber"].firstMatch.frame.minY
        search.tap()
        if app.buttons["map-search-clear"].exists { app.buttons["map-search-clear"].tap() }
        search.typeText("cuvier\n")
        XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
        app.buttons["search-area-cuvier"].tap()
        XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 8))
        return searchTop
    }
}
