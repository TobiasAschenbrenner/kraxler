import XCTest

@MainActor
final class DownloadedAreaPanelTests: XCTestCase {
    func testSettingsShortcutFromDownloadedAreaAndRoute() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-profile-photo"])
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        XCTAssertTrue(app.buttons["offline-download-menu"].waitForExistence(timeout: 10))
        app.buttons["area-detail-close"].tap()
        let avatar = app.buttons["map-profile-button"]
        let original = avatar.frame
        let handle = openExpandedProfile(in: app)
        let downloads = app.buttons["profile-downloads"]
        let open = app.buttons["open-download-cuvier"]
        let route = app.buttons["route-link-marie-rose"]
        let account = app.buttons["profile-account"]

        for openRoute in [false, true] {
            XCTAssertTrue(downloads.waitForExistence(timeout: 5))
            downloads.tap()
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            handle.tap()
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, "Collapsed")
            XCTAssertFalse(avatar.exists)
            open.tap()
            XCTAssertTrue(route.waitForExistence(timeout: 5))
            if openRoute {
                route.tap()
                XCTAssertTrue(app.buttons["area-route-back"].waitForExistence(timeout: 5))
            }
            XCTAssertTrue(avatar.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(avatar.frame, original)
            captureCard(openRoute ? "Profile shortcut above route" : "Profile shortcut above area")
            avatar.tap()
            XCTAssertTrue(account.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertFalse(avatar.exists)
            XCTAssertFalse(app.buttons["downloads-back"].exists)
            XCTAssertEqual(handle.value as? String, "Collapsed")
            if !openRoute {
                handle.tap()
                waitForStablePosition(of: handle)
            }
        }
    }

    func testDownloadedAreaKeepsCenteredSummaryWhileScrolling() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-long-area"])
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        XCTAssertTrue(app.buttons["offline-download-menu"].waitForExistence(timeout: 10))
        app.buttons["area-detail-close"].tap()
        let handle = openExpandedProfile(in: app)
        app.buttons["profile-downloads"].tap()
        let downloads = app.staticTexts["downloaded-areas-screen"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        let titleHeight = downloads.frame.height
        app.buttons["open-download-cuvier"].tap()
        let back = app.buttons["area-downloads-back"]
        let close = app.buttons["area-detail-close"]
        let title = app.staticTexts["area-detail-name"]
        let count = app.staticTexts["22 routes"]
        XCTAssertTrue(count.waitForExistence(timeout: 6))
        waitForStablePosition(of: back)
        XCTAssertEqual(handle.value as? String, "Expanded")
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertTrue(app.buttons["map-profile-button"].isHittable)
        slowlyExpandArea(in: app, handle: handle)
        let nameFrame = title.frame
        XCTAssertEqual(nameFrame.height, titleHeight, accuracy: 1)
        let details = [count, app.staticTexts["6A–6C+"], app.staticTexts["Mostly bouldering"]]
        let frames = details.map { $0.frame }
        let detailsFrame = frames.reduce(CGRect.null) { $0.union($1) }
        // On wider phones the row also has a leading icon outside the text frames.
        XCTAssertEqual(detailsFrame.midX, app.frame.midX, accuracy: 12)
        XCTAssertLessThan(detailsFrame.maxX, close.frame.minX)
        XCTAssertEqual(nameFrame.midX, app.frame.midX, accuracy: 1)
        XCTAssertGreaterThanOrEqual(detailsFrame.minY, nameFrame.maxY - 1)
        XCTAssertGreaterThan(detailsFrame.minX, back.frame.maxX)
        XCTAssertLessThanOrEqual(detailsFrame.maxY, close.frame.maxY + 1)
        captureCard("Downloaded area at rest")
        let first = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(first.isHittable)
        let gap = first.frame.minY - close.frame.maxY
        XCTAssertGreaterThanOrEqual(gap, 16)
        XCTAssertLessThan(gap, 36)
        first.swipeUp()
        XCTAssertFalse(first.exists && first.isHittable)
        XCTAssertEqual(title.frame, nameFrame)
        XCTAssertEqual(details.map { $0.frame }, frames)
        captureCard("Downloaded area scrolled")

        let summary = count.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        summary.press(forDuration: 0.1, thenDragTo: summary.withOffset(CGVector(dx: 0, dy: 200)),
                      withVelocity: .slow, thenHoldForDuration: 0.2)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertTrue(first.isHittable)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(first.frame.minY - close.frame.maxY, gap, accuracy: 2)
        XCTAssertGreaterThan(count.frame.minX, back.frame.maxX)
        XCTAssertLessThanOrEqual(count.frame.maxY, close.frame.maxY + 1)
        captureCard("Downloaded area collapsed")
        back.tap()
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
    }

    func testSwipeRemovalLeavesTheOtherDownloadsInPlace() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: [
            "-ui-test-offline-count", "3", "-ui-test-slow-map-removal"
        ])
        let handle = openExpandedProfile(in: app)
        app.buttons["profile-downloads"].tap()
        let first = app.buttons["open-download-sample-1"]
        waitForStablePosition(of: first)
        let initialPosition = first.frame

        func remove(_ number: Int) {
            let row = app.otherElements["downloaded-area-sample-\(number)"].firstMatch
            let trash = app.buttons["remove-download-sample-\(number)"]
            row.swipeLeft()
            XCTAssertTrue(trash.waitForExistence(timeout: 3))
            trash.tap()
            XCTAssertTrue(trash.waitForNonExistence(timeout: 2))
            XCTAssertTrue(row.waitForNonExistence(timeout: 2))
            XCTAssertFalse(app.activityIndicators.firstMatch.exists)
            XCTAssertFalse(app.buttons["undo-download-removal"].exists)
        }

        remove(3)
        XCTAssertEqual(first.frame, initialPosition)
        handle.tap()
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        let top = first.frame.minY
        remove(1)
        let remaining = app.buttons["open-download-sample-2"]
        XCTAssertTrue(remaining.isHittable)
        XCTAssertEqual(remaining.frame.minY, top, accuracy: 1)
    }

    func testRemoveFromDownloadsMenuKeepsOtherAreasWithoutUndo() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: [
            "-ui-test-offline-count", "2", "-ui-test-slow-map-removal"
        ])
        openExpandedProfile(in: app)
        app.buttons["profile-downloads"].tap()

        let menu = app.buttons["download-actions-sample-1"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["Remove"].tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.otherElements["downloaded-area-sample-1"].exists)
        XCTAssertFalse(app.activityIndicators.firstMatch.exists)
        XCTAssertFalse(app.buttons["undo-download-removal"].exists)
        XCTAssertTrue(app.buttons["open-download-sample-2"].isHittable)
        app.buttons["downloads-back"].tap()
        let downloads = app.buttons["profile-downloads"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("1"))
    }

    func testManagingAnAreaFromProfileUpdatesBothCards() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        XCTAssertTrue(app.buttons["offline-download-menu"].waitForExistence(timeout: 10))
        app.buttons["area-detail-close"].tap()
        let handle = openExpandedProfile(in: app)

        let downloads = app.buttons["profile-downloads"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("1"))
        let mobile = app.switches["profile-mobile-downloads"]
        XCTAssertTrue(mobile.exists)
        XCTAssertGreaterThan(mobile.frame.midY, downloads.frame.midY)
        let account = app.buttons["profile-account"]
        XCTAssertTrue(account.isHittable)
        XCTAssertEqual(account.frame.midX, app.frame.midX, accuracy: 2)
        downloads.tap()
        let menu = app.buttons["download-actions-cuvier"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["profile-close"].exists)
        assertCardButton(app.buttons["downloads-back"])
        let summary = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '4 routes · Updated '"))
        XCTAssertTrue(summary.firstMatch.exists)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Populated downloads"
        attachment.lifetime = .keepAlways
        add(attachment)

        let open = app.buttons["open-download-cuvier"]
        let back = app.buttons["area-downloads-back"]
        open.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 5))
        assertCardButton(back)
        let areaMenu = app.buttons["offline-download-menu"]
        XCTAssertTrue(areaMenu.waitForExistence(timeout: 4))
        app.buttons["route-link-marie-rose"].tap()
        let routeBack = app.buttons["area-route-back"]
        XCTAssertTrue(routeBack.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertTrue(areaMenu.waitForNonExistence(timeout: 3))
        routeBack.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(areaMenu.waitForExistence(timeout: 3))
        back.tap()
        XCTAssertTrue(areaMenu.waitForNonExistence(timeout: 3))
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["profile-grabber"].value as? String, "Expanded")

        menu.tap()
        XCTAssertTrue(app.buttons["Update"].waitForExistence(timeout: 5))
        captureCard("Downloads menu")
        app.buttons["Update"].tap()
        let progress = app.descendants(matching: .any)["download-progress-cuvier"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        handle.tap()
        XCTAssertEqual(handle.value as? String, "Collapsed")
        open.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        handle.swipeUp()
        waitForStablePosition(of: back)
        XCTAssertEqual(handle.value as? String, "Expanded")
        back.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Expanded")
        handle.tap()
        waitForStablePosition(of: handle)
        let row = app.otherElements["downloaded-area-cuvier"].firstMatch
        row.swipeLeft()
        let trash = app.buttons["remove-download-cuvier"]
        XCTAssertTrue(trash.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(trash.label, "Remove Download")
        let swipe = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        swipe.name = "Swipe to remove download"
        swipe.lifetime = .keepAlways
        add(swipe)
        trash.tap()
        XCTAssertTrue(app.staticTexts["No Downloads"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["undo-download-removal"].exists)
        app.buttons["downloads-back"].tap()
        XCTAssertTrue(app.buttons["profile-close"].waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        // The Downloads row is below the fold on a mini at half height.
        handle.tap()
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("0"))
        app.buttons["profile-close"].tap()
        XCTAssertTrue(handle.waitForNonExistence(timeout: 5))
        _ = openCuvierFromSearch(in: app)
        XCTAssertTrue(app.buttons["offline-download-button"].waitForExistence(timeout: 5))
    }
}
