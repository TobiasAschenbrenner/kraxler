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
            assertCollapsedCardInsets(panel, in: app)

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
            captureCard("\(appearance)-approved-area-card")

            app.staticTexts["area-detail-name"].swipeUp()
            waitForStablePosition(of: handle)
            XCTAssertLessThan(handle.frame.minY, collapsedTop - 100)
            XCTAssertEqual(handle.value as? String, "Expanded")
            XCTAssertEqual(filter.frame, filterPosition)
            XCTAssertEqual(download.frame, downloadPosition)
            captureCard("\(appearance)-approved-area-expanded")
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
            // The camera now centers a selected pin above the card. Tap empty map to its left.
            waitForStablePosition(of: handle)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.28)).tap()
            XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["map-search-button"].isHittable)
            app.terminate()
        }
    }

    @MainActor
    func testPinnedSummaryInterceptsTouchesAndPullsDownScrolledArea() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        let title = app.staticTexts["area-detail-name"]
        let originalHeight = title.frame.height
        let first = app.buttons["route-link-marie-rose"]
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -182)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        waitForStablePosition(of: title)
        XCTAssertLessThan(title.frame.height, originalHeight)
        let summary = app.staticTexts["22 routes"]
        let bar = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        bar.tap()
        summary.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.buttons["area-route-back"].exists)
        let row = app.buttons["route-link-scampi-fritti"]
        assertCompactHeaderReturnsAfterShortPull(title, row: row, in: app)
        let before = row.frame
        bar.press(forDuration: 0.1, thenDragTo: bar.withOffset(CGVector(dx: 0, dy: -48)),
                  withVelocity: .slow, thenHoldForDuration: 0.25)
        XCTAssertEqual(row.frame.minY, before.minY, accuracy: 1)
        let margin = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 26, dy: title.frame.midY))
        margin.press(forDuration: 0.1, thenDragTo: margin.withOffset(CGVector(dx: 0, dy: 210)),
                     withVelocity: .slow, thenHoldForDuration: 0.2)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(title.frame.height, originalHeight, accuracy: 1)
        first.tap()
        XCTAssertTrue(app.buttons["area-route-back"].waitForExistence(timeout: 4))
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
        captureCard("Compact area name above scrolled routes")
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
        captureCard("Area title lifting before the handoff")
        XCTAssertEqual(first.frame.minY - count.frame.maxY, originalGap, accuracy: 1)
        XCTAssertGreaterThanOrEqual(count.frame.minY, originalClose.maxY)
        XCTAssertEqual(count.frame.minY - name.frame.minY, originalCount.minY - originalTitle.minY, accuracy: 1)
        XCTAssertLessThan(name.frame.minY, originalTitle.minY)
        XCTAssertEqual(name.frame.height, originalTitle.height, accuracy: 1)
        XCTAssertEqual(close.frame, originalClose)
        dragUp(42)
        captureCard("Area title just after the handoff")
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
        app.buttons["map-search-grabber"].tap()
        waitForStablePosition(of: result)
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
            captureCard("Wrapped title while its extra line scrolls away")
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -34)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.4)
            XCTAssertLessThan(title.frame.height, expandedHeight)
            let close = app.buttons["area-detail-close"]
            XCTAssertLessThanOrEqual(first.frame.minY - close.frame.maxY, 48)
            captureCard("First route beneath the newly centered title")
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
            captureCard("Wrapped title after a short drag \(pass)")
            list.swipeUp()
            XCTAssertLessThan(title.frame.height, expandedHeight)
            XCTAssertTrue(count.exists)
            XCTAssertGreaterThanOrEqual(count.frame.minY, title.frame.maxY - 1)
            XCTAssertLessThanOrEqual(count.frame.maxY, app.buttons["area-detail-close"].frame.maxY + 1)
            XCTAssertTrue(end.isHittable)
            captureCard("Wrapped title at bottom \(pass)")
            list.swipeDown()
            XCTAssertTrue(first.isHittable)
            XCTAssertEqual(title.frame.height, expandedHeight, accuracy: 1)
            XCTAssertEqual(grabber.value as? String, "Expanded")
        }
        app.buttons["area-detail-close"].tap()
        XCTAssertTrue(count.waitForNonExistence(timeout: 3))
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
            captureCard("Long area name in \(height) route")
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
    func testDownloadProgressUpdateAndRemovalFromAreaPill() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-slow-map-removal"])
        _ = openCuvierFromSearch(in: app)
        let download = app.buttons["offline-download-button"]
        let menu = app.buttons["offline-download-menu"]
        let ring = app.descendants(matching: .any)["offline-download-progress"].firstMatch
        download.tap()
        XCTAssertTrue(ring.waitForExistence(timeout: 4))
        captureCard("Area downloading")
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertEqual(menu.value as? String, "Available offline")
        XCTAssertFalse(app.staticTexts["Available offline"].exists)
        captureCard("Area downloaded")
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
        XCTAssertTrue(app.buttons["Update Download"].waitForExistence(timeout: 5))
        let actions = app.buttons["Update Download"].frame.union(app.buttons["Remove Download"].frame)
        XCTAssertTrue(actions.intersects(cloudFrame))
        XCTAssertLessThan(actions.midY, cloudFrame.midY)
        XCTAssertTrue(app.frame.contains(actions))
        captureCard("Area menu")
        app.buttons["Update Download"].tap()
        XCTAssertTrue(ring.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Remove Download"].tap()
        XCTAssertTrue(download.waitForExistence(timeout: 3))
        XCTAssertFalse(menu.exists)
        XCTAssertFalse(ring.exists)
        XCTAssertFalse(download.isEnabled)
        XCTAssertTrue(download.wait(for: \.isEnabled, toEqual: true, timeout: 7))
    }
}
