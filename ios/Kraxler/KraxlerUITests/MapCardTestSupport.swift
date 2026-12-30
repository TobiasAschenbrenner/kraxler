import XCTest

extension XCTestCase {
    @MainActor
    func assertCompactHeaderReturnsAfterShortPull(_ title: XCUIElement, row: XCUIElement, in app: XCUIApplication) {
        let headerFrame = title.frame
        let rowFrame = row.frame
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        // A list extending behind the status bar changes its top inset on the first frame of a pull.
        XCTAssertGreaterThanOrEqual(app.collectionViews.firstMatch.frame.minY, grabber.frame.minY - 1)
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 28)),
                    withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.3)
        waitForStablePosition(of: title)
        XCTAssertEqual(title.frame.midY, headerFrame.midY, accuracy: 1)
        XCTAssertEqual(row.frame.minY, rowFrame.minY, accuracy: 1)
    }

    @MainActor
    func reconnectOfflineFixture(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        app.activate()
    }

    @MainActor
    func captureCard(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func launchApp(appearance: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-appAppearance", appearance] + extra
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func slowlyExpandArea(in app: XCUIApplication, handle: XCUIElement) {
        waitForStablePosition(of: handle)
        let filter = app.buttons["route-filter-button"]
        let original = filter.frame
        slowlyExpandCard(handle)
        XCTAssertEqual(filter.frame, original)
    }

    @MainActor
    func slowlyExpandCard(_ handle: XCUIElement) {
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -124)),
                    withVelocity: XCUIGestureVelocity(rawValue: 30), thenHoldForDuration: 0.25)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
    }

    @MainActor
    @discardableResult
    func openExpandedProfile(in app: XCUIApplication) -> XCUIElement {
        app.buttons["map-profile-button"].tap()
        let handle = app.buttons["profile-grabber"]
        waitForStablePosition(of: handle)
        handle.tap()
        // Scrolling is disabled until the half-height card finishes expanding.
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        return handle
    }

    @MainActor
    func signOutFromProfile(in app: XCUIApplication) {
        openExpandedProfile(in: app)
        app.buttons["profile-account"].tap()
        let signOut = app.buttons["profile-sign-out"]
        if !signOut.exists || !signOut.isHittable { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        XCTAssertTrue(signOut.isHittable)
        signOut.tap()
    }

    @MainActor
    @discardableResult
    func searchForCuvier(in app: XCUIApplication) -> CGFloat {
        app.buttons["map-search-button"].tap()
        let search = app.textFields["map-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let handle = app.buttons["map-search-grabber"]
        waitForStablePosition(of: handle)
        let searchTop = handle.frame.minY
        XCTAssertTrue(search.wait(for: \.isHittable, toEqual: true, timeout: 5))
        search.tap()
        let clear = app.buttons["map-search-clear"]
        if clear.exists { clear.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        search.typeText("cuvier\n")
        return searchTop
    }

    @MainActor
    func openCuvierFromSearch(in app: XCUIApplication) -> CGFloat {
        let searchTop = searchForCuvier(in: app)
        XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
        // These panel tests start at half height. Focusing Search expands it.
        let handle = app.buttons["map-search-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        app.buttons["search-area-cuvier"].tap()
        XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 8))
        return searchTop
    }
}
