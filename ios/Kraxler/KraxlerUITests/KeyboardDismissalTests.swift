import XCTest

@MainActor
final class KeyboardDismissalTests: XCTestCase {
    private func tapAway(_ app: XCUIApplication, at target: XCUIElement,
                         file: StaticString = #filePath, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4), file: file, line: line)
        target.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 4), file: file, line: line)
    }

    func testCardFieldsExpandOnFocusAndReleaseTheKeyboardOnCollapse() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
        let keyboard = app.keyboards.firstMatch

        func exercise(_ field: XCUIElement, in card: String, text: String) {
            let handle = app.buttons[card + "-grabber"]
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, "Collapsed")
            field.tap()
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, "Expanded")
            field.typeText(text)
            let draft = field.value as? String
            handle.swipeDown()
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 4))
            waitForStablePosition(of: handle)
            XCTAssertEqual(handle.value as? String, "Collapsed")
            XCTAssertEqual(field.value as? String, draft)
        }

        app.buttons["map-search-button"].tap()
        exercise(app.textFields["map-search-field"], in: "map-search", text: "cuvier")
        app.buttons["map-search-close"].tap()
        app.buttons["map-profile-button"].tap()
        app.buttons["profile-edit"].tap()
        exercise(app.textFields["profile-name-field"], in: "profile", text: " Smith")
        app.buttons["profile-change-email"].tap()
        exercise(app.textFields["change-email-address"], in: "profile", text: "new@example.test")
        XCTAssertTrue(app.buttons["change-email-send"].isHittable)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Change email enabled in light mode"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testNameAndEmailKeepDraftsAfterTappingAway() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        openExpandedProfile(in: app)
        app.buttons["profile-edit"].tap()
        let name = app.textFields["profile-name-field"]
        name.tap()
        name.typeText(" Smith")
        let draft = name.value as? String
        tapAway(app, at: app.staticTexts["Edit Profile"].firstMatch)
        XCTAssertEqual(name.value as? String, draft)
        app.buttons["profile-change-email"].tap()
        let email = app.textFields["change-email-address"]
        email.tap()
        email.typeText("sample@example.test")
        tapAway(app, at: app.staticTexts["Change email"].firstMatch)
        XCTAssertEqual(email.value as? String, "sample@example.test")
        XCTAssertFalse(app.secureTextFields["change-email-password"].exists)
        app.buttons["Back"].tap()
        XCTAssertEqual(name.value as? String, draft)
        app.buttons["profile-save"].tap()
        let saved = app.staticTexts["profile-name"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertEqual(saved.label, draft?.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testSignInFieldSwitchAndReset() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out"]
        app.launch()
        app.buttons["authentication-sign-in"].tap()
        let email = app.textFields["authentication-email"].firstMatch
        email.tap()
        email.typeText("user@example.test")
        let password = app.secureTextFields["authentication-password"].firstMatch
        password.tap()
        password.typeText("test")
        tapAway(app, at: app.staticTexts["authentication-form-title"].firstMatch)
        XCTAssertEqual(email.value as? String, "user@example.test")
        email.tap()
        app.buttons["authentication-forgot-password"].tap()
        let reset = app.textFields["reset-email"]
        reset.tap()
        tapAway(app, at: app.staticTexts["Enter your email to get a reset link."])
        XCTAssertEqual(reset.value as? String, "user@example.test")
    }

    func testSearchClearKeepsKeyboardAndBlankSpaceDismissesIt() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-search-button"].tap()
        let field = app.textFields["map-search-field"]
        field.tap()
        field.typeText("cuvier")
        app.buttons["map-search-clear"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 4))
        XCTAssertTrue(field.isHittable)
    }

    func testRegistrationAndOnboarding() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-new-provider"]
        app.launch()
        app.buttons["authentication-create-account"].tap()
        let address = app.textFields["authentication-email"].firstMatch
        address.tap()
        tapAway(app, at: app.staticTexts["authentication-form-title"].firstMatch)
        app.buttons["Back"].firstMatch.tap()
        app.buttons["authentication-google"].tap()
        let name = app.textFields["onboarding-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        tapAway(app, at: app.staticTexts["Your profile"])
        XCTAssertEqual(name.value as? String, "Alex")
    }

    func testPasswordTapInsideDialogOnlyClosesKeyboard() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        openExpandedProfile(in: app)
        app.buttons["profile-edit"].tap()
        app.buttons["profile-delete-account"].tap()
        app.buttons["delete-confirm"].tap()
        let field = app.secureTextFields["delete-password"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        tapAway(app, at: app.staticTexts["Confirm password"])
        XCTAssertTrue(field.isHittable)
        XCTAssertFalse(app.buttons["delete-confirm"].isEnabled)
        app.buttons["delete-cancel"].tap()
        XCTAssertTrue(app.buttons["profile-save"].waitForExistence(timeout: 4))
    }
}
