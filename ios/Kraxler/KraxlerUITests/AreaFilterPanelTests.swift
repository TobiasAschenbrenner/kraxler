import XCTest

final class AreaFilterPanelTests: XCTestCase {
    @MainActor
    func testFilterActionStaysAnchoredAndLeavesWithFilters() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let filters = app.buttons["route-filter-button"]
        filters.tap()
        let apply = app.buttons["filters-apply"]
        waitForStablePosition(of: apply)
        let original = apply.frame
        XCTAssertTrue(apply.isHittable)
        XCTAssertEqual(original.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        captureCard("Area filters half")

        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(apply.frame, original)
        captureCard("Area filters full")
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(apply.frame, original)
        app.buttons["Back"].tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 3))
        XCTAssertFalse(apply.exists)
    }

    @MainActor
    func testLargeTextFilterScrollKeepsBothActionsInPlace() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        app.buttons["map-filter-button"].tap()
        let handle = app.buttons["filters-grabber"]
        waitForStablePosition(of: handle)
        handle.swipeUp()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        let header = app.staticTexts["Map & Area Filters"]
        let apply = app.buttons["filters-apply"]
        let originalHeader = header.frame
        let originalButton = apply.frame
        let slab = app.buttons["style-slab"]
        let styleY = slab.frame.midY
        // At accessibility sizes the first chip can be behind the bottom action.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -190)))
        XCTAssertLessThan(slab.frame.midY, styleY)
        XCTAssertEqual(header.frame, originalHeader)
        XCTAssertEqual(apply.frame, originalButton)
        XCTAssertTrue(apply.isHittable)
        captureCard("Scrolled filters with large text")
    }

    @MainActor
    func testRangePreviewAndRemovingIndividualFilters() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        _ = openCuvierFromSearch(in: app)
        app.buttons["route-filter-button"].tap()
        let show = app.buttons["filters-apply"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))

        func pick(_ identifier: String, _ option: String) {
            let control = app.buttons["filter-" + identifier]
            XCTAssertTrue(control.waitForExistence(timeout: 5))
            control.tap()
            let choice = app.buttons[option].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
        }

        app.buttons["area-detail-grabber"].swipeUp()
        pick("grade-system", "Fontainebleau")
        pick("length-min", "5 m")
        pick("length-max", "6 m")
        pick("pitches-min", "1")
        pick("pitches-max", "1")
        XCTAssertEqual(show.label, "Show 3 Routes")
        captureCard("Length and pitch ranges")
        show.tap()
        let length = app.buttons["Remove 5–6 m filter"]
        XCTAssertTrue(length.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["route-link-dernier-jeu"].exists)
        length.tap()
        XCTAssertTrue(app.buttons["Remove 1 pitch filter"].exists)
        XCTAssertTrue(app.buttons["route-link-dernier-jeu"].waitForExistence(timeout: 5))
        app.buttons["area-detail-close"].tap()
        let mapFilter = app.buttons["map-filter-button"]
        XCTAssertTrue(mapFilter.waitForExistence(timeout: 5))
        XCTAssertEqual(mapFilter.value as? String, "Filters active")
        XCTAssertFalse(app.buttons["map-clear-filters"].exists)
        mapFilter.tap()
        app.buttons["filters-clear"].tap()
        app.buttons["filters-apply"].tap()
        XCTAssertEqual(app.buttons["map-filter-button"].value as? String, "No filters")
    }

    @MainActor
    func testApplyAndClearFiltersWithNoMatchingRoutes() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        _ = openCuvierFromSearch(in: app)
        app.buttons["route-filter-button"].tap()
        let handle = app.buttons["area-detail-grabber"]
        handle.swipeUp()
        waitForStablePosition(of: handle)
        app.buttons["style-roof"].tap()
        let apply = app.buttons["filters-apply"]
        XCTAssertEqual(apply.label, "Done")
        XCTAssertTrue(apply.isEnabled)
        app.buttons["Back"].tap()

        let message = app.staticTexts["No Matching Routes"]
        let route = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertEqual(message.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertFalse(app.buttons["Clear Filters"].exists)
        XCTAssertFalse(route.exists)
        captureCard("Area with no matching routes")

        let fullCenter = message.frame.midY
        let fullTop = handle.frame.minY
        handle.swipeDown()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(message.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(message.frame.midY, fullCenter + (handle.frame.minY - fullTop) / 2, accuracy: 2)
        captureCard("Collapsed area with no matching routes")
        handle.swipeUp()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(message.frame.midY, fullCenter, accuracy: 2)

        app.buttons["Remove Roof filter"].tap()
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)

        app.buttons["route-filter-button"].tap()
        app.buttons["style-roof"].tap()
        apply.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        app.buttons["route-filter-button"].tap()
        app.buttons["filters-clear"].tap()
        app.buttons["Back"].tap()
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
    }

    @MainActor
    func testFilteringAndRouteNavigationInBothAppearances() throws {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance)
            _ = openCuvierFromSearch(in: app)
            let areaFilter = app.buttons["route-filter-button"]
            areaFilter.tap()
            XCTAssertTrue(app.staticTexts["Map & Area Filters"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.progressIndicators["offline-download-progress"].exists)
            XCTAssertTrue(areaFilter.waitForNonExistence(timeout: 3))
            let clear = app.buttons["filters-clear"]
            let filterBack = app.buttons["Back"]
            assertCardButton(filterBack)
            XCTAssertLessThan(filterBack.frame.maxX, clear.frame.minX)
            XCTAssertEqual(clear.frame.height, 48, accuracy: 1)
            XCTAssertFalse(clear.isEnabled)
            let slab = app.buttons["style-slab"]
            XCTAssertTrue(slab.waitForExistence(timeout: 5))
            let show = app.buttons["filters-apply"]
            let handle = app.buttons["area-detail-grabber"]
            handle.swipeUp()
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, "Expanded")
            let roof = app.buttons["style-roof"]
            XCTAssertTrue(roof.isHittable)
            roof.tap()
            expectation(for: NSPredicate(format: "label == %@", "Done"), evaluatedWith: show)
            waitForExpectations(timeout: 5)
            XCTAssertTrue(show.isEnabled)
            XCTAssertTrue(roof.isSelected)
            slab.tap()
            XCTAssertTrue(roof.isSelected)
            XCTAssertTrue(slab.isSelected)
            roof.tap()
            expectation(for: NSPredicate(format: "label == %@", "Show 2 Routes"), evaluatedWith: show)
            waitForExpectations(timeout: 8)
            captureCard("\(appearance)-style-chips")
            show.tap()
            let chip = app.buttons["Remove Slab filter"]
            XCTAssertTrue(chip.waitForExistence(timeout: 8))
            XCTAssertTrue(app.buttons["route-link-dernier-jeu"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["route-link-marie-rose"].exists)
            XCTAssertTrue(app.staticTexts["2 routes"].exists)
            captureCard("\(appearance)-area-with-filter")
            XCTAssertEqual(areaFilter.value as? String, "1 active")
            areaFilter.tap()
            XCTAssertTrue(clear.waitForExistence(timeout: 5))
            XCTAssertTrue(clear.isEnabled)
            clear.tap()
            XCTAssertFalse(clear.isEnabled)
            filterBack.tap()
            XCTAssertTrue(areaFilter.waitForExistence(timeout: 5))
            XCTAssertFalse(chip.exists)
            XCTAssertEqual(areaFilter.value as? String, "No filters")
            XCTAssertTrue(app.staticTexts["4 routes"].waitForExistence(timeout: 3))

            XCTAssertEqual(app.buttons["area-detail-grabber"].value as? String, "Expanded")
            app.buttons["route-link-marie-rose"].tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 8))
            XCTAssertEqual(app.staticTexts["route-detail-name"].label, "La Marie-Rose")
            let back = app.buttons["area-route-back"]
            assertRouteHeader(in: app, origin: "area")
            XCTAssertTrue(areaFilter.waitForNonExistence(timeout: 3))
            captureCard("\(appearance)-route-from-area")
            XCTAssertEqual(app.staticTexts["route-area-name"].label, "Cuvier")
            XCTAssertFalse(app.otherElements["route-detail-map"].exists)
            app.buttons["route-show-area"].tap()
            XCTAssertEqual(app.buttons["area-detail-grabber"].value as? String, "Collapsed")
            XCTAssertTrue(app.staticTexts["route-detail-name"].exists)
            back.tap()
            XCTAssertTrue(app.staticTexts["area-detail-name"].waitForExistence(timeout: 5))
            XCTAssertFalse(chip.exists)
            app.buttons["route-link-marie-rose"].tap()
            XCTAssertTrue(app.buttons["area-route-close"].waitForExistence(timeout: 5))
            app.buttons["area-route-close"].tap()
            XCTAssertTrue(app.otherElements["area-detail-panel"].firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["map-search-button"].isHittable)
            app.terminate()
        }
    }
}
