import XCTest

@MainActor
final class EmailVerificationUITests: XCTestCase {
    func testRegistrationWaitsThenOpensMap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-confirm-email", "-appAppearance", "dark"]
        app.launch()
        app.buttons["authentication-create-account"].tap()
        let email = app.textFields["authentication-email"].firstMatch
        email.tap()
        email.typeText("new@example.com")
        let password = app.secureTextFields["authentication-password"].firstMatch
        password.tap()
        if app.buttons["GenerateStrongPasswordButton"].waitForExistence(timeout: 2) {
            app.buttons["Close"].tap()
            password.tap()
        }
        password.typeText("example passphrase\n")
        XCTAssertTrue(app.staticTexts["verification-title"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["verification-resend"].isEnabled)
        XCTAssertFalse(app.buttons["map-search-button"].exists)
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 14))
    }

    func testProviderEmailsStayManagedWithoutASecondVerificationStep() {
        continueAfterFailure = false
        for provider in ["Apple", "Google"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-signed-out"]
            app.launch()
            app.buttons["authentication-" + provider.lowercased()].tap()
            XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts["verification-title"].exists)
            app.buttons["map-profile-button"].tap()
            app.buttons["profile-grabber"].tap()
            app.buttons["profile-edit"].tap()
            XCTAssertTrue(app.staticTexts["Managed by " + provider].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["profile-change-email"].exists)
            app.terminate()
        }
    }

    func testChangeEmailWithConfirmationInsideEditProfile() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-confirm-email", "-ui-test-reauth"])
        app.buttons["map-profile-button"].tap()
        app.buttons["profile-grabber"].tap()
        app.buttons["profile-edit"].tap()
        let row = app.buttons["profile-change-email"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let send = app.buttons["change-email-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(send.isEnabled)
        let field = app.textFields["change-email-address"]
        field.tap()
        field.typeText("new@example.com")
        send.tap()
        let password = app.secureTextFields["change-email-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("example passphrase")
        send.tap()
        XCTAssertTrue(app.staticTexts["verification-title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["profile-email-updated"].waitForExistence(timeout: 14))
        XCTAssertTrue(row.exists)
        XCTAssertEqual(row.value as? String, "new@example.com")
        XCTAssertTrue(app.textFields["profile-name-field"].exists)
    }
}
