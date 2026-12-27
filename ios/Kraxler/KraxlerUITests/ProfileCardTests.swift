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
            let portrait = app.descendants(matching: .any)["profile-portrait"].firstMatch
            XCTAssertTrue(portrait.wait(for: \.label, toEqual: "Profile photo", timeout: 5))
            let name = app.staticTexts["profile-name"]
            XCTAssertTrue(name.wait(for: \.label, toEqual: "Tobias Aschenbrenner", timeout: 5))
            capturePortrait(offline ? "Offline after relaunch" : "Online before relaunch")
            let edit = app.buttons["profile-edit"]
            if offline {
                XCTAssertFalse(edit.exists)
                let offlineFrame = portrait.frame
                // The offline scenario reconnects while Profile stays open.
                XCTAssertTrue(edit.waitForExistence(timeout: 45))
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
        let edit = app.buttons["profile-edit"]
        let offset = edit.frame.midY - handle.frame.midY
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.14))
        start.press(forDuration: 0.2, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(rawValue: 65), thenHoldForDuration: 0.3)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Expanded")
        XCTAssertEqual(edit.frame.midY - handle.frame.midY, offset, accuracy: 1)
        XCTAssertTrue(app.switches["profile-mobile-downloads"].firstMatch.isHittable)
        // Pull on the list itself so the card and the Form both see the gesture.
        let full = app.buttons["profile-preferences"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let half = full.withOffset(CGVector(dx: 0, dy: app.frame.height * 0.42))
        full.press(forDuration: 0.2, thenDragTo: half,
                   withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.2)
        waitForStablePosition(of: handle)
        XCTAssertEqual(handle.value as? String, "Collapsed")
        capturePortrait("Profile after slow collapse")
        XCTAssertEqual(edit.frame.midY - handle.frame.midY, offset, accuracy: 1)
    }

    func testPortraitControlsKeepTheirTapAreaAndOpenThePhotoMenu() {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let hasPhoto = appearance == "dark"
            let app = launchApp(appearance: appearance, extra: hasPhoto ? ["-ui-test-profile-photo"] : [])
            app.buttons["map-profile-button"].tap()
            let pencil = app.buttons["profile-edit"]
            let camera = app.buttons["profile-change-photo"]
            for height in ["half", "full"] {
                if height == "full" {
                    app.buttons["Back"].tap()
                    app.buttons["profile-grabber"].tap()
                }
                XCTAssertTrue(pencil.waitForExistence(timeout: 5))
                assertCardButton(pencil)
                let pencilCenter = pencil.frame.midX
                capturePortrait(appearance + "-" + height + "-pencil")

                pencil.tap()
                XCTAssertTrue(camera.waitForExistence(timeout: 5))
                assertCardButton(camera)
                XCTAssertEqual(camera.frame.midX, pencilCenter, accuracy: 1)
                capturePortrait(appearance + "-" + height + "-camera")
                let originalFrame = camera.frame
                let portrait = app.descendants(matching: .any)["profile-portrait"].firstMatch
                let photoFrame = portrait.frame
                XCTAssertEqual(photoFrame.height, 84, accuracy: 1)
                let choose = app.buttons["Choose photo"]
                camera.tap()
                XCTAssertTrue(choose.waitForExistence(timeout: 5))
                let remove = app.buttons["Remove photo"]
                XCTAssertEqual(remove.exists, hasPhoto)
                capturePortrait(appearance + "-" + height + "-camera-menu")
                // Allow for the system menu's rounded edge above its first row.
                XCTAssertGreaterThan(choose.frame.minY, photoFrame.maxY + 10)
                XCTAssertEqual(choose.frame.midX, originalFrame.midX, accuracy: 1)
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.40)).tap()
                XCTAssertTrue(choose.waitForNonExistence(timeout: 5))
                assertCardButton(camera)
                XCTAssertEqual(camera.frame, originalFrame)
                XCTAssertEqual(portrait.frame, photoFrame)
                capturePortrait(appearance + "-" + height + "-camera-restored")
            }
            app.terminate()
        }
    }

    private func capturePortrait(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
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
        XCTAssertEqual(title.frame, titleFrame)
        XCTAssertEqual(title.frame.midY, close.frame.midY, accuracy: 1)
        capturePortrait("Scrolled profile header")
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        XCTAssertTrue(version.isHittable)

        let picker = app.segmentedControls.firstMatch
        let choices = ["System", "Light", "Dark"].map { picker.buttons[$0] }
        let original = try XCTUnwrap(choices.first(where: { $0.isSelected }))
        defer { original.tap() }
        for choice in choices {
            choice.tap()
            XCTAssertTrue(choice.isSelected)
        }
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
            capturePortrait("Menu at row \(index)")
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
        capturePortrait("Long downloaded area title")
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
        preview.name = "Climbing preferences"
        preview.lifetime = .keepAlways
        add(preview)
        app.buttons["preferences-save"].tap()
        XCTAssertTrue(app.buttons["profile-preferences"].waitForExistence(timeout: 5))
        XCTAssertEqual(grabber.value as? String, "Expanded")
        app.buttons["profile-preferences"].tap()
        XCTAssertTrue(app.buttons["preference-sport"].isSelected)
    }

    func testManagingAnAreaFromProfileUpdatesBothCards() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        _ = openCuvierFromSearch(in: app)
        app.buttons["offline-download-button"].tap()
        XCTAssertTrue(app.buttons["offline-download-menu"].waitForExistence(timeout: 10))
        app.buttons["area-detail-close"].tap()
        let handle = openExpandedProfile(in: app)

        let downloads = app.buttons["profile-downloads"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("1"))
        let mobile = app.switches["profile-mobile-downloads"]
        XCTAssertTrue(mobile.exists)
        XCTAssertGreaterThan(mobile.frame.midY, downloads.frame.midY)
        assertCardButton(app.buttons["profile-edit"])
        let name = app.staticTexts["profile-name"]
        XCTAssertEqual(name.frame.midX, app.frame.midX, accuracy: 2)
        downloads.tap()
        let menu = app.buttons["download-actions-cuvier"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["profile-close"].exists)
        assertCardButton(app.buttons["downloads-back"])
        let summary = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '4 routes · Updated '"))
        XCTAssertTrue(summary.firstMatch.exists)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Populated downloads"
        attachment.lifetime = .keepAlways
        add(attachment)

        let open = app.buttons["open-download-cuvier"]
        let back = app.buttons["area-downloads-back"]
        open.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["profile-grabber"].value as? String, "Expanded")
        XCTAssertTrue(app.buttons["route-link-marie-rose"].waitForExistence(timeout: 5))
        assertCardButton(back)
        let areaMenu = app.buttons["offline-download-menu"]
        XCTAssertTrue(areaMenu.waitForExistence(timeout: 4))
        app.buttons["route-link-marie-rose"].tap()
        let routeBack = app.buttons["area-route-back"]
        XCTAssertTrue(routeBack.waitForExistence(timeout: 5))
        XCTAssertTrue(areaMenu.waitForNonExistence(timeout: 3))
        routeBack.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(areaMenu.waitForExistence(timeout: 3))
        back.tap()
        XCTAssertTrue(areaMenu.waitForNonExistence(timeout: 3))
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["profile-grabber"].value as? String, "Expanded")

        menu.tap()
        XCTAssertTrue(app.buttons["Update"].waitForExistence(timeout: 5))
        capturePortrait("Downloads menu")
        app.buttons["Update"].tap()
        let progress = app.descendants(matching: .any)["download-progress-cuvier"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 4))
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        handle.tap()
        XCTAssertEqual(handle.value as? String, "Collapsed")
        open.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        handle.swipeUp()
        waitForStablePosition(of: back)
        XCTAssertEqual(handle.value as? String, "Expanded")
        back.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        let row = app.otherElements["downloaded-area-cuvier"].firstMatch
        row.swipeLeft()
        let trash = app.buttons["remove-download-cuvier"]
        XCTAssertTrue(trash.waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        XCTAssertEqual(trash.label, "Remove download")
        let swipe = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        swipe.name = "Swipe to remove download"
        swipe.lifetime = .keepAlways
        add(swipe)
        trash.tap()
        app.buttons["undo-download-removal"].tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["No downloads"].waitForExistence(timeout: 5))
        app.buttons["downloads-back"].tap()
        XCTAssertTrue(app.buttons["profile-close"].waitForExistence(timeout: 5))
        XCTAssertEqual(handle.value as? String, "Collapsed")
        // The Downloads row is below the fold on a mini at half height.
        handle.tap()
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertTrue(downloads.label.contains("0"))
        app.buttons["profile-close"].tap()
        XCTAssertTrue(handle.waitForNonExistence(timeout: 5))
        _ = openCuvierFromSearch(in: app)
        XCTAssertTrue(app.buttons["offline-download-button"].waitForExistence(timeout: 5))
    }
}
