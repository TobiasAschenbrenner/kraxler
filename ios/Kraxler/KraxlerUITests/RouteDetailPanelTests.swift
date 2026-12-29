import XCTest

final class RouteDetailPanelTests: XCTestCase {
    @MainActor
    func testRouteScrollHandsOffTheRouteNameAndRestoresTheArea() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-long-route"])
        _ = openCuvierFromSearch(in: app)
        app.buttons["area-detail-grabber"].tap()
        app.buttons["route-link-marie-rose"].tap()
        let area = app.staticTexts["route-area-name"]
        XCTAssertTrue(area.waitForExistence(timeout: 5))
        let close = app.buttons["area-route-close"]
        let original = close.frame
        let areaFrame = area.frame
        let route = app.staticTexts["route-detail-name"]
        let scroll = app.scrollViews["route-detail-screen"].firstMatch
        let pinned = app.staticTexts["route-header-name"]
        XCTAssertEqual(area.label, "Cuvier")
        XCTAssertFalse(pinned.exists)
        // Pause where an opaque header used to slice off the top of the name.
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.65))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -33)),
                    withVelocity: XCUIGestureVelocity(rawValue: 75), thenHoldForDuration: 0.4)
        XCTAssertTrue(route.isHittable)
        XCTAssertFalse(pinned.exists)
        captureCard("Route name approaching the buttons")

        // Stop with the large title directly under the glass, where both
        // copies used to be legible at once.
        let drag = CGVector(dx: 0, dy: -route.frame.height - 30)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(drag),
                    withVelocity: XCUIGestureVelocity(rawValue: 95), thenHoldForDuration: 0.4)
        XCTAssertTrue(pinned.waitForExistence(timeout: 3))
        XCTAssertFalse(route.exists)
        captureCard("Route name handoff just inside glass")
        scroll.swipeUp()
        XCTAssertFalse(route.isHittable)
        XCTAssertTrue(pinned.waitForExistence(timeout: 3))
        XCTAssertEqual(pinned.label, "La Marie-Rose")
        XCTAssertEqual(pinned.frame.height, areaFrame.height, accuracy: 1)
        XCTAssertEqual(area.label, "Cuvier")
        XCTAssertGreaterThanOrEqual(area.frame.minY, pinned.frame.maxY - 1)
        XCTAssertLessThan(area.frame.height, pinned.frame.height)
        XCTAssertGreaterThanOrEqual(pinned.frame.minY, original.minY - 1)
        XCTAssertLessThanOrEqual(area.frame.maxY, original.maxY + 1)
        XCTAssertEqual(close.frame, original)
        captureCard("Route description under pinned route name")
        for _ in 0..<4 {
            if route.isHittable { break }
            scroll.swipeDown()
        }
        XCTAssertTrue(route.isHittable)
        XCTAssertTrue(area.waitForExistence(timeout: 3))
        XCTAssertFalse(pinned.exists)
        XCTAssertEqual(area.frame, areaFrame)
    }

    @MainActor
    func testRouteStylesWrapWithoutSidewaysScrolling() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: [
            "-ui-test-many-route-styles", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"
        ])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.swipeUp()
        waitForStablePosition(of: handle)
        app.buttons["route-link-marie-rose"].tap()
        let slab = app.staticTexts["Slab"]
        let last = app.staticTexts["Traverse"]
        waitForStablePosition(of: slab)
        XCTAssertTrue(last.isHittable)
        XCTAssertGreaterThan(last.frame.minY, slab.frame.maxY)
        XCTAssertFalse(app.scrollViews["route-detail-styles"].exists)
        for tag in ["Slab", "Vertical", "Overhang", "Roof", "Crack", "Chimney", "Arête", "Traverse"] {
            let item = app.staticTexts[tag]
            XCTAssertTrue(item.isHittable)
            XCTAssertTrue(app.frame.contains(item.frame))
        }
        let firstFrame = slab.frame
        let lastFrame = last.frame
        app.staticTexts["Overhang"].swipeLeft()
        XCTAssertEqual(slab.frame, firstFrame)
        XCTAssertEqual(last.frame, lastFrame)
        captureCard("Fixed route tags in large text")
    }

    @MainActor
    func testShowAreaStaysAnchoredAcrossRouteExpansionAndCollapse() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let filters = app.buttons["route-filter-button"]
        let show = app.buttons["route-show-area"]
        waitForStablePosition(of: handle)
        app.buttons["route-link-marie-rose"].tap()
        waitForStablePosition(of: show)
        XCTAssertEqual(show.label, "Show area")
        assertCardButton(show)
        captureCard("Area map action")
        XCTAssertFalse(filters.exists)
        let original = show.frame
        XCTAssertEqual(original.maxX, app.frame.maxX - 20, accuracy: 1)
        XCTAssertEqual(handle.value as? String, "Collapsed")

        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(show.frame, original)
        XCTAssertTrue(show.isHittable)
        show.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(show.frame, original)
        app.buttons["area-route-back"].tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 3))
        XCTAssertFalse(show.exists)
    }

    @MainActor
    func testRouteSummaryAndSharedOrDistinctTopoNumbers() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let grabber = app.buttons["area-detail-grabber"]
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        let filter = app.buttons["route-filter-button"]
        XCTAssertTrue(filter.isHittable)
        captureCard("Area before opening a route")
        app.buttons["route-link-marie-rose"].tap()
        XCTAssertFalse(filter.exists)
        let save = app.buttons["route-save-button"]
        waitForStablePosition(of: save)
        captureCard("Route summary and continuous topo gallery")
        let title = app.staticTexts["route-detail-name"]
        XCTAssertEqual(save.frame.minY - title.frame.maxY, 4, accuracy: 1)
        XCTAssertEqual(save.frame.midY, app.staticTexts["route-detail-grade"].frame.midY, accuracy: 1)
        assertCardButton(app.buttons["route-show-area"])
        let captions = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Route number 14"))
        XCTAssertEqual(captions.count, 1)
        func checkCaption(_ number: String, on topo: String) {
            let card = app.otherElements["route-topo-" + topo]
            let caption = card.staticTexts["Route number " + number]
            XCTAssertTrue(caption.waitForExistence(timeout: 3))
            XCTAssertEqual(caption.frame.maxY, card.frame.maxY, accuracy: 2)
            XCTAssertGreaterThan(caption.frame.minY, card.frame.minY + 100)
        }
        checkCaption("14", on: "marie-rose-2")
        let scroll = app.scrollViews["route-detail-screen"].firstMatch
        for _ in 0..<3 where !captions.firstMatch.isHittable { scroll.swipeUp() }
        XCTAssertTrue(captions.firstMatch.isHittable)
        captureCard("Shared route number below the final topo")
        app.buttons["area-route-back"].tap()
        app.buttons["route-link-dernier-jeu"].tap()
        XCTAssertTrue(app.otherElements["route-topo-dernier-jeu-1"].waitForExistence(timeout: 4))
        captureCard("Route with separate topo numbers")
        XCTAssertEqual(captions.count, 1)
        checkCaption("14", on: "dernier-jeu-0")
        checkCaption("15", on: "dernier-jeu-1")
        app.buttons["area-route-back"].tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 3))
        app.buttons["route-link-scampi-fritti"].tap()
        checkCaption("16", on: "scampi-fritti-0")
        captureCard("Route with one topo image")
    }

    @MainActor
    func testOverflowingRouteNameKeepsOneLabelAndStableButtons() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-route", "-ui-test-long-name"])
        _ = openCuvierFromSearch(in: app)
        let grabber = app.buttons["area-detail-grabber"]
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        app.buttons["route-link-marie-rose"].tap()
        let close = app.buttons["area-route-close"]
        waitForStablePosition(of: close)
        let bounds = close.frame
        let scroll = app.scrollViews["route-detail-screen"].firstMatch
        let title = app.staticTexts["route-detail-name"]
        let area = app.staticTexts["route-area-name"]
        let areaFrame = area.frame
        let height = title.frame.height
        XCTAssertGreaterThan(height, bounds.height)
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let drag = CGVector(dx: 0, dy: -height / 2 - 22)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(drag),
                    withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.4)
        XCTAssertLessThan(title.frame.minY, areaFrame.maxY)
        XCTAssertGreaterThan(title.frame.maxY, bounds.maxY)
        XCTAssertEqual(area.frame, areaFrame)
        XCTAssertFalse(app.staticTexts["route-header-name"].exists)
        captureCard("Wrapped route passing below the area label")

        scroll.swipeUp()
        let names = app.staticTexts.matching(identifier: "route-header-name")
        XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(names.count, 1)
        XCTAssertEqual(names.firstMatch.label, "La Marie-Rose par la traversée de Cuvier")
        XCTAssertEqual(app.staticTexts["route-area-name"].label, "Cuvier")
        captureCard("Overflowing route name")
        XCTAssertEqual(close.frame, bounds)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }
}
