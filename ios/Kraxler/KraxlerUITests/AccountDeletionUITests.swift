import XCTest

@MainActor
final class AccountDeletionUITests: XCTestCase {
    private func openConfirmation(_ app: XCUIApplication, needsPassword: Bool = true) {
        openExpandedProfile(in: app)
        app.buttons["profile-edit"].tap()
        let button = app.buttons["profile-delete-account"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        if !button.isHittable { app.collectionViews.firstMatch.swipeUp() }
        button.tap()
        XCTAssertTrue(app.buttons["delete-confirm"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.secureTextFields["delete-password"].exists, needsPassword)
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCancelKeepsProfileAndDefaultPreservesDownloads() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        openConfirmation(app)
        XCTAssertFalse(app.buttons["delete-confirm"].isEnabled)
        XCTAssertEqual(app.switches["delete-downloads"].firstMatch.value as? String, "0")
        snapshot("Delete account dark", app)
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
        app.buttons["profile-delete-account"].tap()
        let password = app.secureTextFields["delete-password"]
        password.tap()
        password.typeText("wrong\n")
        app.buttons["delete-confirm"].tap()
        XCTAssertTrue(app.staticTexts["Incorrect password."].waitForExistence(timeout: 4))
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
            openConfirmation(app, needsPassword: false)
            snapshot("Delete account " + provider, app)
            app.buttons["delete-confirm"].tap()
            XCTAssertTrue(app.buttons["authentication-sign-in"].waitForExistence(timeout: 6))
            app.terminate()
        }
    }

    func testRetryAfterInterruptionReturnsToSignIn() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-fail-deletion-once"])
        openConfirmation(app)
        let toggle = app.switches["delete-downloads"].firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        snapshot("Delete account light", app)
        let password = app.secureTextFields["delete-password"]
        password.tap()
        password.typeText("example passphrase\n")
        let confirm = app.buttons["delete-confirm"]
        confirm.tap()
        XCTAssertTrue(app.staticTexts["delete-error"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["authentication-sign-in"].exists)
        snapshot("Deletion retry", app)
        confirm.tap()
        XCTAssertTrue(app.buttons["authentication-sign-in"].waitForExistence(timeout: 6))
    }
}
