//
//  KraxlerUITests.swift
//  KraxlerUITests
//
//  Created by Tobias Aschenbrenner on 29.10.26.
//

import XCTest

final class KraxlerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testMapLoadsAreasFromAPI() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Kraxler"].waitForExistence(timeout: 10))
        // Focus a known climbing area so the test does not depend on the simulator's location.
        app.buttons["map-search-button"].tap()
        let search = app.textFields["map-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("cuvier\n")
        let area = app.buttons["search-area-cuvier"]
        XCTAssertTrue(area.waitForExistence(timeout: 5))
        area.tap()
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'map-area-'"))
                .firstMatch
                .waitForExistence(timeout: 15)
        )
        let locationControl = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "identifier IN %@",
                    ["map-user-location-button", "map-location-permission-button"]
                )
            )
            .firstMatch
        XCTAssertTrue(
            locationControl.waitForExistence(timeout: 5),
            "The map should expose either location permission or recentering."
        )
    }

    @MainActor
    func testPresentsRouteDetails() throws {
        let app = launchApp(appearance: "light")
        app.buttons["map-library-button"].tap()
        let row = app.buttons["library-route-marie-rose"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        XCTAssertTrue(
            app.staticTexts["route-detail-name"].waitForExistence(timeout: 5)
        )
        XCTAssertEqual(app.staticTexts["route-detail-name"].label, "La Marie-Rose")
        XCTAssertEqual(app.staticTexts["route-detail-grade"].label, "6A")
        XCTAssertEqual(
            app.staticTexts["route-detail-discipline"].label,
            "Bouldering"
        )
        let grabber = app.buttons["library-grabber"]
        grabber.tap()
        XCTAssertTrue(app.staticTexts["route-detail-description"].exists)
        XCTAssertFalse(app.staticTexts["route-detail-location"].exists)
        XCTAssertEqual(app.staticTexts.matching(identifier: "Overhang").count, 1)
        let showArea = app.buttons["route-show-area"]
        XCTAssertTrue(showArea.waitForExistence(timeout: 6))
        showArea.tap()
        XCTAssertEqual(grabber.value as? String, "Collapsed")
        XCTAssertEqual(app.staticTexts["route-detail-name"].label, "La Marie-Rose")
        app.buttons["library-route-back"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    @MainActor
    func testRequiresAuthenticationBeforeAppAccess() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-signed-out")
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["authentication-screen"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.buttons["authentication-create-account"].exists)
        XCTAssertTrue(app.buttons["authentication-sign-in"].exists)
        XCTAssertTrue(app.buttons["authentication-apple"].exists)
        XCTAssertTrue(app.buttons["authentication-google"].exists)
        XCTAssertFalse(app.buttons["authentication-submit"].exists)
        XCTAssertFalse(app.buttons["map-search-button"].exists)
    }

    @MainActor
    func testRestoresAuthenticationAndShowsMainNavigation() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-authenticated")
        app.launch()

        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["map-library-button"].exists)
        XCTAssertTrue(app.buttons["map-profile-button"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    @MainActor
    func testSignsInWithGoogle() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-signed-out")
        app.launch()

        XCTAssertTrue(app.buttons["authentication-google"].waitForExistence(timeout: 5))
        app.buttons["authentication-google"].tap()

        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    @MainActor
    func testSignsInWithApple() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-signed-out")
        app.launch()

        XCTAssertTrue(app.buttons["authentication-apple"].waitForExistence(timeout: 5))
        app.buttons["authentication-apple"].tap()

        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    @MainActor
    func testSignsOutFromProfile() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-authenticated")
        app.launch()

        XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 5))
        app.buttons["map-profile-button"].tap()
        app.buttons["profile-grabber"].tap()

        // Sign out sits above Version and can be partly below the bottom edge.
        app.collectionViews.firstMatch.swipeUp()
        let signOut = app.buttons["profile-sign-out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        XCTAssertTrue(signOut.isHittable)
        signOut.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["authentication-screen"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.buttons["map-search-button"].exists)
    }

    @MainActor
    func testOpensDownloadedAreaManagement() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-test-authenticated")
        app.launch()

        XCTAssertTrue(app.buttons["map-profile-button"].waitForExistence(timeout: 5))
        app.buttons["map-profile-button"].tap()
        app.buttons["profile-grabber"].tap()
        XCTAssertTrue(app.buttons["profile-downloads"].waitForExistence(timeout: 5))
        app.buttons["profile-downloads"].tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["downloaded-areas-screen"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.buttons["profile-close"].exists)
        app.buttons["downloads-back"].tap()
        XCTAssertTrue(app.buttons["profile-close"].waitForExistence(timeout: 5))
    }
}
