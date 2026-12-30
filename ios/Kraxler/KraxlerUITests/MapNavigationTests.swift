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

    func testHalfCardsKeepMapButtonsAvailableAndFullCardsHideThem() {
        let app = launchMap()
        let search = app.buttons["map-search-button"]
        let filters = app.buttons["map-filter-button"]
        let library = app.buttons["map-library-button"]
        let profile = app.buttons["map-profile-button"]
        let locate = app.buttons.matching(NSPredicate(
            format: "identifier IN %@", ["map-user-location-button", "map-location-permission-button"]
        )).firstMatch

        func checkHalf(_ name: String, hidden: XCUIElement) {
            let handle = app.buttons[name + "-grabber"]
            XCTAssertTrue(handle.waitForExistence(timeout: 5))
            XCTAssertEqual(handle.value as? String, "Collapsed")
            XCTAssertFalse(hidden.exists)
            for button in [search, filters, library, profile, locate] where button !== hidden {
                XCTAssertTrue(button.isHittable)
                XCTAssertLessThan(button.frame.maxY, handle.frame.minY)
            }
            XCTAssertEqual(handle.frame.minY - locate.frame.maxY, 14, accuracy: 3)
        }

        search.tap()
        checkHalf("map-search", hidden: search)
        let searchShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        searchShot.name = "Half-height Search and map controls"
        searchShot.lifetime = .keepAlways
        add(searchShot)
        filters.tap()
        checkHalf("filters", hidden: filters)
        library.tap()
        checkHalf("library", hidden: library)
        profile.tap()
        checkHalf("profile", hidden: profile)
        let handle = app.buttons["profile-grabber"]
        handle.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 3))
        XCTAssertEqual(handle.value as? String, "Expanded")
        for button in [filters, library, profile, locate] {
            XCTAssertFalse(button.exists)
        }
        handle.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        checkHalf("profile", hidden: profile)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.29)).tap()
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
    }

    func testSlowCardExpansionAndTapToCollapse() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-search-button"].tap()
        let handle = app.buttons["map-search-grabber"]
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        waitForStablePosition(of: handle)
        let halfY = handle.frame.midY
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 100), thenHoldForDuration: 0.35)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertLessThan(handle.frame.midY, halfY)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Search after slow expansion"
        shot.lifetime = .keepAlways
        add(shot)
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(handle.frame.midY, halfY, accuracy: 1)
    }

    func testProfileKeepsItsFrameWhenRevealingTheMap() {
        let app = launchApp(appearance: "dark", extra: ["-ui-test-profile-photo"])
        let profile = app.buttons["map-profile-button"]
        let original = profile.frame
        assertCardButton(profile)

        func checkRestored() {
            XCTAssertTrue(profile.waitForExistence(timeout: 3))
            XCTAssertEqual(profile.frame, original)
            XCTAssertTrue(profile.isHittable)
        }

        for (button, card) in [("map-library-button", "library"), ("map-search-button", "map-search")] {
            app.buttons[button].tap()
            let grabber = app.buttons[card + "-grabber"]
            waitForStablePosition(of: grabber)
            grabber.swipeUp()
            waitForStablePosition(of: grabber)
            XCTAssertTrue(profile.waitForNonExistence(timeout: 3))
            grabber.swipeDown()
            waitForStablePosition(of: grabber)
            XCTAssertEqual(grabber.value as? String, "Collapsed")
            checkRestored()

            grabber.swipeUp()
            waitForStablePosition(of: grabber)
            XCTAssertTrue(profile.waitForNonExistence(timeout: 3))
            app.buttons[card + "-close"].tap()
            XCTAssertTrue(grabber.waitForNonExistence(timeout: 4))
            checkRestored()
        }

        profile.tap()
        XCTAssertTrue(app.buttons["profile-close"].waitForExistence(timeout: 5))
        XCTAssertFalse(profile.exists)
        app.buttons["profile-close"].tap()
        checkRestored()
    }

    func testSwipeDismissesHalfCardsAndRestoresMapControls() {
        let app = launchMap()
        let controls = [("search", "map-search"), ("library", "library"), ("filter", "filters"), ("profile", "profile")]
        for (index, item) in controls.enumerated() {
            let (action, card) = item
            let button = app.buttons["map-\(action)-button"]
            let restingY = button.frame.midY
            button.tap()
            let handle = app.buttons[card + "-grabber"]
            XCTAssertTrue(handle.waitForExistence(timeout: 5))
            XCTAssertEqual(handle.value as? String, "Collapsed")

            // Alternate between the grabber and the content below it.
            let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: 0, dy: index.isMultiple(of: 2) ? 0 : 52))
            let end = start.withOffset(CGVector(dx: 0, dy: index.isMultiple(of: 2) ? 260 : 135))
            start.press(forDuration: 0.12, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            XCTAssertTrue(handle.waitForNonExistence(timeout: 4))
            XCTAssertTrue(button.waitForExistence(timeout: 4))
            XCTAssertEqual(button.frame.midY, restingY, accuracy: 2)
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
        // Dismissal preserves the pan. Tapping the final pin now explicitly
        // zooms and centres it in the map space above the reopened card.
        let scale = app.descendants(matching: .any)["map-scale"].firstMatch
        let beforeSelection = scale.label
        pin.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "label != %@", beforeSelection), evaluatedWith: scale)
        waitForExpectations(timeout: 6)
        waitForStablePosition(of: pin)
        let cardTop = app.buttons["area-detail-grabber"].frame.minY
        XCTAssertEqual(pin.frame.midX, app.frame.midX, accuracy: 5)
        XCTAssertEqual(pin.frame.midY, cardTop / 2, accuracy: 40)
        XCTAssertTrue(pin.isHittable)

        let previousScale = scale.label
        pin.pinch(withScale: 2, velocity: 1.5)
        expectation(for: NSPredicate(format: "label != %@", previousScale), evaluatedWith: scale)
        waitForExpectations(timeout: 6)
        XCTAssertTrue(close.isHittable)
    }

    func testMapCountFollowsWholeFanAtTheScreenEdge() {
        let app = launchApp(appearance: "dark", extra: ["-ui-test-edge-fan"])
        let fan = app.buttons["map-area-group-edge-0"]
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        app.buttons["map-filter-button"].tap()
        let action = app.buttons["filters-apply"]
        func checkCount(_ title: String) {
            expectation(for: NSPredicate(format: "label == %@", title), evaluatedWith: action)
            waitForExpectations(timeout: 6)
        }
        func pan(_ distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: distance > 0 ? 0.18 : 0.7, dy: 0.25))
            start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)),
                        withVelocity: .slow, thenHoldForDuration: 0.35)
        }
        checkCount("Show 48 Areas")
        pan(app.frame.maxX - fan.frame.midX - 18)
        XCTAssertGreaterThan(fan.frame.midX, app.frame.maxX - 38)
        XCTAssertLessThan(fan.frame.midX, app.frame.maxX)
        checkCount("Show 48 Areas")
        pan(95)
        checkCount("Done")
        pan(-130)
        checkCount("Show 48 Areas")
    }

    func testEmptyFilterPreviewOnHalfCard() {
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance)
            let scale = app.descendants(matching: .any)["map-scale"].firstMatch
            let originalScale = scale.label
            app.buttons["map-filter-button"].tap()
            let handle = app.buttons["filters-grabber"]
            waitForStablePosition(of: handle)
            let apply = app.buttons["filters-apply"]
            XCTAssertTrue(apply.isEnabled)
            let enabled = XCTAttachment(screenshot: app.screenshot())
            enabled.name = "\(appearance)-enabled-filter-preview"
            enabled.lifetime = .keepAlways
            add(enabled)
            let original = apply.frame
            XCTAssertEqual(original.height, 46, accuracy: 1, "The glass must stay within the standard pill.")
            let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            start.press(forDuration: 0.2, thenDragTo: end,
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.3)
            expectation(for: NSPredicate(format: "value == %@", "Expanded"), evaluatedWith: handle)
            waitForExpectations(timeout: 10)
            XCTAssertEqual(apply.frame, original)
            app.buttons["style-roof"].tap()
            expectation(for: NSPredicate(format: "label == %@", "Done"), evaluatedWith: apply)
            waitForExpectations(timeout: 5)
            let top = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            top.press(forDuration: 0.1, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 180)))
            expectation(for: NSPredicate(format: "value == %@", "Collapsed"), evaluatedWith: handle)
            waitForExpectations(timeout: 10)
            XCTAssertEqual(apply.frame, original)
            XCTAssertEqual(apply.label, "Done")
            XCTAssertTrue(apply.isEnabled)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(appearance)-empty-filter-preview"
            shot.lifetime = .keepAlways
            add(shot)
            XCTAssertFalse(app.buttons["map-area-cuvier"].exists)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            let filters = app.buttons["map-filter-button"]
            XCTAssertTrue(filters.waitForExistence(timeout: 5))
            XCTAssertEqual(filters.value as? String, "Filters active")
            XCTAssertEqual(scale.label, originalScale)
            XCTAssertFalse(app.buttons["map-filter-empty-action"].exists)
            filters.tap()
            app.buttons["filters-clear"].tap()
            expectation(for: NSPredicate(format: "label == %@", "Show 2 Areas"), evaluatedWith: apply)
            waitForExpectations(timeout: 5)
            XCTAssertTrue(apply.isEnabled)
            app.buttons["Back"].tap()
            XCTAssertTrue(filters.waitForExistence(timeout: 5))
            XCTAssertEqual(filters.value as? String, "No filters")
            app.terminate()
        }
    }

    func testMapFilterSelectionCarriesIntoArea() {
        let app = launchMap()
        let filters = app.buttons["map-filter-button"]
        filters.tap()
        app.buttons["filters-grabber"].swipeUp()
        let slab = app.buttons["style-slab"]
        XCTAssertTrue(slab.waitForExistence(timeout: 5))
        let original = slab.frame
        slab.tap()
        XCTAssertEqual(slab.frame, original)
        let show = app.buttons["filters-apply"]
        expectation(for: NSPredicate(format: "label == %@", "Show 1 Area"), evaluatedWith: show)
        waitForExpectations(timeout: 8)
        XCTAssertTrue(slab.isSelected)
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Selected climbing style"
        preview.lifetime = .keepAlways
        add(preview)
        show.tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        XCTAssertEqual(filters.value as? String, "Filters active")
        XCTAssertFalse(app.buttons["map-clear-filters"].exists)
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
        app.buttons["map-search-grabber"].tap()
        waitForStablePosition(of: result)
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
