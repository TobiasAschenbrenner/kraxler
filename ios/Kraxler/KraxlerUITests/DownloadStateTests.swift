import XCTest

@MainActor
final class DownloadStateTests: XCTestCase {
    func testMobilePolicyStaysInAreaHeaderAndDoesNotQueue() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-cellular"])
        openProfile(app)
        let toggle = app.switches["profile-mobile-downloads"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["profile-close"].tap()
        _ = openCuvierFromSearch(in: app)
        checkWarning("Please enable mobile downloads", in: app)
        app.buttons["area-detail-close"].tap()
        openProfile(app)
        app.buttons["profile-downloads"].tap()
        XCTAssertTrue(app.staticTexts["No downloads"].waitForExistence(timeout: 5))
    }

    func testStorageWarningDoesNotMoveRoutesAndLeavesRetryInDownloads() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-storage-full"])
        _ = openCuvierFromSearch(in: app)
        checkWarning("Not enough storage", in: app)
        app.buttons["area-detail-close"].tap()
        openProfile(app)
        app.buttons["profile-downloads"].tap()
        XCTAssertTrue(app.buttons["download-retry-cuvier"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["open-download-cuvier"].isEnabled)
    }

    func testFailedDownloadRemainsVisibleInCompactAreaHeader() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-long-area", "-ui-test-download-failed"])
        _ = openCuvierFromSearch(in: app)
        let handle = app.buttons["area-detail-grabber"]
        handle.tap()
        waitForStablePosition(of: handle)
        let list = app.collectionViews.firstMatch
        list.swipeUp()
        let heading = app.staticTexts["area-routes-heading"]
        XCTAssertTrue(heading.waitForNonExistence(timeout: 4))
        let title = app.staticTexts["area-detail-name"]
        let close = app.buttons["area-detail-close"]
        let original = close.frame
        let count = app.staticTexts["22 routes"]
        XCTAssertTrue(count.exists)
        let summaryFrame = count.frame
        let cloud = app.buttons["offline-download-button"]
        cloud.tap()
        let warning = app.staticTexts["offline-download-error"]
        XCTAssertTrue(warning.waitForExistence(timeout: 3))
        XCTAssertEqual(warning.label, "Download failed")
        XCTAssertGreaterThanOrEqual(warning.frame.minY, title.frame.maxY)
        XCTAssertEqual(warning.frame.midY, summaryFrame.midY, accuracy: 2)
        XCTAssertEqual(close.frame, original)
        XCTAssertFalse(heading.exists)
        XCTAssertTrue(cloud.exists)
        XCTAssertTrue(warning.waitForNonExistence(timeout: 6))
        XCTAssertEqual(count.frame, summaryFrame)
        XCTAssertEqual(close.frame, original)
    }

    func testPauseResumeAndSwipeCancellation() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-slow-map"])
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        let ring = app.buttons["offline-download-progress"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5))
        ring.tap()
        XCTAssertTrue(app.buttons["offline-download-resume"].waitForExistence(timeout: 5))
        app.buttons["area-detail-close"].tap()
        openProfile(app)
        app.buttons["profile-downloads"].tap()
        let resume = app.buttons["download-resume-cuvier"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        let progress = app.buttons["download-progress-cuvier"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        progress.tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        app.otherElements["downloaded-area-cuvier"].firstMatch.swipeLeft()
        app.buttons["remove-download-cuvier"].tap()
        XCTAssertTrue(app.staticTexts["No downloads"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["undo-download-removal"].exists)
    }

    private func openProfile(_ app: XCUIApplication) {
        app.buttons["map-profile-button"].tap()
        let handle = app.buttons["profile-grabber"]
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        handle.tap()
    }

    private func checkWarning(_ text: String, in app: XCUIApplication) {
        let first = app.buttons["route-link-marie-rose"]
        let y = first.frame.minY
        let cloud = app.buttons["offline-download-button"]
        cloud.tap()
        let warning = app.staticTexts["offline-download-error"]
        XCTAssertTrue(warning.waitForExistence(timeout: 3))
        XCTAssertEqual(warning.label, text)
        XCTAssertTrue(cloud.exists)
        XCTAssertEqual(first.frame.minY, y, accuracy: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = text
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(warning.waitForNonExistence(timeout: 6))
        XCTAssertEqual(first.frame.minY, y, accuracy: 1)
    }
}
