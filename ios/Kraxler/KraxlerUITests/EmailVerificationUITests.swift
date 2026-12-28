import XCTest

@MainActor
final class EmailVerificationUITests: XCTestCase {
    func testDuplicateRegistrationSwitchesToSignInAndClearsPassword() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-duplicate-email", "-ui-test-invalid-login"]
        app.launch()
        app.buttons["authentication-create-account"].tap()
        let email = app.textFields["authentication-email"].firstMatch
        email.tap()
        email.typeText("already@example.test")
        let password = app.secureTextFields["authentication-password"].firstMatch
        password.tap()
        if app.buttons["GenerateStrongPasswordButton"].waitForExistence(timeout: 2) {
            app.buttons["Close"].tap()
            password.tap()
        }
        let submit = app.buttons["authentication-submit"]
        let registrationGap = submit.frame.minY - password.frame.maxY
        password.typeText("test passphrase here\n")
        let link = app.buttons["authentication-existing-sign-in"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["This email is already in use."].exists)
        XCTAssertEqual(submit.frame.minY - password.frame.maxY, registrationGap, accuracy: 1)
        link.tap()
        XCTAssertTrue(app.buttons["authentication-forgot-password"].waitForExistence(timeout: 4))
        XCTAssertEqual(email.value as? String, "already@example.test")
        XCTAssertFalse(app.buttons["authentication-submit"].isEnabled)
        password.tap()
        let forgot = app.buttons["authentication-forgot-password"]
        let forgotPosition = forgot.frame
        let signInGap = submit.frame.minY - password.frame.maxY
        password.typeText("incorrect\n")
        let warning = app.staticTexts["Incorrect email or password."]
        XCTAssertTrue(warning.waitForExistence(timeout: 4))
        XCTAssertEqual(submit.frame.minY - password.frame.maxY, signInGap, accuracy: 1)
        XCTAssertEqual(forgot.frame.minX, forgotPosition.minX, accuracy: 1)
        XCTAssertLessThanOrEqual(warning.frame.maxX, forgot.frame.minX)
        XCTAssertEqual(warning.frame.midY, forgot.frame.midY, accuracy: 2)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Sign-in warning"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        password.tap()
        password.typeText("x")
        XCTAssertTrue(warning.waitForNonExistence(timeout: 3))
        XCTAssertEqual(submit.frame.minY - password.frame.maxY, signInGap, accuracy: 1)
    }

    func testInvalidEmailKeepsActionsInPlaceWithLargeText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        app.buttons["authentication-sign-in"].tap()
        let email = app.textFields["authentication-email"].firstMatch
        email.tap()
        email.typeText("incomplete@example")
        let password = app.secureTextFields["authentication-password"].firstMatch
        password.tap()
        let submit = app.buttons["authentication-submit"]
        let gap = submit.frame.minY - password.frame.maxY
        password.typeText("sample\n")
        let warning = app.staticTexts["Enter a valid email address."]
        XCTAssertTrue(warning.waitForExistence(timeout: 4))
        XCTAssertEqual(submit.frame.minY - password.frame.maxY, gap, accuracy: 1)
        let forgot = app.buttons["authentication-forgot-password"]
        XCTAssertFalse(warning.frame.intersects(forgot.frame))
        forgot.tap()
        let resetEmail = app.textFields["reset-email"]
        XCTAssertTrue(resetEmail.waitForExistence(timeout: 4))
        let send = app.buttons["reset-send"]
        let resetGap = send.frame.minY - resetEmail.frame.maxY
        send.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 4))
        XCTAssertEqual(send.frame.minY - resetEmail.frame.maxY, resetGap, accuracy: 1)
    }

    func testForgotPasswordAndReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-appAppearance", "dark"]
        app.launch()
        app.buttons["authentication-sign-in"].tap()
        let email = app.textFields["authentication-email"].firstMatch
        email.tap()
        email.typeText("user@example.test")
        app.buttons["authentication-forgot-password"].tap()
        XCTAssertTrue(app.textFields["reset-email"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["reset-email"].value as? String, "user@example.test")
        app.buttons["reset-send"].tap()
        XCTAssertTrue(app.staticTexts["verification-title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["verification-resend"].isEnabled)
        XCTAssertTrue(app.staticTexts["We’ve sent a reset link to"].exists)
        XCTAssertTrue(app.staticTexts["user@example.test"].exists)
        let confirmation = XCTAttachment(screenshot: app.screenshot())
        confirmation.name = "Reset requested"
        confirmation.lifetime = .keepAlways
        add(confirmation)
        app.buttons["reset-back"].tap()
        XCTAssertTrue(email.waitForExistence(timeout: 4))
        XCTAssertEqual(email.value as? String, "user@example.test")
    }

    func testEmailChangeReturnsToPrefilledSignIn() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-confirm-email", "-ui-test-email-revoked"])
        openExpandedProfile(in: app)
        app.buttons["profile-account"].tap()
        app.buttons["profile-change-email"].tap()
        let address = app.textFields["change-email-address"]
        address.tap()
        address.typeText("updated@example.test")
        XCTAssertFalse(app.secureTextFields["change-email-password"].exists)
        XCTAssertTrue(app.buttons["change-email-send"].isEnabled)
        let enabled = XCTAttachment(screenshot: app.screenshot())
        enabled.name = "Change email enabled in dark mode"
        enabled.lifetime = .keepAlways
        add(enabled)
        app.buttons["change-email-send"].tap()
        let login = app.buttons["authentication-sign-in"]
        XCTAssertTrue(login.waitForExistence(timeout: 14))
        login.tap()
        let email = app.textFields["authentication-email"].firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 4))
        XCTAssertEqual(email.value as? String, "updated@example.test")
    }

    func testRegistrationWaitsThenOffersSetupBeforeMap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-confirm-email", "-ui-test-setup-relaunch", "-appAppearance", "dark"]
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
        let skip = app.buttons["onboarding-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 14))
        XCTAssertFalse(app.buttons["map-search-button"].exists)
        XCTAssertTrue(app.textFields["onboarding-name"].exists)
        // A system prompt may still cover the form after verification finishes.
        for host in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] where !skip.isHittable {
            let decline = host.buttons["Not Now"].firstMatch
            if decline.waitForExistence(timeout: 2) {
                decline.tap()
                break
            }
        }
        XCTAssertTrue(skip.wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.terminate()
        app.launchArguments = ["-ui-test-authenticated", "-ui-test-setup-relaunch"]
        app.launch()
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["map-search-button"].exists)
        skip.tap()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 8))
        openExpandedProfile(in: app)
        XCTAssertEqual(app.buttons["profile-account"].label, "Climber")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 8))
        XCTAssertFalse(skip.exists)
    }

    func testProviderEmailsShowOnlyTheReadOnlyAddress() {
        continueAfterFailure = false
        for provider in ["Apple", "Google"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-signed-out"]
            app.launch()
            app.buttons["authentication-" + provider.lowercased()].tap()
            XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts["verification-title"].exists)
            openExpandedProfile(in: app)
            app.buttons["profile-account"].tap()
            let email = app.staticTexts["profile-email"]
            XCTAssertTrue(email.waitForExistence(timeout: 5))
            XCTAssertEqual(email.label, provider == "Apple" ? "climber@icloud.com" : "climber@gmail.com")
            XCTAssertFalse(app.staticTexts["Managed by " + provider].exists)
            XCTAssertFalse(app.buttons["profile-change-email"].exists)
            app.terminate()
        }
    }

    func testChangeEmailWithConfirmationReturnsToAccount() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-confirm-email", "-ui-test-reauth"])
        openExpandedProfile(in: app)
        app.buttons["profile-account"].tap()
        let row = app.buttons["profile-change-email"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let send = app.buttons["change-email-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(send.isEnabled)
        let field = app.textFields["change-email-address"]
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Change email spacing"
        shot.lifetime = .keepAlways
        add(shot)
        // Form exposes its entire row to accessibility, including the
        // touch margin around the 46 pt pill measured in CardSectionStyleTests.
        let targetHeight = send.frame.height
        XCTAssertGreaterThanOrEqual(targetHeight, 46)
        XCTAssertLessThanOrEqual(targetHeight, 53)
        XCTAssertGreaterThanOrEqual(send.frame.minY - field.frame.maxY, 24)
        field.tap()
        field.typeText("new@example.com")
        let password = app.secureTextFields["change-email-password"]
        XCTAssertFalse(password.exists)
        XCTAssertTrue(send.isEnabled)
        XCTAssertEqual(send.frame.height, targetHeight, accuracy: 1)
        send.tap()
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        XCTAssertFalse(send.isEnabled)
        XCTAssertEqual(field.value as? String, "new@example.com")
        password.tap()
        password.typeText("example passphrase")
        send.tap()
        XCTAssertTrue(app.staticTexts["verification-title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["profile-email-updated"].waitForExistence(timeout: 14))
        XCTAssertTrue(row.exists)
        XCTAssertEqual(app.staticTexts["profile-email"].label, "new@example.com")
        XCTAssertTrue(app.buttons["profile-edit"].exists)
        XCTAssertFalse(app.textFields["profile-name-field"].exists)
    }
}
