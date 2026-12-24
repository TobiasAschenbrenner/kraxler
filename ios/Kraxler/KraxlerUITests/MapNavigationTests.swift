import XCTest

@MainActor
final class MapNavigationTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMapControlsAndCompass() {
        let app = launchMap()
        let controls = ["map-search-button", "map-filter-button", "map-library-button"].map {
            app.buttons[$0]
        }
        let location = app.buttons.matching(NSPredicate(
            format: "identifier IN %@", ["map-user-location-button", "map-location-permission-button"]
        )).firstMatch
        let stack = controls + [location]
        let profile = app.buttons["map-profile-button"]
        assertCardButton(profile)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertGreaterThan(stack[0].frame.midY, app.frame.midY)
        for button in stack {
            assertCardButton(button)
            XCTAssertEqual(button.frame.midX, profile.frame.midX, accuracy: 1)
        }
        for (upper, lower) in zip(stack, stack.dropFirst()) {
            XCTAssertGreaterThanOrEqual(lower.frame.minY - upper.frame.maxY, 12)
        }

        let compass = app.buttons["map-compass"]
        XCTAssertFalse(compass.exists)
        app.rotate(.pi / 3, withVelocity: 1.5)
        XCTAssertTrue(compass.waitForExistence(timeout: 5))
        XCTAssertLessThan(compass.frame.maxY, stack[0].frame.minY)
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "Rotated map"
        capture.lifetime = .keepAlways
        add(capture)
        compass.tap()
        XCTAssertTrue(compass.waitForNonExistence(timeout: 5))
    }

    func testLeftHandMovesAllMapControlsTogether() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-mapHand", "left"]
        app.launch()
        let profile = app.buttons["map-profile-button"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        XCTAssertLessThan(profile.frame.midX, app.frame.midX)
        for id in ["map-search-button", "map-filter-button", "map-library-button"] {
            XCTAssertEqual(app.buttons[id].frame.midX, profile.frame.midX, accuracy: 1)
        }
    }

    func testMapGesturesAndCardDismissal() {
        let app = launchMap()
        openCuvier(in: app)
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let pin = app.descendants(matching: .any)["map-area-cuvier"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.33))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.14))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(close.isHittable)
        XCTAssertLessThan(pin.frame.midY, app.frame.midY - 55)
        let moved = pin.frame.midY
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.28)).tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertEqual(pin.frame.midY, moved, accuracy: 3)
        pin.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertEqual(pin.frame.midY, moved, accuracy: 3)

        // The pan left the pin in the exposed part of the map, above the card.
        let scale = app.descendants(matching: .any)["map-scale"].firstMatch
        let previousScale = scale.label
        pin.pinch(withScale: 2, velocity: 1.5)
        expectation(for: NSPredicate(format: "label != %@", previousScale), evaluatedWith: scale)
        waitForExpectations(timeout: 6)
        XCTAssertTrue(close.isHittable)
    }

    func testMapFilterSelectionCarriesIntoArea() {
        let app = launchMap()
        let filters = app.buttons["map-filter-button"]
        filters.tap()
        app.buttons["filters-grabber"].swipeUp()
        let slab = app.buttons["style-slab"]
        XCTAssertTrue(slab.waitForExistence(timeout: 5))
        slab.tap()
        let show = app.buttons["filters-apply"]
        expectation(for: NSPredicate(format: "label == %@", "Show 1 area"), evaluatedWith: show)
        waitForExpectations(timeout: 8)
        XCTAssertTrue(slab.isSelected)
        show.tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        XCTAssertEqual(filters.value as? String, "Filters active")
        XCTAssertTrue(app.buttons["map-clear-filters"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["map-area-roethelfels"].exists)
        openCuvier(in: app)
        let chip = app.buttons["Remove Slab filter"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.tap()
        app.buttons["area-detail-close"].tap()
        XCTAssertEqual(filters.value as? String, "No filters")
        XCTAssertFalse(app.buttons["map-clear-filters"].exists)
    }

    private func openCuvier(in app: XCUIApplication) {
        app.buttons["map-search-button"].tap()
        let search = app.textFields["map-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("cuvier\n")
        let result = app.buttons["search-area-cuvier"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
    }

    private func launchMap() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated"]
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        return app
    }
}
