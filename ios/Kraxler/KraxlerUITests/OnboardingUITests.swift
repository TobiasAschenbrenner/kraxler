import XCTest

@MainActor
final class OnboardingUITests: XCTestCase {
    private func start(_ provider: String, appearance: String, extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-ui-test-new-provider", "-appAppearance", appearance] + extra
        app.launch()
        app.buttons["authentication-" + provider].tap()
        let field = app.textFields["onboarding-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "Alex")
        XCTAssertFalse(app.buttons["map-search-button"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)
        XCTAssertEqual(app.buttons["onboarding-skip"].frame.height, 48, accuracy: 1)
        capture("Profile " + appearance)
        XCTAssertTrue(app.buttons["onboarding-skip"].isHittable)
        XCTAssertEqual(app.buttons["onboarding-skip"].frame.maxX, app.frame.maxX - 20, accuracy: 1)
        return app
    }

    func testCompleteSetupAndEditFromProfile() {
        let app = start("google", appearance: "dark")
        let camera = app.buttons["profile-change-photo"]
        camera.tap()
        XCTAssertTrue(app.buttons["Choose photo"].waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.35)).tap()
        let field = app.textFields["onboarding-name"]
        field.tap()
        field.typeText(" Smith")
        let next = app.buttons["onboarding-continue"]
        next.tap()
        let sport = app.buttons["preference-sport"]
        XCTAssertTrue(sport.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Preferred grades"].exists)
        XCTAssertFalse(sport.isSelected)
        XCTAssertFalse(app.staticTexts["Choose any that apply."].exists)
        assertCardButton(app.buttons["Back"])
        sport.tap()
        XCTAssertTrue(app.staticTexts["Preferred grades"].exists)
        let scale = app.segmentedControls.buttons["UIAA"]
        scale.tap()
        let minimum = app.buttons["filter-grade-min"].firstMatch
        // The menu picker's accessibility value is empty on some iOS versions.
        // Check the summary the user sees beside the discipline.
        let grades = app.buttons["preference-grades-sport"]
        XCTAssertTrue(grades.label.contains("Any"), grades.label)
        minimum.tap()
        app.buttons["3+"].firstMatch.tap()
        XCTAssertTrue(grades.label.contains("3+"), grades.label)
        app.buttons["preference-bouldering"].tap()
        app.buttons["preference-trad"].tap()
        XCTAssertEqual(app.segmentedControls.count, 1)
        capture("Grades dark")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.72))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 190, dy: 0)))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Alex Smith")
        next.tap()
        XCTAssertTrue(sport.isSelected)
        app.buttons["preference-trad"].tap()
        next.tap()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        openExpandedProfile(in: app)
        XCTAssertEqual(app.staticTexts["profile-name"].label, "Alex Smith")
        app.buttons["profile-preferences"].tap()
        XCTAssertTrue(sport.waitForExistence(timeout: 5))
        XCTAssertTrue(sport.isSelected)
        XCTAssertTrue(app.buttons["preference-bouldering"].isSelected)
        XCTAssertFalse(app.buttons["preference-trad"].isSelected)
        grades.tap()
        XCTAssertTrue(scale.isSelected)
        XCTAssertTrue(grades.label.contains("3+"), grades.label)
        sport.tap()
        app.buttons["preferences-save"].tap()
        app.buttons["profile-preferences"].tap()
        XCTAssertFalse(sport.isSelected)
    }

    func testSkipSecondStepKeepsProviderAndDiscardsSelections() {
        let app = start("apple", appearance: "light")
        let next = app.buttons["onboarding-continue"]
        next.tap()
        let sport = app.buttons["preference-sport"]
        XCTAssertTrue(sport.waitForExistence(timeout: 5))
        capture("Styles light")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.textFields["onboarding-name"].exists)
        next.tap()
        sport.tap()
        app.buttons["onboarding-skip"].tap()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
        openExpandedProfile(in: app)
        XCTAssertEqual(app.staticTexts["profile-name"].label, "Alex")
        app.buttons["profile-preferences"].tap()
        XCTAssertTrue(sport.waitForExistence(timeout: 5))
        XCTAssertFalse(sport.isSelected)
        XCTAssertFalse(app.staticTexts["Preferred grades"].exists)
    }

    func testSaveFailureRetainsNameForRetry() {
        let app = start("google", appearance: "light", extra: ["-ui-test-fail-profile-once", "-ui-test-slow-profile"])
        let field = app.textFields["onboarding-name"]
        field.tap()
        field.typeText(" Summit")
        let next = app.buttons["onboarding-continue"]
        next.tap()
        let sport = app.buttons["preference-sport"]
        XCTAssertTrue(sport.waitForExistence(timeout: 2))
        sport.tap()
        XCTAssertTrue(sport.isSelected)
        XCTAssertTrue(app.staticTexts["Couldn’t save profile. Try again."].waitForExistence(timeout: 6))
        app.buttons["Back"].tap()
        XCTAssertEqual(field.value as? String, "Alex Summit")
        XCTAssertTrue(app.buttons["onboarding-skip"].isHittable)
        next.tap()
        XCTAssertTrue(sport.isSelected)
        app.buttons["onboarding-skip"].tap()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 8))
        openExpandedProfile(in: app)
        XCTAssertEqual(app.staticTexts["profile-name"].label, "Alex Summit")
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
