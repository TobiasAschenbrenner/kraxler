import XCTest

@MainActor
final class AccountDeletionUITests: XCTestCase {
    private func openConfirmation(_ app: XCUIApplication, captureProfile: Bool = false) {
        openExpandedProfile(in: app)
        app.buttons["profile-edit"].tap()
        let button = app.buttons["profile-delete-account"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        if !button.isHittable { app.collectionViews.firstMatch.swipeUp() }
        if captureProfile { snapshot("Edit profile account", app) }
        button.tap()
        XCTAssertTrue(app.buttons["delete-confirm"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Delete account?"].exists)
        XCTAssertTrue(app.staticTexts["This permanently deletes your profile, photo, saved routes and ticks."].exists)
        XCTAssertFalse(app.secureTextFields["delete-password"].exists)
        XCTAssertFalse(app.staticTexts["Shared on this iPhone"].exists)
        let save = app.buttons["profile-save"]
        XCTAssertFalse(save.exists && save.isHittable)
        XCTAssertTrue(app.buttons["delete-confirm"].isEnabled)
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCancelKeepsProfileAndDefaultPreservesDownloads() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-offline-count", "7"])
        openConfirmation(app, captureProfile: true)
        let choice = app.buttons["delete-downloads"]
        XCTAssertEqual(choice.label, "Also remove 7 offline areas")
        XCTAssertFalse(choice.isSelected)
        snapshot("Delete account dark", app)
        choice.tap()
        XCTAssertTrue(choice.isSelected)
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
        app.buttons["profile-delete-account"].tap()
        XCTAssertFalse(choice.isSelected)
        app.buttons["delete-confirm"].tap()
        let password = app.secureTextFields["delete-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["delete-confirm"].isEnabled)
        snapshot("Confirm password", app)
        password.tap()
        password.typeText("wrong\n")
        app.buttons["delete-confirm"].tap()
        XCTAssertTrue(app.staticTexts["Incorrect password."].waitForExistence(timeout: 4))
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
    }

    func testOutsideTapCancelsAndSelectionStaysInPlace() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-offline-count", "7"])
        openConfirmation(app)
        let confirm = app.buttons["delete-confirm"]
        let choice = app.buttons["delete-downloads"]
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.17))
        app.staticTexts["Delete account?"].tap()
        XCTAssertTrue(confirm.isHittable)
        XCTAssertEqual(confirm.frame.height, 46, accuracy: 1)
        XCTAssertEqual(app.buttons["delete-cancel"].frame.height, confirm.frame.height, accuracy: 1)
        let originalFrame = choice.frame
        for selected in [true, false, true] {
            choice.tap()
            XCTAssertEqual(choice.isSelected, selected)
            XCTAssertEqual(choice.frame, originalFrame)
        }
        outside.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 4))
        let reopen = app.buttons["profile-delete-account"]
        XCTAssertTrue(reopen.wait(for: \.isHittable, toEqual: true, timeout: 4))
        reopen.tap()
        XCTAssertTrue(choice.waitForExistence(timeout: 4))
        XCTAssertFalse(choice.isSelected)
        confirm.tap()
        XCTAssertTrue(app.secureTextFields["delete-password"].waitForExistence(timeout: 4))
        outside.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
    }

    func testOneOfflineArea() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-offline-count", "1"])
        openConfirmation(app)
        XCTAssertEqual(app.buttons["delete-downloads"].label, "Also remove 1 offline area")
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
    }

    func testSocialProvidersUseTheirOwnConfirmationWithoutPassword() {
        continueAfterFailure = false
        for provider in ["apple", "google"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-signed-out"]
            app.launch()
            app.buttons["authentication-" + provider].tap()
            XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 8))
            openConfirmation(app)
            XCTAssertFalse(app.buttons["delete-downloads"].exists)
            snapshot("Delete account " + provider, app)
            app.buttons["delete-confirm"].tap()
            XCTAssertTrue(app.buttons["authentication-sign-in"].waitForExistence(timeout: 6))
            app.terminate()
        }
    }

    func testRetryAfterInterruptionReturnsToSignIn() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-fail-deletion-once", "-ui-test-offline-count", "7"])
        openConfirmation(app)
        let toggle = app.buttons["delete-downloads"]
        toggle.tap()
        XCTAssertTrue(toggle.isSelected)
        snapshot("Delete account light", app)
        app.buttons["delete-confirm"].tap()
        let password = app.secureTextFields["delete-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 4))
        password.tap()
        password.typeText("example passphrase\n")
        let confirm = app.buttons["delete-confirm"]
        confirm.tap()
        XCTAssertTrue(app.staticTexts["delete-error"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["authentication-sign-in"].exists)
        // iOS may offer to save this test password when Edit Profile disappears.
        let decline = app.sheets["Save Password?"].buttons["Not Now"]
        if decline.waitForExistence(timeout: 3) {
            XCTAssertTrue(decline.wait(for: \.isHittable, toEqual: true, timeout: 3))
            decline.tap()
            XCTAssertTrue(decline.waitForNonExistence(timeout: 5), app.debugDescription)
        }
        // A pending deletion cannot be cancelled by tapping the backdrop.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.17)).tap()
        XCTAssertEqual(confirm.label, "Try again")
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertTrue(confirm.wait(for: \.isHittable, toEqual: true, timeout: 5), app.debugDescription)
        snapshot("Deletion retry", app)
        confirm.tap()
        XCTAssertTrue(app.buttons["authentication-sign-in"].waitForExistence(timeout: 6))
    }
}
