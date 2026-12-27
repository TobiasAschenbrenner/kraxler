import XCTest

@MainActor
final class CardBackNavigationTests: XCTestCase {
    private func swipeRight(_ app: XCUIApplication, from x: CGFloat = 14, distance: CGFloat = 170) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.72))
            .withOffset(CGVector(dx: x, dy: 0))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    func testAuthenticationBackStaysWithFormAndReturnsOneScreenAtATime() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-signed-out", "-appAppearance", "dark"]
        app.launch()
        let create = app.buttons["authentication-create-account"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        let back = app.buttons["Back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        assertCardButton(back)
        let original = back.frame
        XCTAssertEqual(original.minX, 20, accuracy: 1)
        swipeRight(app, distance: 18)
        XCTAssertEqual(back.frame, original)
        back.tap()
        app.buttons["authentication-sign-in"].tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame, original)
        let forgot = app.buttons["authentication-forgot-password"]
        forgot.tap()
        let reset = app.buttons["reset-send"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame, original)
        swipeRight(app)
        XCTAssertTrue(forgot.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame, original)
        swipeRight(app)
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        XCTAssertFalse(back.exists)
    }

    func testOnlyLeadingEdgeGoesBackFromProfileChildren() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-profile-button"].tap()
        let edit = app.buttons["profile-edit"]
        waitForStablePosition(of: edit)
        edit.tap()
        let save = app.buttons["profile-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        checkHeaderAction(save, in: app)
        swipeRight(app, from: 125)
        XCTAssertTrue(save.isHittable)
        swipeRight(app, distance: 18)
        XCTAssertTrue(save.isHittable)
        swipeRight(app)
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        let grabber = app.buttons["profile-grabber"]
        XCTAssertEqual(grabber.value as? String, "Collapsed")
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        app.buttons["profile-preferences"].tap()
        let preferencesSave = app.buttons["preferences-save"]
        XCTAssertTrue(preferencesSave.waitForExistence(timeout: 5))
        checkHeaderAction(preferencesSave, in: app)
        swipeRight(app)
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Expanded")
        swipeRight(app)
        XCTAssertTrue(edit.isHittable)
    }

    private func checkHeaderAction(_ action: XCUIElement, in app: XCUIApplication) {
        let back = app.buttons["Back"]
        assertCardButton(back)
        XCTAssertEqual(action.frame.height, back.frame.height, accuracy: 1)
        XCTAssertEqual(action.frame.midY, back.frame.midY, accuracy: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = action.identifier + " header"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testEdgeReturnsFromSearchRouteFiltersAndAreaRoute() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
        app.buttons["map-search-button"].tap()
        let field = app.textFields["map-search-field"]
        waitForStablePosition(of: field)
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("cuvier\n")
        let result = app.buttons["search-route-marie-rose"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        XCTAssertTrue(app.buttons["search-route-back"].waitForExistence(timeout: 5))
        swipeRight(app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "cuvier")

        app.buttons["search-area-cuvier"].tap()
        let route = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        route.tap()
        XCTAssertTrue(app.buttons["area-route-back"].waitForExistence(timeout: 5))
        let showArea = app.buttons["route-show-area"]
        XCTAssertTrue(showArea.waitForExistence(timeout: 4))
        swipeRight(app)
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertFalse(showArea.exists)
        app.buttons["route-filter-button"].tap()
        let apply = app.buttons["filters-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        checkHeaderAction(app.buttons["filters-clear"], in: app)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Filter action in light mode"
        shot.lifetime = .keepAlways
        add(shot)
        swipeRight(app)
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        let close = app.buttons["area-detail-close"]
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        app.buttons["map-filter-button"].tap()
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        swipeRight(app)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
    }

    func testSwipeActionsAndOneLevelBackInBothDownloadHeights() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-download-menu-list"])
        app.buttons["map-profile-button"].tap()
        let grabber = app.buttons["profile-grabber"]
        waitForStablePosition(of: grabber)
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        app.buttons["profile-downloads"].tap()
        let row = app.otherElements["downloaded-area-sample-2"].firstMatch
        let open = app.buttons["open-download-sample-2"]
        let trash = app.buttons["remove-download-sample-2"]
        for height in ["Expanded", "Collapsed"] {
            if height == "Collapsed" { grabber.swipeDown() }
            waitForStablePosition(of: grabber)
            XCTAssertEqual(grabber.value as? String, height)
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            row.swipeLeft()
            XCTAssertTrue(trash.waitForExistence(timeout: 4))
            XCTAssertTrue(trash.isHittable)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(height) Downloads swipe"
            shot.lifetime = .keepAlways
            add(shot)
            row.swipeRight()
            XCTAssertTrue(trash.waitForNonExistence(timeout: 4))
            XCTAssertTrue(open.isHittable)
            open.tap()
            XCTAssertTrue(app.buttons["area-downloads-back"].waitForExistence(timeout: 5))
            swipeRight(app)
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            XCTAssertEqual(grabber.value as? String, height)
        }
        swipeRight(app)
        XCTAssertTrue(app.buttons["profile-edit"].waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Collapsed")
    }
}
