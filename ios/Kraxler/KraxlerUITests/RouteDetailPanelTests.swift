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
    func testRouteAtTopPullsDownWithItsAreaHeader() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        app.buttons["route-link-marie-rose"].tap()
        let area = app.staticTexts["route-area-name"]
        waitForStablePosition(of: area)
        let name = app.staticTexts["route-detail-name"]
        let gap = name.frame.minY - area.frame.maxY
        let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 248)),
                    withVelocity: XCUIGestureVelocity(rawValue: 115), thenHoldForDuration: 0.6)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(name.frame.minY - area.frame.maxY, gap, accuracy: 2)
        XCTAssertTrue(app.buttons["area-route-back"].isHittable)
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
        XCTAssertEqual(show.label, "Show Area")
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
    func testVerticalDragsOnTopoResizeTheCardAndTapStillOpensPhoto() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        app.buttons["route-link-scampi-fritti"].tap()
        let photo = app.buttons["open-topo-scampi-fritti-0"]
        let viewer = app.descendants(matching: .any)["topo-viewer-image"].firstMatch
        XCTAssertTrue(photo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        waitForStablePosition(of: photo)
        for (dy, state) in [(160.0, "Collapsed"), (-160.0, "Expanded")] {
            let start = photo.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.12))
            start.press(forDuration: 0.45, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                        withVelocity: XCUIGestureVelocity(rawValue: 500), thenHoldForDuration: 0.1)
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, state)
            XCTAssertFalse(viewer.exists)
        }
        photo.tap()
        XCTAssertTrue(viewer.waitForExistence(timeout: 4))
    }

    @MainActor
    func testTopoPagingInHalfCardPreservesRouteAndPageWhenExpanded() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        app.buttons["route-link-marie-rose"].tap()
        let first = app.buttons["open-topo-marie-rose-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 4))
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        let gallery = app.scrollViews["route-topo-gallery"]
        let left = gallery.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.12))
        let right = gallery.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.12))
        captureCard("Topo visible in half card")
        right.press(forDuration: 0.05, thenDragTo: left)
        let portrait = app.buttons["open-topo-marie-rose-1"]
        XCTAssertTrue(portrait.waitForExistence(timeout: 4))
        XCTAssertEqual(portrait.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(portrait.frame.midX, app.frame.midX, accuracy: 1)
        captureCard("Second topo after expanding")
        portrait.swipeRight()
        XCTAssertTrue(first.isSelected)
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
        captureCard("Landscape topo in the route card")
        let title = app.staticTexts["route-detail-name"]
        XCTAssertEqual(save.frame.minY - title.frame.maxY, 4, accuracy: 1)
        XCTAssertEqual(save.frame.midY, app.staticTexts["route-detail-grade"].frame.midY, accuracy: 1)
        assertCardButton(app.buttons["route-show-area"])
        let photo = app.buttons["open-topo-marie-rose-0"]
        let portrait = app.buttons["open-topo-marie-rose-1"]
        XCTAssertTrue(photo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        XCTAssertTrue(portrait.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        XCTAssertLessThan(portrait.frame.minX, app.frame.maxX)
        XCTAssertFalse(app.buttons["expand-topo"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["route-topo-page"].firstMatch.exists)
        let shared = app.staticTexts["Route number 14"]
        XCTAssertTrue(shared.exists)
        let originalY = shared.frame.minY
        photo.swipeLeft()
        XCTAssertTrue(portrait.wait(for: \.isSelected, toEqual: true, timeout: 4))
        XCTAssertLessThan(portrait.frame.width, portrait.frame.height)
        XCTAssertEqual(shared.frame.minY, originalY, accuracy: 1)
        captureCard("Portrait in photo strip")

        portrait.tap()
        let close = app.buttons["topo-viewer-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        let viewer = app.descendants(matching: .any)["topo-viewer-image"].firstMatch
        waitForStablePosition(of: viewer)
        let fitted = viewer.value as? String
        XCTAssertNotNil(fitted)
        captureCard("Full-screen portrait topo")
        viewer.doubleTap()
        XCTAssertNotEqual(viewer.value as? String, fitted)
        viewer.swipeUp()
        captureCard("Detail after zooming and panning")
        viewer.swipeDown()
        XCTAssertTrue(close.exists)
        viewer.doubleTap()
        XCTAssertEqual(viewer.value as? String, fitted)
        viewer.pinch(withScale: 2, velocity: 2)
        XCTAssertNotEqual(viewer.value as? String, fitted)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertTrue(portrait.isSelected)
        portrait.swipeRight()
        XCTAssertTrue(photo.wait(for: \.isSelected, toEqual: true, timeout: 4))
        XCTAssertEqual(shared.frame.minY, originalY, accuracy: 1)
        app.buttons["area-route-back"].tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 3))
        app.buttons["route-link-scampi-fritti"].tap()
        let single = app.buttons["open-topo-scampi-fritti-0"]
        XCTAssertTrue(single.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        XCTAssertTrue(app.staticTexts["Route number 16"].exists)
        captureCard("Route with one topo image")
        single.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        viewer.swipeDown()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
    }

    @MainActor
    func testPullingDownAPhotoCanCancelOrReturnToTheSameCard() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-gallery", "-ui-test-long-area-name"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        func pull(_ element: XCUIElement, by distance: CGFloat, named name: String) {
            let from = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            XCTContext.runActivity(named: name) { _ in
                from.press(forDuration: 0.2, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)),
                           withVelocity: XCUIGestureVelocity(rawValue: 185), thenHoldForDuration: 0.55)
            }
        }
        handle.tap()
        waitForStablePosition(of: handle)
        pull(handle, by: 310, named: "Collapse wrapped area")
        XCTAssertEqual(handle.value as? String, "Collapsed")
        app.buttons["route-link-marie-rose"].tap()
        XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 4))
        handle.tap()
        waitForStablePosition(of: handle)
        pull(handle, by: 310, named: "Collapse route")
        XCTAssertEqual(handle.value as? String, "Collapsed")
        handle.tap()
        waitForStablePosition(of: handle)
        let photo = app.buttons["open-topo-marie-rose-0"]
        XCTAssertTrue(photo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        photo.tap()
        let close = app.buttons["topo-viewer-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        let viewer = app.descendants(matching: .any)["topo-viewer-image"].firstMatch
        waitForStablePosition(of: viewer)
        viewer.swipeLeft()
        let original = viewer.frame
        captureCard("Before interactive photo dismissal")
        pull(viewer, by: 45, named: "Cancel short photo drag")
        XCTAssertTrue(close.exists)
        XCTAssertEqual(viewer.frame, original)
        pull(viewer, by: 275, named: "Pull photo toward route")
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        let portrait = app.buttons["open-topo-marie-rose-1"]
        XCTAssertTrue(portrait.isSelected)
        XCTAssertTrue(portrait.isHittable)
        XCTAssertEqual(handle.value as? String, "Expanded")
        captureCard("After interactive photo dismissal")
    }

    @MainActor
    func testViewerPagesOnlyAtFitAndDismissesToTheVisibleTopo() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        app.buttons["route-link-dernier-jeu"].tap()
        let first = app.buttons["open-topo-dernier-jeu-0"]
        let second = app.buttons["open-topo-dernier-jeu-1"]
        XCTAssertTrue(first.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        first.tap()
        let close = app.buttons["topo-viewer-close"]
        let viewer = app.descendants(matching: .any)["topo-viewer-image"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        XCTAssertEqual(viewer.label, "Topo showing route number 14")
        captureCard("Landscape before full screen swipe")
        viewer.doubleTap()
        viewer.swipeLeft()
        viewer.swipeDown()
        XCTAssertTrue(close.exists)
        XCTAssertEqual(viewer.label, "Topo showing route number 14")
        viewer.doubleTap()
        viewer.swipeLeft()
        XCTAssertEqual(viewer.label, "Topo showing route number 15")
        captureCard("Portrait after full screen swipe")
        viewer.swipeLeft()
        viewer.swipeLeft()
        XCTAssertEqual(viewer.label, "Topo showing route number 17")
        let fitted = viewer.value as? String
        XCTAssertNotNil(fitted)
        viewer.doubleTap()
        XCTAssertNotEqual(viewer.value as? String, fitted)
        viewer.doubleTap()
        viewer.swipeRight()
        viewer.swipeRight()
        viewer.swipeRight()
        XCTAssertEqual(viewer.label, "Topo showing route number 14")
        viewer.swipeLeft()
        viewer.swipeDown()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertTrue(second.isSelected)
        XCTAssertTrue(app.staticTexts["Route number 15"].exists)
        captureCard("Second topo after swipe down")
        second.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        viewer.swipeRight()
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(app.staticTexts["Route number 14"].exists)
    }

    @MainActor
    func testLongRouteTitleExpandsAboveTheGradeAndReturnsToOneLine() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-long-name", "-ui-test-gallery"])
        _ = openCuvierFromSearch(in: app)
        app.buttons["route-link-marie-rose"].tap()
        let title = app.staticTexts["route-detail-name"]
        let grade = app.staticTexts["route-detail-grade"]
        let handle = app.buttons["area-detail-grabber"]
        waitForStablePosition(of: title)
        let singleLine = title.frame.height
        let gradeOffset = grade.frame.minY - handle.frame.minY
        XCTAssertEqual(title.label, "La Marie-Rose par la traversée de Cuvier")
        XCTAssertEqual(handle.value as? String, "Collapsed")
        slowlyExpandCard(handle)
        XCTAssertGreaterThan(title.frame.height, singleLine)
        XCTAssertEqual(app.staticTexts.matching(identifier: "route-detail-name").count, 1)
        XCTAssertLessThan(title.frame.maxY, grade.frame.minY)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 154)),
                    withVelocity: XCUIGestureVelocity(rawValue: 850), thenHoldForDuration: 0.05)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(grade.frame.minY - handle.frame.minY, gradeOffset, accuracy: 1)
        XCTAssertEqual(title.frame.height, singleLine, accuracy: 1)
        XCTAssertLessThan(title.frame.maxY, grade.frame.minY)

        let photo = app.buttons["open-topo-marie-rose-0"]
        let fromPhoto = photo.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.12))
        fromPhoto.press(forDuration: 0.35, thenDragTo: fromPhoto.withOffset(CGVector(dx: 0, dy: -175)),
                        withVelocity: XCUIGestureVelocity(rawValue: 850), thenHoldForDuration: 0.05)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertTrue(photo.isSelected)
        XCTAssertGreaterThan(title.frame.height, singleLine)
        let pause = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        pause.press(forDuration: 0.1, thenDragTo: pause.withOffset(CGVector(dx: 0, dy: 260)),
                    withVelocity: XCUIGestureVelocity(rawValue: 90), thenHoldForDuration: 2)
        waitForStablePosition(of: handle)
        XCTAssertEqual(grade.frame.minY - handle.frame.minY, gradeOffset, accuracy: 1)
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
