import XCTest

@MainActor
final class CardCollapseTests: XCTestCase {
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func resize(_ handle: XCUIElement, full: Bool) {
        if full { handle.swipeUp() } else { handle.swipeDown() }
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, full ? "Expanded" : "Collapsed")
    }

    func testDownloadsAndProfileResetWhenCollapsed() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-download-menu-list"])
        app.buttons["map-profile-button"].tap()
        let handle = app.buttons["profile-grabber"]
        let portrait = app.buttons["profile-account"]
        waitForStablePosition(of: portrait)
        let portraitTop = portrait.frame.minY
        capture("Profile spacing")
        portrait.tap()
        waitForStablePosition(of: app.buttons["profile-edit"])
        assertCardButton(app.buttons["Back"])
        assertCardButton(app.buttons["account-close"])
        capture("Account spacing")
        app.buttons["profile-edit"].tap()
        let camera = app.buttons["profile-change-photo"]
        waitForStablePosition(of: camera)
        capture("Name and photo spacing")
        XCTAssertTrue(camera.isHittable)
        app.buttons["Back"].tap()
        waitForStablePosition(of: app.buttons["profile-edit"])
        assertCardButton(app.buttons["Back"])
        assertCardButton(app.buttons["account-close"])
        app.buttons["Back"].tap()
        waitForStablePosition(of: portrait)
        app.buttons["profile-preferences"].tap()
        waitForStablePosition(of: app.buttons["preferences-save"])
        capture("Preferences spacing")
        app.buttons["Back"].tap()
        waitForStablePosition(of: portrait)
        resize(handle, full: true)
        let list = app.collectionViews.firstMatch
        list.swipeUp()
        resize(handle, full: false)
        XCTAssertTrue(portrait.isHittable)
        XCTAssertEqual(portrait.frame.minY, portraitTop, accuracy: 2)
        resize(handle, full: true)
        app.buttons["profile-downloads"].tap()
        let first = app.buttons["open-download-sample-1"]
        waitForStablePosition(of: first)
        let firstOffset = first.frame.minY - handle.frame.minY
        list.swipeUp()
        XCTAssertTrue(app.buttons["open-download-sample-14"].isHittable)
        resize(handle, full: false)
        capture("Downloads after collapse")
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.frame.minY - handle.frame.minY, firstOffset, accuracy: 2)
        resize(handle, full: true)
        XCTAssertTrue(first.isHittable)
    }

    func testDownloadsRestoresFullHeightBeforeResettingOnCollapse() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-download-menu-list"])
        app.buttons["map-profile-button"].tap()
        let handle = app.buttons["profile-grabber"]
        waitForStablePosition(of: handle)
        resize(handle, full: true)
        app.buttons["profile-downloads"].tap()
        let first = app.buttons["open-download-sample-1"]
        waitForStablePosition(of: first)
        app.collectionViews.firstMatch.swipeUp()
        app.buttons["open-download-sample-14"].tap()
        let back = app.buttons["area-downloads-back"]
        waitForStablePosition(of: back)
        resize(handle, full: false)
        XCTAssertEqual(app.staticTexts["area-detail-name"].label, "Schäferwand am südlichen Schlosshang")
        capture("Long name in half card")
        back.tap()
        waitForStablePosition(of: app.buttons["downloads-back"])
        // Downloads restores the height at which the area was opened.
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertTrue(app.buttons["open-download-sample-14"].isHittable)
        resize(handle, full: false)
        XCTAssertTrue(first.isHittable)
    }

    func testReturningToAHalfAreaAfterCollapsingItsRouteShowsTheFirstRow() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let first = app.buttons["route-link-marie-rose"]
        waitForStablePosition(of: first)
        let firstY = first.frame.minY
        resize(handle, full: true)
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertLessThanOrEqual(app.staticTexts["22 routes"].frame.maxY,
                                 app.buttons["area-detail-close"].frame.maxY + 1)
        // The visible rows after a flick depend on the screen height.
        XCTAssertFalse(first.exists && first.isHittable)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap()
        let back = app.buttons["area-route-back"]
        waitForStablePosition(of: back)
        resize(handle, full: false)
        back.tap()
        waitForStablePosition(of: app.buttons["area-detail-close"])
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.frame.minY, firstY, accuracy: 2)
    }

    func testLibraryReturnsToItsFirstGroupWithPicker() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-library"])
        app.buttons["map-library-button"].tap()
        let handle = app.buttons["library-grabber"]
        let first = app.buttons["library-route-marie-rose"]
        waitForStablePosition(of: first)
        let initialY = first.frame.minY
        resize(handle, full: true)
        app.collectionViews.firstMatch.swipeUp()
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        resize(handle, full: false)
        capture("Library after collapse")
        XCTAssertTrue(picker.buttons["Saved"].isSelected)
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.frame.minY, initialY, accuracy: 2)
    }

    func testAreaAndRouteReturnToStartWithoutClosing() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area", "-ui-test-long-route"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let first = app.buttons["route-link-marie-rose"]
        waitForStablePosition(of: first)
        let top = first.frame.minY
        resize(handle, full: true)
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertLessThanOrEqual(app.staticTexts["22 routes"].frame.maxY,
                                 app.buttons["area-detail-close"].frame.maxY + 1)
        resize(handle, full: false)
        capture("Area after collapse")
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.frame.minY, top, accuracy: 2)
        first.tap()
        let name = app.staticTexts["route-detail-name"]
        waitForStablePosition(of: name)
        let initialY = name.frame.minY
        capture("Route spacing")
        resize(handle, full: true)
        let compact = app.staticTexts["route-header-name"]
        app.scrollViews["route-detail-screen"].firstMatch.swipeUp()
        XCTAssertTrue(compact.waitForExistence(timeout: 3))
        resize(handle, full: false)
        capture("Route after collapse")
        XCTAssertTrue(name.isHittable)
        XCTAssertEqual(name.frame.minY, initialY, accuracy: 2)
        XCTAssertFalse(compact.exists)
        resize(handle, full: true)
        XCTAssertTrue(name.isHittable)
        XCTAssertFalse(compact.exists)
    }
}
