import XCTest

@MainActor
final class StrongPasswordTests: XCTestCase {
    func testGeneratedPasswordStaysMaskedWhenFocusChanges() throws {
        continueAfterFailure = false
        for mode in ["dark", "light"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-signed-out", "-appAppearance", mode]
            app.launch()
            defer { app.terminate() }

            app.buttons["authentication-create-account"].tap()
            let email = app.textFields["authentication-email"].firstMatch
            email.tap()
            email.typeText("autofill@example.invalid")
            let password = app.secureTextFields["authentication-password"].firstMatch
            password.tap()
            let offer = app.buttons["GenerateStrongPasswordButton"]
            try XCTSkipUnless(offer.waitForExistence(timeout: 6), "Strong Password suggestions unavailable")
            offer.tap()
            XCTAssertTrue(offer.waitForNonExistence(timeout: 6))

            // Check the generated password without submitting the form or recording its value.
            let submit = app.buttons["authentication-submit"]
            XCTAssertTrue(submit.wait(for: \.isEnabled, toEqual: true, timeout: 6))
            let maskLength = maskedLength(of: password)
            email.tap()
            XCTAssertEqual(maskedLength(of: password), maskLength)
            password.tap()
            XCTAssertEqual(maskedLength(of: password), maskLength)
        }
    }

    private func maskedLength(of field: XCUIElement) -> Int {
        guard let mask = field.value as? String, !mask.isEmpty,
              mask.allSatisfy({ $0 == "•" || $0 == "●" }) else {
            XCTFail("Expected a nonempty, masked password")
            return 0
        }
        return mask.count
    }
}
