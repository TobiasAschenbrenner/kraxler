import XCTest

@MainActor
final class ProfileCardTests: XCTestCase {
    func testAppearanceAndVersionRemainAccessibleInExpandedProfile() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated", "-ui-test-capture"]
        app.launch()
        let profile = app.buttons["map-profile-button"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        app.buttons["profile-grabber"].tap()
        let version = app.descendants(matching: .any)["profile-version"].firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        XCTAssertTrue(version.isHittable)

        let picker = app.segmentedControls.firstMatch
        let choices = ["System", "Light", "Dark"].map { picker.buttons[$0] }
        let original = try XCTUnwrap(choices.first(where: { $0.isSelected }))
        defer { original.tap() }
        for choice in choices {
            choice.tap()
            XCTAssertTrue(choice.isSelected)
        }
    }

    func testManagingAnAreaFromProfileUpdatesBothCards() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        XCTAssertTrue(app.buttons["offline-download-menu"].waitForExistence(timeout: 10))
        app.buttons["area-detail-close"].tap()
        app.buttons["map-profile-button"].tap()

        let downloads = app.buttons["profile-downloads"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("1"))
        assertCardButton(app.buttons["profile-edit"])
        let name = app.staticTexts["profile-name"]
        XCTAssertEqual(name.frame.midX, app.frame.midX, accuracy: 2)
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

        menu.tap()
        app.buttons["Update"].tap()
        let progress = app.descendants(matching: .any)["download-progress-cuvier"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No downloads"].waitForExistence(timeout: 5))
        app.buttons["downloads-back"].tap()
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("0"))
        app.buttons["profile-close"].tap()
        _ = openCuvierFromSearch(in: app)
        XCTAssertTrue(app.buttons["offline-download-button"].waitForExistence(timeout: 5))
    }
}
