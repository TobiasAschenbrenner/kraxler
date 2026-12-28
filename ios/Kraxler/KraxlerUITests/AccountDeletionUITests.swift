import XCTest

@MainActor
final class AccountDeletionUITests: XCTestCase {
    private func openConfirmation(_ app: XCUIApplication, captureProfile: Bool = false) {
        openExpandedProfile(in: app)
        app.buttons["profile-account"].tap()
        let button = app.buttons["profile-delete-account"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        if !button.isHittable { app.collectionViews.firstMatch.swipeUp() }
        if captureProfile { snapshot("Account", app) }
        button.tap()
        XCTAssertTrue(app.buttons["delete-confirm"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Delete account?"].exists)
        XCTAssertTrue(app.staticTexts["This permanently deletes your profile, photo, saved routes and ticks."].exists)
        XCTAssertFalse(app.secureTextFields["delete-password"].exists)
        XCTAssertFalse(app.staticTexts["Shared on this iPhone"].exists)
        for id in ["profile-edit", "account-close", "Back"] {
            let action = app.buttons[id]
            XCTAssertFalse(action.exists && action.isHittable, id)
        }
        XCTAssertTrue(app.buttons["delete-confirm"].isEnabled)
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCancelKeepsProfileThenConfirmDeletesAndSignsOutWithoutPassword() {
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
        XCTAssertTrue(app.buttons["profile-edit"].waitForExistence(timeout: 4))
        app.buttons["profile-delete-account"].tap()
        XCTAssertFalse(choice.isSelected)
        app.buttons["delete-confirm"].tap()
        XCTAssertTrue(app.buttons["authentication-sign-in"].waitForExistence(timeout: 6))
        let success = app.staticTexts["deletion-success"]
        XCTAssertTrue(success.waitForExistence(timeout: 3))
        XCTAssertEqual(success.label, "Your account has been deleted.")
        let signIn = app.buttons["authentication-sign-in"]
        let originalY = signIn.frame.midY
        snapshot("Welcome after deletion", app)
        XCTAssertTrue(success.waitForNonExistence(timeout: 6))
        XCTAssertEqual(signIn.frame.midY, originalY, accuracy: 1)
        XCTAssertFalse(app.secureTextFields["delete-password"].exists)
        XCTAssertFalse(app.buttons["map-profile-button"].exists)
    }

    func testExpiredSessionOffersSignInWithoutDeletingOrRequestingPassword() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-expired-deletion"])
        openConfirmation(app)
        app.buttons["delete-confirm"].tap()
        let failure = app.staticTexts["deletion-unconfirmed"]
        XCTAssertTrue(failure.waitForExistence(timeout: 4))
        XCTAssertFalse(app.staticTexts["deletion-success"].exists)
        XCTAssertFalse(app.buttons["delete-confirm"].exists)
        XCTAssertFalse(app.buttons["map-profile-button"].exists)
        let signIn = app.buttons["authentication-sign-in"]
        XCTAssertTrue(signIn.isEnabled)
        snapshot("Welcome after failed deletion", app)
        XCTAssertTrue(failure.waitForNonExistence(timeout: 6))
        signIn.tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 4))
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
        outside.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["profile-edit"].waitForExistence(timeout: 4))
    }

    func testOneOfflineArea() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-offline-count", "1"])
        openConfirmation(app)
        XCTAssertEqual(app.buttons["delete-downloads"].label, "Also remove 1 offline area")
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-edit"].waitForExistence(timeout: 4))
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
            XCTAssertTrue(app.staticTexts["deletion-success"].waitForExistence(timeout: 4))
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
        let confirm = app.buttons["delete-confirm"]
        confirm.tap()
        XCTAssertTrue(app.staticTexts["deletion-success"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["authentication-sign-in"].isEnabled)
        XCTAssertFalse(app.staticTexts["deletion-unconfirmed"].exists)
        XCTAssertFalse(confirm.exists)
    }

    func testAppleDisconnectFailureStillDeletesWithoutBlockingTheWelcomeScreen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-apple-revoke-failure", "-ui-test-slow-deletion"]
        app.launch()
        app.buttons["authentication-apple"].tap()
        XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 8))
        openConfirmation(app)
        app.buttons["delete-confirm"].tap()
        let login = app.buttons["authentication-sign-in"]
        XCTAssertTrue(login.waitForExistence(timeout: 5))
        XCTAssertFalse(login.isEnabled)
        XCTAssertFalse(app.buttons["delete-confirm"].exists)
        XCTAssertFalse(app.buttons["map-profile-button"].exists)
        XCTAssertTrue(login.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue(app.staticTexts["apple-disconnect-help"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["deletion-success"].exists)
        snapshot("Apple disconnect fallback", app)
    }
}
