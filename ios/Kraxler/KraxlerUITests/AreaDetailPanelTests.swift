import XCTest

final class AreaDetailPanelTests: XCTestCase {
    @MainActor
    func testAreaPanelPresentationAndDismissalInBothAppearances() throws {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance)
            let searchTop = openCuvierFromSearch(in: app)
            let panel = app.otherElements["area-detail-panel"].firstMatch
            let handle = app.buttons["area-detail-grabber"]
            XCTAssertTrue(panel.waitForExistence(timeout: 8))
            waitForStablePosition(of: handle)
            let collapsedTop = handle.frame.minY
            XCTAssertEqual(collapsedTop, searchTop, accuracy: 3)
            XCTAssertEqual(panel.frame.minX, app.frame.minX + 8, accuracy: 1)
            XCTAssertEqual(panel.frame.maxX, app.frame.maxX - 8, accuracy: 1)

            let filter = app.buttons["route-filter-button"]
            let download = app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier IN %@", ["offline-download-button", "offline-download-menu"])
            ).firstMatch
            let close = app.buttons["area-detail-close"]
            assertCardButton(close)
            XCTAssertTrue(filter.isHittable)
            XCTAssertGreaterThanOrEqual(filter.frame.height, 48)
            XCTAssertGreaterThanOrEqual(download.frame.height, 48)
            XCTAssertEqual(close.frame.maxX, panel.frame.maxX - 20, accuracy: 1)
            XCTAssertEqual(close.frame.midY - panel.frame.minY, panel.frame.maxX - close.frame.midX, accuracy: 1)
            XCTAssertTrue(download.exists)
            XCTAssertLessThan(download.frame.maxX, close.frame.minX)
            XCTAssertEqual(filter.frame.midY, download.frame.midY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(filter.frame.minX - download.frame.maxX, 10)
            XCTAssertLessThan(panel.frame.maxY - filter.frame.maxY, 48)
            XCTAssertGreaterThanOrEqual(filter.frame.minY - close.frame.maxY, 100)
            XCTAssertTrue(app.buttons["route-link-marie-rose"].label.contains("Saved"))
            XCTAssertTrue(app.buttons["route-link-marie-rose"].label.contains("Ticked"))
            XCTAssertFalse(app.buttons["route-link-scampi-fritti"].label.contains("Ticked"))
            XCTAssertFalse(app.staticTexts["area-routes-heading"].exists)
            XCTAssertGreaterThanOrEqual(app.buttons["route-link-marie-rose"].frame.minY,
                                        app.staticTexts["Mostly bouldering"].frame.maxY + 16)
            let filterPosition = filter.frame
            let downloadPosition = download.frame
            capture("\(appearance)-approved-area-card")

            app.staticTexts["area-detail-name"].swipeUp()
            waitForStablePosition(of: handle)
            XCTAssertLessThan(handle.frame.minY, collapsedTop - 100)
            XCTAssertEqual(handle.value as? String, "Expanded")
            XCTAssertEqual(filter.frame, filterPosition)
            XCTAssertEqual(download.frame, downloadPosition)
            capture("\(appearance)-approved-area-expanded")
            app.buttons["route-link-marie-rose"].swipeDown()
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.frame.minY, collapsedTop, accuracy: 3)
            XCTAssertEqual(handle.value as? String, "Collapsed")
            XCTAssertEqual(filter.frame, filterPosition)
            XCTAssertEqual(download.frame, downloadPosition)
            handle.swipeDown()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5))

            let pin = app.descendants(matching: .any)["map-area-cuvier"].firstMatch
            XCTAssertTrue(pin.waitForExistence(timeout: 8))
            pin.tap()
            XCTAssertTrue(app.buttons["area-detail-close"].waitForExistence(timeout: 8))
            app.buttons["area-detail-close"].tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
            pin.tap()
            XCTAssertTrue(app.buttons["area-detail-close"].waitForExistence(timeout: 8))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28)).tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["map-search-button"].isHittable)
            app.terminate()
        }
    }

    @MainActor
    func testCompactAreaKeepsSummaryAndRestoresSpacingAtTop() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let originalTop = handle.frame.minY
        XCTAssertFalse(app.staticTexts["area-routes-heading"].exists)
        let list = app.collectionViews.firstMatch
        list.swipeUp()
        waitForStablePosition(of: handle)
        XCTAssertLessThan(handle.frame.minY, originalTop - 100)
        let fullTop = handle.frame.minY
        let title = app.staticTexts["area-detail-name"]
        let originalTitle = title.frame
        let close = app.buttons["area-detail-close"]
        let originalClose = close.frame
        let count = app.staticTexts["22 routes"]
        let grades = app.staticTexts["6A–6C+"]
        let discipline = app.staticTexts["Mostly bouldering"]
        XCTAssertTrue(count.isHittable && grades.isHittable && discipline.isHittable)
        let first = app.buttons["route-link-marie-rose"]
        let firstY = first.frame.minY
        XCTAssertGreaterThanOrEqual(firstY, count.frame.maxY + 16)
        list.swipeUp()
        XCTAssertEqual(handle.frame.minY, fullTop, accuracy: 2)
        capture("Compact area name above scrolled routes")
        // Noninteractive labels behind the material are not tap targets on all iOS versions.
        for item in [count, grades, discipline] {
            XCTAssertTrue(item.exists)
            XCTAssertGreaterThan(item.frame.height, 0)
            XCTAssertTrue(app.frame.contains(item.frame))
            XCTAssertGreaterThanOrEqual(item.frame.minY, title.frame.maxY - 1)
            XCTAssertLessThanOrEqual(item.frame.maxY, originalClose.maxY + 1)
        }
        XCTAssertEqual(title.label, "Cuvier")
        XCTAssertLessThan(title.frame.height, originalTitle.height)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(close.frame, originalClose)
        XCTAssertFalse(first.exists && first.isHittable)
        let last = app.buttons["route-link-long-18"]
        let filter = app.buttons["route-filter-button"]
        for _ in 0..<7 {
            if last.exists && last.frame.maxY < filter.frame.minY { break }
            list.swipeUp()
        }
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThan(last.frame.maxY, filter.frame.minY)
        for _ in 0..<7 {
            if first.exists && abs(first.frame.minY - firstY) < 1 { break }
            list.swipeDown()
        }
        XCTAssertEqual(first.frame.minY, firstY, accuracy: 1)
        XCTAssertTrue(count.isHittable && grades.isHittable && discipline.isHittable)
        XCTAssertEqual(title.frame, originalTitle)
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(handle.frame.minY, fullTop, accuracy: 2)
    }

    @MainActor
    func testAreaTitleMovesBeforeTheCompactHandoffWhileControlsStayFixed() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        slowlyExpandArea(in: app, handle: handle)
        let close = app.buttons["area-detail-close"]
        let originalClose = close.frame
        let name = app.staticTexts["area-detail-name"]
        let originalTitle = name.frame
        let count = app.staticTexts["22 routes"]
        let originalCount = count.frame
        XCTAssertGreaterThan(originalCount.minY, originalClose.maxY)
        let list = app.collectionViews.firstMatch
        func dragUp(_ distance: CGFloat) {
            // Start on the summary itself to catch a separately pinned header.
            let start = count.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.5)
        }
        let first = app.buttons["route-link-marie-rose"]
        let originalGap = first.frame.minY - originalCount.maxY
        dragUp(17)
        capture("Area title lifting before the handoff")
        XCTAssertEqual(first.frame.minY - count.frame.maxY, originalGap, accuracy: 1)
        XCTAssertGreaterThanOrEqual(count.frame.minY, originalClose.maxY)
        XCTAssertEqual(count.frame.minY - name.frame.minY, originalCount.minY - originalTitle.minY, accuracy: 1)
        XCTAssertLessThan(name.frame.minY, originalTitle.minY)
        XCTAssertEqual(name.frame.height, originalTitle.height, accuracy: 1)
        XCTAssertEqual(close.frame, originalClose)
        dragUp(42)
        capture("Area title just after the handoff")
        XCTAssertLessThanOrEqual(count.frame.maxY, originalClose.maxY + 1)
        XCTAssertLessThan(name.frame.height, originalTitle.height)
        XCTAssertEqual(close.frame, originalClose)
        list.swipeDown()
        XCTAssertGreaterThan(count.frame.minY, originalClose.maxY)
        XCTAssertEqual(name.frame, originalTitle)
    }

    @MainActor
    func testWrappedAreaTitleSurvivesShortDragsAndRepeatedScrolling() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-wrapped-area"])
        app.buttons["map-search-button"].tap()
        let field = app.textFields["map-search-field"]
        waitForStablePosition(of: field)
        field.tap()
        field.typeText("richard\n")
        let result = app.buttons["search-area-cuvier"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        let count = app.staticTexts["10 routes"]
        XCTAssertTrue(count.waitForExistence(timeout: 6))
        let grabber = app.buttons["area-detail-grabber"]
        waitForStablePosition(of: grabber)
        let title = app.staticTexts["area-detail-name"]
        let halfHeight = title.frame.height
        let first = app.buttons["route-link-marie-rose"]
        let gap = first.frame.minY - count.frame.maxY
        XCTAssertGreaterThanOrEqual(gap, 16)
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        let list = app.collectionViews.firstMatch
        let expandedHeight = title.frame.height
        XCTAssertEqual(title.label, "Richard-Wagner-Fels")
        XCTAssertEqual(halfHeight, expandedHeight, accuracy: 1)
        XCTAssertEqual(first.frame.minY - count.frame.maxY, gap, accuracy: 1)
        let end = app.buttons["route-link-long-6"]
        if expandedHeight > 48 {
            // A wrapped line must scroll away with the list, instead of
            // turning into a blank band when the compact bar takes over.
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7))
            let firstY = first.frame.minY
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -29)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.4)
            XCTAssertLessThan(first.frame.minY, firstY - 10)
            XCTAssertEqual(title.frame.height, expandedHeight, accuracy: 1)
            capture("Wrapped title while its extra line scrolls away")
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -34)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.4)
            XCTAssertLessThan(title.frame.height, expandedHeight)
            let close = app.buttons["area-detail-close"]
            XCTAssertLessThanOrEqual(first.frame.minY - close.frame.maxY, 48)
            capture("First route beneath the newly centered title")
            list.swipeDown()
            XCTAssertEqual(first.frame.minY, firstY, accuracy: 1)
        }
        for pass in 1...2 {
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7))
            // Stop at the reported position, then cross the full two-line header on the next pass.
            let distance: CGFloat = pass == 1 ? 78 : 130
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            if pass == 2 { XCTAssertLessThan(title.frame.height, expandedHeight) }
            capture("Wrapped title after a short drag \(pass)")
            list.swipeUp()
            XCTAssertLessThan(title.frame.height, expandedHeight)
            XCTAssertTrue(count.exists)
            XCTAssertGreaterThanOrEqual(count.frame.minY, title.frame.maxY - 1)
            XCTAssertLessThanOrEqual(count.frame.maxY, app.buttons["area-detail-close"].frame.maxY + 1)
            XCTAssertTrue(end.isHittable)
            capture("Wrapped title at bottom \(pass)")
            list.swipeDown()
            XCTAssertTrue(first.isHittable)
            XCTAssertEqual(title.frame.height, expandedHeight, accuracy: 1)
            XCTAssertEqual(grabber.value as? String, "Expanded")
        }
        app.buttons["area-detail-close"].tap()
        XCTAssertTrue(count.waitForNonExistence(timeout: 3))
    }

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
        capture("Route name approaching the buttons")

        // Stop with the large title directly under the glass, where both
        // copies used to be legible at once.
        let drag = CGVector(dx: 0, dy: -route.frame.height - 30)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(drag),
                    withVelocity: XCUIGestureVelocity(rawValue: 95), thenHoldForDuration: 0.4)
        XCTAssertTrue(pinned.waitForExistence(timeout: 3))
        XCTAssertFalse(route.exists)
        capture("Route name handoff just inside glass")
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
        capture("Route description under pinned route name")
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
        capture("Area filters half")

        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(apply.frame, original)
        capture("Area filters full")
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(apply.frame, original)
        app.buttons["Back"].tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 3))
        XCTAssertFalse(apply.exists)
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
        capture("Fixed route tags in large text")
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
        capture("Area map action")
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
        capture("Area before opening a route")
        app.buttons["route-link-marie-rose"].tap()
        XCTAssertFalse(filter.exists)
        let save = app.buttons["route-save-button"]
        waitForStablePosition(of: save)
        capture("Route summary and continuous topo gallery")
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
        capture("Shared route number below the final topo")
        app.buttons["area-route-back"].tap()
        app.buttons["route-link-dernier-jeu"].tap()
        XCTAssertTrue(app.otherElements["route-topo-dernier-jeu-1"].waitForExistence(timeout: 4))
        capture("Route with separate topo numbers")
        XCTAssertEqual(captions.count, 1)
        checkCaption("14", on: "dernier-jeu-0")
        checkCaption("15", on: "dernier-jeu-1")
        app.buttons["area-route-back"].tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 3))
        app.buttons["route-link-scampi-fritti"].tap()
        checkCaption("16", on: "scampi-fritti-0")
        capture("Route with one topo image")
    }

    @MainActor
    func testLongAreaLabelAndActionsWhenReturningFromRoute() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area-name"])
        _ = openCuvierFromSearch(in: app)
        let grabber = app.buttons["area-detail-grabber"]
        let filter = app.buttons["route-filter-button"]
        waitForStablePosition(of: grabber)
        let position = filter.frame
        for height in ["Collapsed", "Expanded"] {
            if height == "Expanded" {
                grabber.swipeUp()
                waitForStablePosition(of: grabber)
            }
            app.buttons["route-link-marie-rose"].tap()
            let back = app.buttons["area-route-back"]
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            XCTAssertFalse(filter.exists)
            let names = app.staticTexts.matching(identifier: "route-area-name")
            XCTAssertEqual(names.count, 1)
            XCTAssertEqual(names.firstMatch.label, "Cuvier — Secteur de la Marie-Rose")
            XCTAssertGreaterThan(names.firstMatch.frame.minX, back.frame.maxX)
            XCTAssertLessThan(names.firstMatch.frame.maxX, app.buttons["area-route-close"].frame.minX)
            capture("Long area name in \(height) route")
            back.tap()
            XCTAssertTrue(app.staticTexts["area-detail-name"].waitForExistence(timeout: 5))
            XCTAssertTrue(filter.isHittable)
            XCTAssertEqual(filter.frame, position)
            XCTAssertEqual(app.buttons.matching(identifier: "route-filter-button").count, 1)
            XCTAssertFalse(app.buttons["route-show-area"].exists)
            XCTAssertEqual(grabber.value as? String, height)
        }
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
        capture("Wrapped route passing below the area label")

        scroll.swipeUp()
        let names = app.staticTexts.matching(identifier: "route-header-name")
        XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(names.count, 1)
        XCTAssertEqual(names.firstMatch.label, "La Marie-Rose par la traversée de Cuvier")
        XCTAssertEqual(app.staticTexts["route-area-name"].label, "Cuvier")
        capture("Overflowing route name")
        XCTAssertEqual(close.frame, bounds)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testDownloadProgressUpdateAndRemovalFromAreaPill() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-slow-map-removal"])
        _ = openCuvierFromSearch(in: app)
        let download = app.buttons["offline-download-button"]
        let menu = app.buttons["offline-download-menu"]
        let ring = app.descendants(matching: .any)["offline-download-progress"].firstMatch
        download.tap()
        XCTAssertTrue(ring.waitForExistence(timeout: 4))
        capture("Area downloading")
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertEqual(menu.value as? String, "Available offline")
        XCTAssertFalse(app.staticTexts["Available offline"].exists)
        capture("Area downloaded")
        let cloudFrame = menu.frame
        let handle = app.buttons["area-detail-grabber"]
        for distance: CGFloat in [-290, 290] {
            let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.25)
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, distance < 0 ? "Expanded" : "Collapsed")
            XCTAssertEqual(menu.frame, cloudFrame)
        }
        menu.tap()
        XCTAssertTrue(app.buttons["Update download"].waitForExistence(timeout: 5))
        let actions = app.buttons["Update download"].frame.union(app.buttons["Remove download"].frame)
        XCTAssertTrue(actions.intersects(cloudFrame))
        XCTAssertLessThan(actions.midY, cloudFrame.midY)
        XCTAssertTrue(app.frame.contains(actions))
        capture("Area menu")
        app.buttons["Update download"].tap()
        XCTAssertTrue(ring.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Remove download"].tap()
        XCTAssertTrue(download.waitForExistence(timeout: 3))
        XCTAssertFalse(menu.exists)
        XCTAssertFalse(ring.exists)
        XCTAssertFalse(download.isEnabled)
        XCTAssertTrue(download.wait(for: \.isEnabled, toEqual: true, timeout: 7))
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
        capture("Scrolled filters with large text")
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
        XCTAssertEqual(show.label, "Show 3 routes")
        capture("Length and pitch ranges")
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
    func testFilteringAndRouteNavigationInBothAppearances() throws {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance)
            _ = openCuvierFromSearch(in: app)
            app.buttons["route-filter-button"].tap()
            XCTAssertTrue(app.staticTexts["Map & Area Filters"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.progressIndicators["offline-download-progress"].exists)
            XCTAssertTrue(app.buttons["route-filter-button"].waitForNonExistence(timeout: 3))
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
            expectation(for: NSPredicate(format: "label == %@", "No matches"), evaluatedWith: show)
            waitForExpectations(timeout: 5)
            XCTAssertFalse(show.isEnabled)
            XCTAssertTrue(roof.isSelected)
            slab.tap()
            XCTAssertTrue(roof.isSelected)
            XCTAssertTrue(slab.isSelected)
            roof.tap()
            expectation(for: NSPredicate(format: "label == %@", "Show 2 routes"), evaluatedWith: show)
            waitForExpectations(timeout: 8)
            capture("\(appearance)-style-chips")
            show.tap()
            let chip = app.buttons["Remove Slab filter"]
            XCTAssertTrue(chip.waitForExistence(timeout: 8))
            XCTAssertTrue(app.buttons["route-link-dernier-jeu"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["route-link-marie-rose"].exists)
            XCTAssertTrue(app.staticTexts["2 of 4 routes"].exists)
            capture("\(appearance)-area-with-filter")
            app.buttons["route-filter-button"].tap()
            XCTAssertTrue(clear.waitForExistence(timeout: 5))
            XCTAssertTrue(clear.isEnabled)
            clear.tap()
            XCTAssertFalse(clear.isEnabled)
            filterBack.tap()
            XCTAssertTrue(chip.waitForExistence(timeout: 5), "Back must discard uncommitted changes.")
            chip.tap()
            XCTAssertTrue(chip.waitForNonExistence(timeout: 8))

            XCTAssertEqual(app.buttons["area-detail-grabber"].value as? String, "Expanded")
            app.buttons["route-link-marie-rose"].tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 8))
            XCTAssertEqual(app.staticTexts["route-detail-name"].label, "La Marie-Rose")
            let back = app.buttons["area-route-back"]
            assertRouteHeader(in: app, origin: "area")
            XCTAssertTrue(app.buttons["route-filter-button"].waitForNonExistence(timeout: 3))
            capture("\(appearance)-route-from-area")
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

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
