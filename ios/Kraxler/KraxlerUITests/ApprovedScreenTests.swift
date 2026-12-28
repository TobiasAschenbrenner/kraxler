import XCTest

final class ApprovedScreenTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testAuthenticationButtonStatesInBothAppearances() throws {
        for appearance in ["light", "dark"] {
            var creationTitle: CGRect?
            var creationEmail: CGRect?
            for mode in ["create-account", "sign-in"] {
                let app = XCUIApplication()
                app.launchArguments = ["-ui-test-signed-out", "-appAppearance", appearance]
                app.launch()
                let entryButton = app.buttons["authentication-\(mode)"]
                XCTAssertTrue(entryButton.waitForExistence(timeout: 10))
                if mode == "create-account" { capture("\(appearance)-welcome") }
                entryButton.tap()

                let submitButton = app.buttons["authentication-submit"]
                XCTAssertTrue(submitButton.waitForExistence(timeout: 5))
                XCTAssertFalse(submitButton.isEnabled)
                capture("\(appearance)-\(mode)-incomplete")

                let emailField = app.textFields["authentication-email"].firstMatch
                XCTAssertTrue(emailField.waitForExistence(timeout: 5))
                let title = app.staticTexts["authentication-form-title"].frame
                if mode == "create-account" {
                    creationTitle = title
                    creationEmail = emailField.frame
                } else {
                    XCTAssertEqual(title.origin, creationTitle?.origin)
                    XCTAssertEqual(title.height, creationTitle?.height)
                    XCTAssertEqual(emailField.frame, creationEmail)
                }
                emailField.tap()
                emailField.typeText("climber@example.com")
                XCTAssertFalse(submitButton.isEnabled)

                let passwordField = app.secureTextFields["authentication-password"].firstMatch
                passwordField.tap()
                dismissPasswordSuggestion(in: app, timeout: 6)
                passwordField.typeText("a sample passphrase")
                // The credential provider can arrive after the first keyboard event.
                if dismissPasswordSuggestion(in: app, timeout: 1) {
                    passwordField.tap()
                    passwordField.typeText("a sample passphrase")
                }
                expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: submitButton)
                waitForExpectations(timeout: 5)
                XCTAssertTrue(submitButton.isEnabled)
                passwordField.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(
                        forDuration: 0.1,
                        thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
                    )
                XCTAssertTrue(submitButton.isHittable)
                capture("\(appearance)-\(mode)-complete")
                app.terminate()
            }
        }
    }

    @MainActor
    func testApprovedScreensInBothAppearances() throws {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test-signed-out", "-appAppearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["authentication-create-account"].waitForExistence(timeout: 10))
            capture("\(appearance)-welcome")
            app.buttons["authentication-create-account"].tap()
            XCTAssertTrue(app.staticTexts["authentication-form-title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Use at least 15 characters"].exists)
            capture("\(appearance)-create-account")
            app.terminate()
            app.launch()
            app.buttons["authentication-sign-in"].tap()
            XCTAssertTrue(app.staticTexts["authentication-form-title"].waitForExistence(timeout: 5))
            capture("\(appearance)-sign-in")

            app.terminate()
            app.launchArguments = ["-ui-test-authenticated", "-appAppearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["map-library-button"].waitForExistence(timeout: 10))
            capture("\(appearance)-map")
            app.buttons["map-library-button"].tap()
            XCTAssertTrue(app.buttons["library-route-marie-rose"].waitForExistence(timeout: 8))
            capture("\(appearance)-library")
            let grabber = app.buttons["library-grabber"]
            grabber.tap()
            XCTAssertEqual(grabber.value as? String, "Expanded")
            capture("\(appearance)-library-expanded")
            grabber.tap()
            XCTAssertEqual(grabber.value as? String, "Collapsed")
            app.buttons["library-route-marie-rose"].tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts["route-detail-location"].exists)
            XCTAssertEqual(app.staticTexts.matching(identifier: "Overhang").count, 1)
            capture("\(appearance)-route")

            assertRouteHeader(in: app, origin: "library")
            app.buttons["library-route-close"].tap()
            XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 5))
            app.buttons["map-profile-button"].tap()
            XCTAssertTrue(app.buttons["profile-account"].waitForExistence(timeout: 5))
            capture("\(appearance)-profile-half")
            app.buttons["profile-grabber"].tap()
            waitForStablePosition(of: app.buttons["profile-account"])
            capture("\(appearance)-profile")
            app.buttons["profile-account"].tap()
            XCTAssertTrue(app.staticTexts["profile-name"].waitForExistence(timeout: 5))
            capture("\(appearance)-account")
            app.buttons["profile-edit"].tap()
            XCTAssertTrue(app.textFields["profile-name-field"].waitForExistence(timeout: 5))
            capture("\(appearance)-edit-profile")
            let nameField = app.textFields["profile-name-field"]
            let originalName = nameField.value as? String ?? ""
            nameField.tap()
            nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: originalName.count) + "Tobias")
            app.buttons["profile-save"].tap()
            XCTAssertTrue(app.staticTexts["profile-name"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["profile-name"].label, "Tobias")
            app.buttons["profile-edit"].tap()
            XCTAssertTrue(app.textFields["profile-name-field"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.textFields["profile-name-field"].value as? String, "Tobias")
            assertCardButton(app.buttons["Back"])
            app.buttons["Back"].tap()
            XCTAssertTrue(app.buttons["profile-edit"].waitForExistence(timeout: 5))
            app.buttons["Back"].tap()
            app.buttons["profile-downloads"].tap()
            XCTAssertTrue(app.staticTexts["No downloads"].waitForExistence(timeout: 5))
            capture("\(appearance)-downloads")

            app.buttons["downloads-back"].tap()
            app.buttons["profile-close"].tap()
            app.buttons["map-search-button"].tap()
            let searchField = app.textFields["map-search-field"]
            XCTAssertTrue(searchField.waitForExistence(timeout: 5))
            searchField.tap()
            searchField.typeText("cuvier\n")
            XCTAssertTrue(app.buttons["search-area-cuvier"].waitForExistence(timeout: 5))
            app.buttons["Sheet Grabber"].swipeUp()
            capture("\(appearance)-search")
            XCTAssertFalse(app.staticTexts["Climbing area"].exists)
            app.buttons["search-area-cuvier"].tap()
            XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 8))
            capture("\(appearance)-area")
            app.buttons["route-filter-button"].tap()
            XCTAssertTrue(app.staticTexts["Map & Area Filters"].waitForExistence(timeout: 5))
            capture("\(appearance)-filters")
            app.terminate()
        }
    }

    @MainActor
    @discardableResult
    private func dismissPasswordSuggestion(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let suggestion = app.buttons["GenerateStrongPasswordButton"]
        guard suggestion.waitForExistence(timeout: timeout) else { return false }
        app.buttons["Close"].tap()
        XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5))
        return true
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
