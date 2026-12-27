import XCTest

@MainActor
final class SearchDiscoveryUITests: XCTestCase {
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testHalfHeightStripAndMapVisits() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-markers", "-ui-test-history"])
        app.buttons["map-search-button"].tap()
        let cuvier = app.buttons["discovery-area-cuvier"]
        XCTAssertTrue(cuvier.waitForExistence(timeout: 7))
        let top = app.buttons["Sheet Grabber"].firstMatch.frame.minY
        let start = cuvier.coordinate(withNormalizedOffset: CGVector(dx: 2.8, dy: 0.6))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -225, dy: 0)))
        XCTAssertFalse(cuvier.isHittable)
        XCTAssertEqual(app.buttons["Sheet Grabber"].firstMatch.frame.minY, top, accuracy: 3)
        app.buttons["remove-recent-area-cuvier"].tap()
        XCTAssertTrue(app.buttons["recent-area-cuvier"].waitForNonExistence(timeout: 3))
        // The overview cluster and the two-pin cluster use the same leading
        // area ID. Zoom to the crag before tapping the two-pin cluster.
        app.buttons["map-search-close"].tap()
        app.buttons["map-search-button"].tap()
        XCTAssertTrue(cuvier.waitForExistence(timeout: 5))
        cuvier.tap()
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        let pins = app.descendants(matching: .any)
        let fan = pins["map-area-group-cuvier"].firstMatch
        XCTAssertTrue(fan.waitForExistence(timeout: 6))
        XCTAssertTrue(fan.label.contains("2 climbing areas"))
        fan.tap()
        let pin = pins["map-area-neighbor"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 7))
        pin.tap()
        XCTAssertTrue(app.buttons["area-detail-close"].waitForExistence(timeout: 5))
        app.buttons["map-search-button"].tap()
        let recent = app.buttons["recent-area-neighbor"]
        XCTAssertTrue(recent.waitForExistence(timeout: 5))
        XCTAssertTrue(recent.isHittable)
        app.terminate()
    }

    func testBrowseAndManageRecents() throws {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-markers", "-ui-test-history"])
        app.buttons["map-search-button"].tap()
        let allAreas = app.buttons["search-all-areas"]
        XCTAssertTrue(allAreas.waitForExistence(timeout: 8))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture("Discovery collapsed")
        allAreas.tap()
        let back = app.buttons["search-discovery-back"]
        waitForStablePosition(of: back)
        XCTAssertTrue(app.buttons["all-areas-cuvier"].exists)
        capture("All areas")
        back.tap()
        let first = app.buttons["recent-area-cuvier"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        capture("Discovery expanded")
        first.swipeLeft()
        let fourth = app.buttons["recent-area-east-1"]
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertTrue(fourth.isHittable)
        fourth.swipeRight()
        app.buttons["remove-recent-area-cuvier"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 4))
        app.buttons["search-all-recents"].tap()
        XCTAssertTrue(app.staticTexts["Older"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["This week"].exists)
        capture("History groups")
        app.buttons["Clear This week"].tap()
        let undo = app.buttons["search-undo-clear"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["This week"].exists)
        XCTAssertTrue(app.staticTexts["Older"].exists)
        undo.tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 3))
        back.tap()
        XCTAssertTrue(app.textFields["map-search-field"].waitForExistence(timeout: 3))
        app.terminate()
    }

    func testOfflineRecentsAndSuggestedRoute() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-offline", "-ui-test-history"])
        app.buttons["map-search-button"].tap()
        XCTAssertTrue(app.buttons["discovery-area-cuvier"].waitForExistence(timeout: 7))
        XCTAssertFalse(app.buttons["discovery-area-roethelfels"].exists)
        XCTAssertTrue(app.buttons["recent-area-cuvier"].exists)
        XCTAssertFalse(app.buttons["recent-area-roethelfels"].exists)
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        grabber.tap()
        waitForStablePosition(of: grabber)
        capture("Offline discovery")
        app.buttons["remove-recent-area-cuvier"].tap()
        XCTAssertTrue(app.buttons["search-all-recents"].waitForNonExistence(timeout: 4))
        XCTAssertFalse(app.buttons["suggested-route-fight-gravity"].exists)
        let suggestion = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'suggested-route-'")).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        suggestion.tap()
        XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 6))
        app.buttons["search-route-back"].tap()
        XCTAssertTrue(app.buttons["search-all-recents"].waitForExistence(timeout: 4))
        app.terminate()
    }
}
