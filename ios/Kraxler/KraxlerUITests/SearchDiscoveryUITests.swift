import XCTest

@MainActor
final class SearchDiscoveryUITests: XCTestCase {
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testReturningToSearchKeepsRecentsAndLongRouteResults() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: [
            "-ui-test-online-resume", "-ui-test-markers", "-ui-test-history", "-ui-test-long-name"
        ])
        app.buttons["map-search-button"].tap()
        let recents = app.buttons["search-all-recents"]
        XCTAssertTrue(recents.waitForExistence(timeout: 5))
        recents.tap()
        let back = app.buttons["search-discovery-back"]
        waitForStablePosition(of: back)
        let last = app.buttons["recent-area-east-9"]
        app.scrollViews.firstMatch.swipeUp()
        waitForStablePosition(of: last)
        let position = last.frame.minY
        XCUIDevice.shared.press(.home)
        app.activate()
        // The app switcher scales the whole window while it reopens.
        waitForStablePosition(of: last)
        XCTAssertTrue(back.isHittable)
        XCTAssertEqual(last.frame.minY, position, accuracy: 1)
        back.tap()
        let field = app.textFields["map-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        let nearby = app.buttons["discovery-area-cuvier"]
        let suggestion = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'suggested-route-'")).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(nearby.exists && recents.exists && suggestion.exists)
        waitForStablePosition(of: field)
        field.tap()
        field.typeText("cuvier")
        let long = app.buttons["search-route-marie-rose"]
        let short = app.buttons["search-route-dernier-jeu"]
        XCTAssertTrue(short.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["search-area-cuvier"].label.contains("Climbing Area"))
        XCTAssertTrue(long.label.contains("traversée de Cuvier"))
        XCTAssertTrue(long.label.contains("6A"))
        XCTAssertTrue(short.label.contains("Cuvier"))
        XCTAssertEqual(short.value as? String, "Bouldering")
        capture("Typed routes above the keyboard")
        field.typeText("\n")
        waitForStablePosition(of: long)
        XCTAssertEqual(long.frame.height, short.frame.height, accuracy: 1)
        let area = app.buttons["search-area-cuvier"]
        XCTAssertEqual(area.frame.height, short.frame.height, accuracy: 1)
        XCTAssertEqual(area.frame.minX, short.frame.minX, accuracy: 1)
        capture("One-line Search names")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(long.isHittable)
        XCTAssertEqual(field.value as? String, "cuvier")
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

    func testLastRecentsPageStaysAlignedWhileCardResizes() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-markers", "-ui-test-history"])
        app.buttons["map-search-button"].tap()
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        XCTAssertTrue(grabber.waitForExistence(timeout: 5))
        grabber.tap()
        waitForStablePosition(of: grabber)
        // Eight visits produce the partially populated final page in the recording.
        for id in ["cuvier", "roethelfels", "east-0", "east-1"] {
            let remove = app.buttons["remove-recent-area-\(id)"]
            XCTAssertTrue(remove.waitForExistence(timeout: 4))
            remove.tap()
        }
        let first = app.buttons["recent-area-east-2"]
        first.swipeLeft()
        app.buttons["recent-area-east-5"].swipeLeft()
        let last = app.buttons["recent-area-east-8"]
        XCTAssertTrue(last.isHittable)
        let x = last.frame.minX
        let full = grabber.frame.minY
        capture("Last page expanded")
        for delta in [250.0, -250.0] {
            let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            waitForStablePosition(of: grabber)
            if delta > 0 { XCTAssertGreaterThan(grabber.frame.minY, full + 150) }
            else { XCTAssertEqual(grabber.frame.minY, full, accuracy: 2) }
            XCTAssertTrue(last.isHittable)
            XCTAssertEqual(last.frame.minX, x, accuracy: 1)
            capture(delta > 0 ? "Last page half height" : "Last page re-expanded")
        }
        app.terminate()
    }

    func testScrollBehindSearchAndRecentsHeaders() {
        continueAfterFailure = false
        // At default text size all four suggestions fit on a Pro Max.
        // Make the content genuinely scrollable before testing the glass.
        let app = launchApp(appearance: "dark", extra: [
            "-ui-test-markers", "-ui-test-history",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        app.buttons["map-search-button"].tap()
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        XCTAssertTrue(grabber.waitForExistence(timeout: 6))
        grabber.tap()
        waitForStablePosition(of: grabber)
        let field = app.textFields["map-search-field"]
        let original = field.frame
        let heading = app.buttons["search-all-areas"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let headingY = heading.frame.minY
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.8))
        let drag = CGVector(dx: 0, dy: -116)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -62)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertEqual(field.frame.minY, original.minY, accuracy: 1)
        XCTAssertTrue(app.buttons["map-search-close"].isHittable)
        XCTAssertLessThan(heading.frame.minY, headingY - 10)
        capture("Search under glass")
        app.buttons["search-all-recents"].tap()
        let back = app.buttons["search-discovery-back"]
        waitForStablePosition(of: back)
        let y = back.frame.minY
        XCTAssertFalse(field.exists)
        let firstVisit = app.buttons["recent-area-cuvier"]
        let firstY = firstVisit.frame.minY
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(drag),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertEqual(back.frame.minY, y, accuracy: 1)
        XCTAssertLessThan(firstVisit.frame.minY, firstY - 60)
        capture("Recents under glass")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.035, dy: 0.55))
        // Cancelling a short swipe leaves the field off the detail page.
        edge.press(forDuration: 0.1, thenDragTo: edge.withOffset(CGVector(dx: 85, dy: 0)),
                   withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertTrue(back.isHittable)
        XCTAssertFalse(field.exists)
        edge.press(forDuration: 0.1, thenDragTo: edge.withOffset(CGVector(dx: 295, dy: 0)),
                   withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        XCTAssertEqual(field.frame, original)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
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
        let areaRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'all-areas-'"))
        XCTAssertEqual(areaRows.count, 6)
        capture("All areas")
        app.buttons["all-areas-cuvier"].tap()
        let areaBack = app.buttons["search-area-back"]
        waitForStablePosition(of: areaBack)
        areaBack.tap()
        waitForStablePosition(of: back)
        XCTAssertTrue(app.buttons["all-areas-cuvier"].isHittable)
        XCTAssertFalse(app.textFields["map-search-field"].exists)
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
        XCTAssertTrue(app.staticTexts["This Week"].exists)
        capture("History groups")
        app.buttons["Clear This Week"].tap()
        let undo = app.buttons["search-undo-clear"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["This Week"].exists)
        XCTAssertTrue(app.staticTexts["Older"].exists)
        undo.tap()
        XCTAssertTrue(app.staticTexts["This Week"].waitForExistence(timeout: 3))
        // Returning from the list should also work from the card body,
        // while the same direction above moved the carousel a page.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.55))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: app.frame.width * 0.64, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.1)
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
        let back = app.buttons["search-route-back"]
        waitForStablePosition(of: back)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        back.tap()
        let recents = app.buttons["search-all-recents"]
        XCTAssertTrue(recents.waitForExistence(timeout: 4))
        waitForStablePosition(of: grabber)
        XCTAssertEqual(grabber.value as? String, "Expanded")

        // Open the same route from the second level of the search stack.
        recents.tap()
        let recent = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recent-route-'")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 4))
        recent.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 4))
        waitForStablePosition(of: back)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        back.tap()
        XCTAssertTrue(app.buttons["search-discovery-back"].waitForExistence(timeout: 4))
        XCTAssertTrue(recent.isHittable)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        app.terminate()
    }
}
