import XCTest

@MainActor
final class LibraryCardTests: XCTestCase {
    func testEmptyLibraryOpensFromProfileChangeEmailAndSearch() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-empty-library", "-ui-test-profile-photo"])
        for source in ["profile", "change-email", "search"] {
            let from = app.buttons[source == "search" ? "map-search-button" : "map-profile-button"]
            waitForStablePosition(of: from)
            from.tap()
            if source == "change-email" {
                app.buttons["profile-account"].tap()
                app.buttons["profile-change-email"].tap()
                XCTAssertTrue(app.textFields["change-email-address"].waitForExistence(timeout: 4))
            }
            let library = app.buttons["map-library-button"]
            waitForStablePosition(of: library)
            library.tap()
            XCTAssertTrue(app.staticTexts["No Saved Routes"].waitForExistence(timeout: 4))
            let picker = app.segmentedControls.firstMatch
            waitForStablePosition(of: picker)
            let frame = picker.frame
            for tab in ["Ticked", "Saved"] {
                picker.buttons[tab].tap()
                XCTAssertTrue(picker.buttons[tab].isSelected)
                XCTAssertEqual(picker.frame, frame)
                XCTAssertTrue(app.staticTexts["No \(tab) Routes"].waitForExistence(timeout: 4))
            }
            app.buttons["library-close"].tap()
        }
    }

    func testEmptyLibraryStaysCenteredWhenResizingBothSections() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-empty-library"])
        app.buttons["map-library-button"].tap()
        let grabber = app.buttons["library-grabber"]
        let picker = app.segmentedControls.firstMatch
        waitForStablePosition(of: grabber)

        for section in ["Saved", "Ticked"] {
            let tab = picker.buttons[section]
            if !tab.isSelected { tab.tap() }
            let message = app.staticTexts["No \(section) Routes"]
            XCTAssertTrue(message.waitForExistence(timeout: 5))
            let halfCenter = message.frame.midY
            let halfTop = grabber.frame.minY
            XCTAssertEqual(message.frame.midX, app.frame.midX, accuracy: 2)

            grabber.swipeUp()
            waitForStablePosition(of: grabber)
            XCTAssertEqual(grabber.value as? String, "Expanded")
            XCTAssertEqual(message.frame.midY, halfCenter + (grabber.frame.minY - halfTop) / 2, accuracy: 2)
            XCTAssertEqual(message.frame.midX, app.frame.midX, accuracy: 2)

            grabber.swipeDown()
            waitForStablePosition(of: grabber)
            XCTAssertEqual(grabber.value as? String, "Collapsed")
            XCTAssertEqual(message.frame.midY, halfCenter, accuracy: 2)
            XCTAssertTrue(tab.isSelected)
        }
    }

    func testPickerReturnsOnSmallReverseScrollAwayFromTop() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-library"])
        app.buttons["map-library-button"].tap()
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let grabber = app.buttons["library-grabber"]
        waitForStablePosition(of: grabber)
        grabber.swipeUp()
        let title = app.staticTexts["library-title"]
        waitForStablePosition(of: title)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        let original = title.frame
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(picker.buttons["Saved"].isSelected)
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7))
        func drag(_ points: CGFloat) {
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: points)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        // The picker must follow even a drag too short to center the title.
        let pickerTop = picker.frame.minY
        let initialGap = pickerTop - original.maxY
        let tinyStart = list.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.65))
        tinyStart.press(forDuration: 0.1, thenDragTo: tinyStart.withOffset(CGVector(dx: 0, dy: -17)),
                        withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.4)
        XCTAssertLessThan(title.frame.minY, original.minY)
        XCTAssertEqual(picker.frame.minY - title.frame.maxY, initialGap, accuracy: 1)
        drag(-34)
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertLessThan(title.frame.height, original.height)
        drag(-276)
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        XCTAssertLessThan(title.frame.height, original.height)
        let centered = title.frame
        XCTAssertEqual(centered.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(title.frame.midY, original.midY, accuracy: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Scrolled Library"
        shot.lifetime = .keepAlways
        add(shot)
        let close = app.buttons["library-close"]
        XCTAssertTrue(close.exists)
        let row = app.buttons["library-route-saved-6"]
        XCTAssertTrue(row.isHittable)
        let before = row.frame
        drag(38)
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
        XCTAssertTrue(picker.buttons["Saved"].isSelected)
        XCTAssertEqual(picker.frame.minY, pickerTop, accuracy: 1)
        XCTAssertEqual(row.frame.minY - before.minY, 38, accuracy: 10)
        XCTAssertEqual(title.frame, centered)
        let first = app.buttons["library-route-marie-rose"]
        XCTAssertFalse(first.exists && first.isHittable)
        drag(-80)
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        list.swipeDown()
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
        XCTAssertEqual(title.frame, original)
        picker.buttons["Ticked"].tap()
        XCTAssertTrue(first.isHittable)
        picker.buttons["Saved"].tap()
        list.swipeUp()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["map-library-button"].isHittable)
    }

    func testPullingLibraryWithPickerAboveScrolledRows() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-library"])
        app.buttons["map-library-button"].tap()
        let handle = app.buttons["library-grabber"]
        waitForStablePosition(of: handle)
        handle.tap()
        let title = app.staticTexts["library-title"]
        waitForStablePosition(of: title)
        let picker = app.segmentedControls.firstMatch
        let list = app.collectionViews.firstMatch
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.68))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -318)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(picker.waitForNonExistence(timeout: 3))
        let row = app.buttons["library-route-saved-6"]
        assertCompactHeaderReturnsAfterShortPull(title, row: row, in: app)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 38)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
        XCTAssertTrue(row.isHittable)
        let position = row.frame
        let bar = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        bar.press(forDuration: 0.1, thenDragTo: bar.withOffset(CGVector(dx: 0, dy: 32)),
                  withVelocity: .slow, thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(row.frame.minY, position.minY, accuracy: 1)
        XCTAssertTrue(picker.isHittable)
        bar.press(forDuration: 0.1, thenDragTo: bar.withOffset(CGVector(dx: 0, dy: 245)),
                  withVelocity: XCUIGestureVelocity(rawValue: 115), thenHoldForDuration: 0.6)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertTrue(app.buttons["library-route-marie-rose"].isHittable)
        XCTAssertTrue(picker.buttons["Saved"].isSelected)
    }

    func testRemovingLastTickKeepsDetailOpenUntilBack() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-library-button"].tap()
        let entry = app.buttons["library-route-marie-rose"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertFalse(entry.label.contains("Saved"))
        XCTAssertFalse(entry.label.contains("Ticked"))

        let picker = app.segmentedControls.firstMatch
        XCTAssertGreaterThanOrEqual(entry.frame.minY - picker.frame.maxY, 12)
        picker.buttons["Ticked"].tap()
        entry.tap()

        let tick = app.buttons["route-tick-button"]
        XCTAssertTrue(tick.waitForExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Selected")
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
        app.buttons["library-route-back"].tap()
        XCTAssertTrue(app.staticTexts["No Ticked Routes"].waitForExistence(timeout: 5))
        picker.buttons["Saved"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        app.buttons["library-close"].tap()

        _ = openCuvierFromSearch(in: app)
        let areaRow = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(areaRow.label.contains("Saved"))
        XCTAssertFalse(areaRow.label.contains("Ticked"))
        areaRow.tap()
        let save = app.buttons["route-save-button"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertEqual(save.value as? String, "Not selected")
        app.buttons["area-route-close"].tap()

        app.buttons["map-library-button"].tap()
        XCTAssertTrue(app.buttons["library-route-scampi-fritti"].waitForExistence(timeout: 5))
        XCTAssertFalse(entry.exists)
    }
}
