import XCTest

@MainActor
final class CardBackNavigationTests: XCTestCase {
    private func swipeRight(_ app: XCUIApplication, from x: CGFloat = 14, distance: CGFloat = 295) {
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

    func testSearchHeaderWhenSwitchingFromFilters() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
        app.buttons["map-filter-button"].tap()
        XCTAssertTrue(app.staticTexts["Map & Area Filters"].waitForExistence(timeout: 4))
        app.buttons["map-search-button"].tap()
        let close = app.buttons["map-search-close"]
        let field = app.textFields["map-search-field"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        XCTAssertTrue(field.isHittable)
        XCTAssertEqual(field.frame.midY, close.frame.midY, accuracy: 2)
        XCTAssertEqual(app.buttons["map-search-grabber"].value as? String, "Collapsed")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        close.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 3))
    }

    func testMapCardSwitchesAndCompactTitles() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light", extra: ["-ui-test-long-library"])
        app.buttons["map-profile-button"].tap()
        let settingsClose = app.buttons["profile-close"]
        waitForStablePosition(of: settingsClose)
        let position = settingsClose.frame
        for (button, close) in [("map-search-button", "map-search-close"),
                                ("map-profile-button", "profile-close"),
                                ("map-library-button", "library-close")] {
            app.buttons[button].tap()
            let next = app.buttons[close]
            XCTAssertTrue(next.waitForExistence(timeout: 4))
            XCTAssertEqual(next.frame, position)
        }

        app.buttons["library-grabber"].tap()
        waitForStablePosition(of: app.buttons["library-grabber"])
        app.collectionViews.firstMatch.swipeUp()
        let library = app.staticTexts["library-title"]
        XCTAssertEqual(library.frame.midX, app.frame.midX, accuracy: 1)
        let height = library.frame.height
        func checkHeading(_ name: String) {
            let text = app.staticTexts[name]
            XCTAssertTrue(text.waitForExistence(timeout: 4))
            XCTAssertEqual(text.frame.midX, app.frame.midX, accuracy: 1)
            // The filter title can wrap at narrow widths without shrinking the font.
            let lines: CGFloat = name == "Map & Area Filters" && text.frame.height > height * 1.5 ? 2 : 1
            XCTAssertEqual(text.frame.height, height * lines, accuracy: 1)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(name) heading"
            shot.lifetime = .keepAlways
            add(shot)
        }
        checkHeading("library-title")
        app.buttons["library-close"].tap()
        app.buttons["map-filter-button"].tap()
        checkHeading("Map & Area Filters")
        app.buttons["Back"].tap()
        openExpandedProfile(in: app)
        app.buttons["profile-account"].tap()
        checkHeading("Account")
        app.buttons["Back"].tap()
        let settings = app.staticTexts["profile-title"]
        let original = settings.frame
        app.collectionViews.firstMatch.swipeUp()
        // The entire list fits on some larger devices.
        if settings.frame.height < original.height { checkHeading("profile-title") }
    }

    func testFullHeightLightCardReturnsByDragAndTap() {
        continueAfterFailure = false
        let app = launchApp(appearance: "light")
        let handle = openExpandedProfile(in: app)
        let account = app.buttons["profile-account"]
        account.tap()
        let edit = app.buttons["profile-edit"]
        waitForStablePosition(of: edit)
        let frame = edit.frame
        edit.tap()
        let save = app.buttons["profile-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))

        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.72))
        let end = start.withOffset(CGVector(dx: app.frame.width * 0.68, dy: 0))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 160), thenHoldForDuration: 0.6)
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        waitForStablePosition(of: edit)
        XCTAssertEqual(edit.frame, frame)

        edit.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        waitForStablePosition(of: edit)
        XCTAssertEqual(edit.frame, frame)
        app.buttons["Back"].tap()
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        waitForStablePosition(of: account)
        XCTAssertEqual(handle.value as? String, "Expanded")
    }

    func testBackTracksAndCancelsFromInsideSettingsCards() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-profile-button"].tap()
        let account = app.buttons["profile-account"]
        waitForStablePosition(of: account)
        let closeFrame = app.buttons["profile-close"].frame
        account.tap()
        let edit = app.buttons["profile-edit"]
        waitForStablePosition(of: edit)
        XCTAssertTrue(app.staticTexts["Account"].exists)
        XCTAssertTrue(edit.label.contains("Edit Profile"))
        let back = app.buttons["Back"]
        let original = back.frame
        XCTAssertEqual(app.buttons["account-close"].frame, closeFrame)
        edit.tap()
        let save = app.buttons["profile-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        checkHeaderAction(save, in: app)
        XCTAssertEqual(back.frame, original)
        XCTAssertFalse(app.buttons["account-close"].exists)
        XCTAssertFalse(app.staticTexts["profile-email"].exists)
        XCTAssertFalse(app.buttons["profile-delete-account"].exists)
        swipeRight(app, from: app.frame.midX, distance: 80)
        XCTAssertTrue(save.isHittable)
        XCTAssertFalse(app.buttons["account-close"].exists)
        swipeRight(app, distance: 18)
        XCTAssertTrue(save.isHittable)
        // Release partway through a slow drag. UIKit should cancel the pop
        // and leave both the editor and its Back action in place.
        swipeRight(app, distance: 110)
        XCTAssertTrue(save.isHittable)
        XCTAssertEqual(back.frame, original)
        swipeRight(app, from: app.frame.width * 0.3, distance: app.frame.width * 0.64)
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame, original)
        XCTAssertEqual(app.buttons["account-close"].frame, closeFrame)
        app.buttons["profile-change-email"].tap()
        XCTAssertTrue(app.textFields["change-email-address"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["change-email-close"].frame, closeFrame)
        XCTAssertEqual(back.frame, original)
        swipeRight(app)
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame, original)
        XCTAssertEqual(app.buttons["account-close"].frame, closeFrame)
        swipeRight(app, from: app.frame.width * 0.3, distance: app.frame.width * 0.64)
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertFalse(back.exists)
        let grabber = app.buttons["profile-grabber"]
        XCTAssertEqual(grabber.value as? String, "Collapsed")
        grabber.swipeUp()
        waitForStablePosition(of: grabber)
        app.buttons["profile-preferences"].tap()
        let preferencesSave = app.buttons["preferences-save"]
        XCTAssertTrue(preferencesSave.waitForExistence(timeout: 5))
        checkHeaderAction(preferencesSave, in: app)
        swipeRight(app)
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Expanded")
        swipeRight(app)
        XCTAssertTrue(account.isHittable)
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
        let handle = app.buttons["map-search-grabber"]
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertFalse(app.buttons["map-profile-button"].exists)
        swipeRight(app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(field.value as? String, "cuvier")

        app.buttons["search-area-cuvier"].tap()
        let route = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        route.tap()
        XCTAssertTrue(app.buttons["area-route-back"].waitForExistence(timeout: 5))
        let showArea = app.buttons["route-show-area"]
        XCTAssertTrue(showArea.waitForExistence(timeout: 4))
        swipeRight(app, distance: 100)
        XCTAssertTrue(showArea.isHittable)
        XCTAssertTrue(app.buttons["area-route-back"].isHittable)
        swipeRight(app)
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertFalse(showArea.exists)
        app.buttons["route-filter-button"].tap()
        let apply = app.buttons["filters-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        swipeRight(app, distance: 100)
        XCTAssertTrue(apply.isHittable)
        checkHeaderAction(app.buttons["filters-clear"], in: app)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Filter action in light mode"
        shot.lifetime = .keepAlways
        add(shot)
        swipeRight(app)
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        swipeRight(app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "cuvier")
        XCTAssertEqual(handle.value as? String, "Expanded")
        app.buttons["search-area-cuvier"].tap()
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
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
            swipeRight(app, from: app.frame.midX, distance: 80)
            XCTAssertTrue(open.isHittable)
            XCTAssertTrue(app.buttons["downloads-back"].isHittable)
            XCTAssertFalse(app.buttons["profile-close"].exists)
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
            XCTAssertEqual(grabber.value as? String, height)
            XCTAssertTrue(app.buttons["area-detail-close"].isHittable)
            swipeRight(app)
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            XCTAssertEqual(grabber.value as? String, height)
        }
        swipeRight(app, from: app.frame.width * 0.3, distance: app.frame.width * 0.64)
        XCTAssertTrue(app.buttons["profile-account"].waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Collapsed")
    }
}
