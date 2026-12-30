import XCTest

@MainActor
final class ProfileCardTests: XCTestCase {
    func testProfilePhotoSurvivesOfflineRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["KRAXLER_TEST_AVATAR"] = UUID().uuidString
        for offline in [false, true] {
            app.launchArguments = ["-ui-test-authenticated", offline ? "-ui-test-offline" : "-ui-test-profile-photo"]
            app.launch()
            let profile = app.buttons["map-profile-button"]
            XCTAssertTrue(profile.waitForExistence(timeout: 10))
            if offline {
                let indicator = app.descendants(matching: .any)["map-offline-indicator"].firstMatch
                XCTAssertTrue(indicator.waitForExistence(timeout: 5))
            }
            profile.tap()
            let account = app.buttons["profile-account"]
            waitForStablePosition(of: account)
            account.tap()
            let portrait = app.descendants(matching: .any)["profile-portrait"].firstMatch
            XCTAssertTrue(portrait.wait(for: \.label, toEqual: "Profile photo", timeout: 5))
            let name = app.staticTexts["profile-name"]
            XCTAssertTrue(name.wait(for: \.label, toEqual: "Tobias Aschenbrenner", timeout: 5))
            captureCard(offline ? "Offline after relaunch" : "Online before relaunch")
            let edit = app.buttons["profile-edit"]
            if offline {
                XCTAssertFalse(edit.exists)
                let offlineFrame = portrait.frame
                reconnectOfflineFixture(app)
                XCTAssertTrue(edit.waitForExistence(timeout: 10))
                XCTAssertTrue(edit.wait(for: \.isEnabled, toEqual: true, timeout: 5))
                XCTAssertEqual(portrait.frame, offlineFrame)
            } else {
                XCTAssertTrue(edit.waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testOfflineClimbingPreferencesSurviveRelaunch() {
        continueAfterFailure = false
        var savedSelection: Bool?
        for _ in 0..<2 {
            let app = launchApp(appearance: "dark", extra: ["-ui-test-offline"])
            let indicator = app.descendants(matching: .any)["map-offline-indicator"].firstMatch
            XCTAssertTrue(indicator.waitForExistence(timeout: 5))
            app.buttons["map-profile-button"].tap()
            waitForStablePosition(of: app.buttons["profile-grabber"])
            XCTAssertFalse(app.buttons["profile-edit"].exists)
            app.buttons["profile-preferences"].tap()
            XCTAssertTrue(app.buttons["preferences-save"].waitForExistence(timeout: 5))
            let sport = app.buttons["preference-sport"]
            XCTAssertTrue(sport.waitForExistence(timeout: 5))
            if let savedSelection { XCTAssertEqual(sport.isSelected, savedSelection) }
            // Toggle back on the second launch to restore the previous test choice.
            savedSelection = !sport.isSelected
            sport.tap()
            app.buttons["preferences-save"].tap()
            XCTAssertTrue(app.buttons["profile-preferences"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testProfileSettingsDuringSlowExpansion() {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = launchApp(appearance: appearance, extra: ["-ui-test-profile-photo"])
            checkProfileResize(in: app)
            app.terminate()
        }
    }

    private func checkProfileResize(in app: XCUIApplication) {
        app.buttons["map-profile-button"].tap()
        let handle = app.buttons["profile-grabber"]
        waitForStablePosition(of: handle)
        let account = app.buttons["profile-account"]
        let offset = account.frame.midY - handle.frame.midY
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.14))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 65), thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(account.frame.midY - handle.frame.midY, offset, accuracy: 1)
        XCTAssertTrue(app.switches["profile-mobile-downloads"].firstMatch.isHittable)
        // Pull on the list itself so the card and the Form both see the gesture.
        let full = app.buttons["profile-preferences"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let half = full.withOffset(CGVector(dx: 0, dy: app.frame.height * 0.42))
        full.press(forDuration: 0.2, thenDragTo: half,
                   withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.2)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        captureCard("Profile after slow collapse")
        XCTAssertEqual(account.frame.midY - handle.frame.midY, offset, accuracy: 1)
    }

    func testPortraitControlsKeepTheirTapAreaAndOpenThePhotoMenu() {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let hasPhoto = appearance == "dark"
            let app = launchApp(appearance: appearance, extra: hasPhoto ? ["-ui-test-profile-photo"] : [])
            app.buttons["map-profile-button"].tap()
            let account = app.buttons["profile-account"]
            waitForStablePosition(of: account)
            account.tap()
            let edit = app.buttons["profile-edit"]
            let camera = app.buttons["profile-change-photo"]
            for height in ["half", "full"] {
                if height == "full" {
                    app.buttons["Back"].tap()
                    let handle = app.buttons["profile-grabber"]
                    waitForStablePosition(of: handle)
                    handle.tap()
                    waitForStablePosition(of: handle)
                }
                XCTAssertTrue(edit.waitForExistence(timeout: 5))
                XCTAssertTrue(edit.isHittable)
                XCTAssertGreaterThanOrEqual(edit.frame.height, 44)
                let portrait = app.descendants(matching: .any)["profile-portrait"].firstMatch
                let accountPhoto = portrait.frame
                XCTAssertEqual(accountPhoto.height, 100, accuracy: 1)
                captureCard(appearance + "-" + height + "-account")
                edit.tap()
                XCTAssertTrue(camera.waitForExistence(timeout: 5))
                assertCardButton(camera)
                XCTAssertTrue(camera.isHittable)
                captureCard(appearance + "-" + height + "-camera")
                let originalFrame = camera.frame
                let photoFrame = portrait.frame
                XCTAssertEqual(photoFrame.midX, accountPhoto.midX, accuracy: 1)
                XCTAssertEqual(photoFrame.midY, accountPhoto.midY, accuracy: 1)
                XCTAssertEqual(photoFrame.height, 84, accuracy: 1)
                let choose = app.buttons["Choose Photo"]
                camera.tap()
                XCTAssertTrue(choose.waitForExistence(timeout: 5))
                let remove = app.buttons["Remove Photo"]
                XCTAssertEqual(remove.exists, hasPhoto)
                captureCard(appearance + "-" + height + "-camera-menu")
                // Allow for the system menu's rounded edge above its first row.
                XCTAssertGreaterThan(choose.frame.minY, photoFrame.maxY + 10)
                XCTAssertEqual(choose.frame.midX, originalFrame.midX, accuracy: 1)
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.40)).tap()
                XCTAssertTrue(choose.waitForNonExistence(timeout: 5))
                assertCardButton(camera)
                XCTAssertEqual(camera.frame, originalFrame)
                XCTAssertEqual(portrait.frame, photoFrame)
                captureCard(appearance + "-" + height + "-camera-restored")
            }
            app.terminate()
        }
    }

    func testSettingsHeaderOnSlowReversal() {
        continueAfterFailure = false
        // Leave enough content to scroll even on a Pro Max.
        let app = launchApp(appearance: "light", extra: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"
        ])
        openExpandedProfile(in: app)
        let title = app.staticTexts["profile-title"]
        let original = title.frame
        let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.38, dy: 0.55))
        func drag(_ points: CGFloat) {
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: points)),
                        withVelocity: XCUIGestureVelocity(rawValue: 48), thenHoldForDuration: 0.35)
        }

        // Pause with the large title slightly lifted, on both sides of a
        // trip past the threshold. Neither pause should show a divider.
        drag(-17)
        XCTAssertLessThan(title.frame.minY, original.minY)
        XCTAssertEqual(title.frame.minX, original.minX, accuracy: 1)
        captureCard("Settings just before compact")
        drag(-22)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        captureCard("Settings compact")
        drag(22)
        XCTAssertEqual(title.frame.minX, original.minX, accuracy: 1)
        captureCard("Settings just after compact")
        drag(26)
        XCTAssertEqual(title.frame, original)
    }

    func testAppearanceAndVersionRemainAccessibleInExpandedProfile() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated"]
        app.launch()
        let profile = app.buttons["map-profile-button"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        openExpandedProfile(in: app)
        let version = app.descendants(matching: .any)["profile-version"].firstMatch
        let list = app.collectionViews.firstMatch
        let close = app.buttons["profile-close"]
        waitForStablePosition(of: close)
        let originalHeader = close.frame
        let title = app.staticTexts["profile-title"]
        let titleFrame = title.frame
        list.swipeUp()
        // The glass settles between physical pixels on a 3x display.
        XCTAssertEqual(close.frame.midY, originalHeader.midY, accuracy: 0.5)
        XCTAssertEqual(close.frame.midX, originalHeader.midX, accuracy: 0.5)
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.label, "Settings")
        XCTAssertFalse(app.buttons["profile-header-name"].exists)
        if title.frame.height < titleFrame.height {
            XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        }
        captureCard("Scrolled profile header")
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        XCTAssertTrue(version.isHittable)

        let picker = app.segmentedControls.firstMatch
        let choices = ["System", "Light", "Dark"].map { picker.buttons[$0] }
        let original = try XCTUnwrap(choices.first(where: { $0.isSelected }))
        for choice in choices {
            choice.tap()
            XCTAssertTrue(choice.isSelected)
        }
        original.tap()
        // A short profile may already fit, with no extra scroll space.
        if title.frame.height < titleFrame.height {
            list.swipeDown()
            waitForStablePosition(of: title)
        }
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["profile-grabber"].value as? String, "Expanded")
        XCTAssertEqual(title.frame, titleFrame)
    }

    func testMenuPositionsAndReturnToScrolledDownloads() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-download-menu-list"])
        openExpandedProfile(in: app)
        app.buttons["profile-downloads"].tap()

        func inspect(_ index: Int, above: Bool) {
            let trigger = app.buttons["download-actions-sample-\(index)"]
            XCTAssertTrue(trigger.waitForExistence(timeout: 5))
            waitForStablePosition(of: trigger)
            let originalFrame = trigger.frame
            trigger.tap()
            let update = app.buttons["Update"]
            let remove = app.buttons["Remove"]
            XCTAssertTrue(update.waitForExistence(timeout: 5))
            captureCard("Menu at row \(index)")
            XCTAssertLessThan(update.frame.midY, remove.frame.midY)
            // The native menu expands over the source, towards the available space.
            let menu = update.frame.union(remove.frame)
            XCTAssertTrue(app.frame.contains(menu))
            XCTAssertTrue(menu.intersects(originalFrame))
            if above {
                XCTAssertLessThan(menu.midY, originalFrame.midY)
            } else {
                XCTAssertGreaterThan(menu.midY, originalFrame.midY)
            }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
            XCTAssertTrue(update.waitForNonExistence(timeout: 4))
            XCTAssertTrue(trigger.isHittable)
            XCTAssertEqual(trigger.frame, originalFrame)
        }

        inspect(1, above: false)
        inspect(4, above: false)
        app.collectionViews.firstMatch.swipeUp()
        inspect(14, above: true)
        let last = app.buttons["open-download-sample-14"]
        let original = last.frame.minY
        last.tap()
        let back = app.buttons["area-downloads-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        captureCard("Long downloaded area title")
        back.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        waitForStablePosition(of: last)
        XCTAssertEqual(last.frame.minY, original, accuracy: 1)
    }

    func testGradeEditorOpensBelowItsHeadingWhenSwitchingDisciplines() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        openExpandedProfile(in: app)
        app.buttons["profile-preferences"].tap()
        for id in ["bouldering", "sport", "trad"] {
            let tile = app.buttons["preference-" + id]
            XCTAssertTrue(tile.waitForExistence(timeout: 5))
            if !tile.isSelected { tile.tap() }
        }
        let picker = app.segmentedControls.firstMatch
        for id in ["bouldering", "sport", "trad", "sport", "bouldering", "trad"] {
            let header = app.buttons["preference-grades-" + id]
            if header.value as? String != "Expanded" { header.tap() }
            XCTAssertEqual(header.value as? String, "Expanded")
            XCTAssertEqual(app.segmentedControls.count, 1)
            XCTAssertGreaterThanOrEqual(picker.frame.minY, header.frame.maxY)
        }
        let trad = app.buttons["preference-grades-trad"]
        let position = trad.frame
        trad.tap()
        XCTAssertFalse(picker.exists)
        XCTAssertEqual(trad.frame, position)
        trad.tap()
        XCTAssertEqual(trad.frame, position)
    }

    func testPreferencesKeepCardHeightAndAllowMultipleStyles() {
        let app = launchApp(appearance: "light")
        app.buttons["map-profile-button"].tap()
        let grabber = app.buttons["profile-grabber"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Collapsed")
        app.buttons["profile-preferences"].tap()
        XCTAssertTrue(app.buttons["preferences-save"].waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Collapsed")
        grabber.swipeUp()
        for id in ["preference-bouldering", "preference-sport"] {
            let tile = app.buttons[id]
            if !tile.isSelected { tile.tap() }
            XCTAssertTrue(tile.isSelected)
        }
        let trad = app.buttons["preference-trad"]
        let selected = trad.isSelected
        let original = trad.frame
        trad.tap()
        XCTAssertNotEqual(trad.isSelected, selected)
        XCTAssertEqual(trad.frame, original)
        trad.tap()
        XCTAssertEqual(trad.isSelected, selected)
        XCTAssertEqual(trad.frame, original)
        let preview = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        preview.name = "Disciplines & Grades"
        preview.lifetime = .keepAlways
        add(preview)
        app.buttons["preferences-save"].tap()
        XCTAssertTrue(app.buttons["profile-preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Expanded")
        app.buttons["profile-preferences"].tap()
        XCTAssertTrue(app.buttons["preference-sport"].isSelected)
    }
}
