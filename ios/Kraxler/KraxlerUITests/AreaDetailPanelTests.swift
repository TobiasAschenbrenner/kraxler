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
            XCTAssertEqual(panel.frame.minX, app.frame.minX, accuracy: 1)
            XCTAssertEqual(panel.frame.maxX, app.frame.maxX, accuracy: 1)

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
            XCTAssertTrue(download.exists)
            XCTAssertLessThan(download.frame.maxX, close.frame.minX)
            XCTAssertEqual(filter.frame.midY, download.frame.midY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(filter.frame.minX - download.frame.maxX, 10)
            XCTAssertLessThan(panel.frame.maxY - filter.frame.maxY, 48)
            XCTAssertGreaterThanOrEqual(filter.frame.minY - close.frame.maxY, 100)
            XCTAssertTrue(app.buttons["route-link-marie-rose"].label.contains("Saved"))
            XCTAssertTrue(app.buttons["route-link-marie-rose"].label.contains("Ticked"))
            XCTAssertFalse(app.buttons["route-link-scampi-fritti"].label.contains("Ticked"))
            XCTAssertEqual(app.staticTexts["area-detail-name"].frame.minX,
                app.staticTexts["area-routes-heading"].frame.minX, accuracy: 1)
            capture("\(appearance)-approved-area-card")

            app.staticTexts["area-detail-name"].swipeUp()
            waitForStablePosition(of: handle)
            XCTAssertLessThan(handle.frame.minY, collapsedTop - 100)
            XCTAssertEqual(handle.value as? String, "Expanded")
            capture("\(appearance)-approved-area-expanded")
            app.buttons["route-link-marie-rose"].swipeDown()
            XCTAssertEqual(handle.value as? String, "Expanded")
            handle.swipeDown()
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.frame.minY, collapsedTop, accuracy: 3)
            XCTAssertEqual(handle.value as? String, "Collapsed")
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
    func testLongListCompactsOnlyTheHeaderAndKeepsLastRowReachable() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        let originalTop = handle.frame.minY
        let heading = app.staticTexts["area-routes-heading"]
        XCTAssertTrue(heading.exists)
        let list = app.collectionViews.firstMatch
        list.swipeUp()
        XCTAssertTrue(heading.waitForNonExistence(timeout: 4))
        XCTAssertEqual(handle.frame.minY, originalTop, accuracy: 2)
        XCTAssertTrue(app.staticTexts["area-detail-name"].exists)
        capture("Compact header")
        let last = app.buttons["route-link-long-18"]
        let filter = app.buttons["route-filter-button"]
        for _ in 0..<7 {
            if last.exists && last.frame.maxY < filter.frame.minY { break }
            list.swipeUp()
        }
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThan(last.frame.maxY, filter.frame.minY)
        for _ in 0..<7 {
            if heading.exists { break }
            list.swipeDown()
        }
        XCTAssertTrue(heading.waitForExistence(timeout: 4))
        XCTAssertEqual(handle.frame.minY, originalTop, accuracy: 2)
    }

    @MainActor
    func testDownloadProgressUpdateAndRemovalFromAreaPill() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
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
        menu.tap()
        app.buttons["Update download"].tap()
        XCTAssertTrue(ring.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Remove download"].tap()
        XCTAssertTrue(download.waitForExistence(timeout: 8))
        XCTAssertFalse(menu.exists)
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
        let summary = app.buttons["map-clear-filters"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        summary.tap()
        XCTAssertTrue(summary.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["map-filter-button"].value as? String, "No filters")
    }

    @MainActor
    func testFilteringAndRouteNavigationInBothAppearances() throws {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance)
            _ = openCuvierFromSearch(in: app)
            app.buttons["route-filter-button"].tap()
            XCTAssertTrue(app.staticTexts["Map & area filters"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.progressIndicators["offline-download-progress"].exists)
            let clear = app.buttons["filters-clear"]
            let filterBack = app.buttons["Back"]
            assertCardButton(filterBack)
            XCTAssertLessThan(filterBack.frame.maxX, clear.frame.minX)
            XCTAssertEqual(clear.frame.height, 48, accuracy: 1)
            XCTAssertFalse(clear.isEnabled)
            let slab = app.buttons["style-slab"]
            XCTAssertTrue(slab.waitForExistence(timeout: 5))
            let show = app.buttons["filters-apply"]
            let roof = app.buttons["style-roof"]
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

            let handle = app.buttons["area-detail-grabber"]
            handle.swipeUp()
            waitForStablePosition(of: handle)
            app.buttons["route-link-marie-rose"].tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 8))
            XCTAssertEqual(app.staticTexts["route-detail-name"].label, "La Marie-Rose")
            let back = app.buttons["area-route-back"]
            assertRouteHeader(in: app, origin: "area")
            capture("\(appearance)-route-from-area")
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
    private func launchApp(appearance: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-ui-test-capture", "-appAppearance", appearance] + extra
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openCuvierFromSearch(in app: XCUIApplication) -> CGFloat {
        app.buttons["map-search-button"].tap()
        let search = app.textFields["map-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let searchTop = app.buttons["Sheet Grabber"].firstMatch.frame.minY
        search.tap()
        search.typeText("cuvier\n")
        XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 8))
        app.buttons["search-area-cuvier"].tap()
        XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 8))
        return searchTop
    }

    @MainActor
    private func waitForStablePosition(of element: XCUIElement) {
        var previousPosition: CGFloat?
        expectation(for: NSPredicate { _, _ in
            guard element.exists else { return false }
            let position = element.frame.minY
            defer { previousPosition = position }
            guard let previousPosition else { return false }
            return abs(position - previousPosition) < 0.5
        }, evaluatedWith: element)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
