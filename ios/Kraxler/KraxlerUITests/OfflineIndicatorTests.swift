import XCTest

final class OfflineIndicatorTests: XCTestCase {
    @MainActor
    func testDelayedIndicatorDownloadedRoutesAndRecoveryInBothAppearances() {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-test-authenticated", "-ui-test-offline", "-appAppearance",
                appearance,
            ]
            app.launch()
            XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 10))
            let indicator = app.descendants(matching: .any)["map-offline-indicator"].firstMatch
            XCTAssertFalse(app.staticTexts["Areas unavailable"].exists)
            XCTAssertTrue(indicator.waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["Loading areas"].exists)
            let scale = app.descendants(matching: .any)["map-scale"].firstMatch
            XCTAssertTrue(scale.exists)
            // Existence can precede the end of the glass presentation animation.
            expectation(for: NSPredicate { _, _ in
                abs(indicator.frame.minX - scale.frame.minX) <= 1
            }, evaluatedWith: indicator)
            waitForExpectations(timeout: 3)
            XCTAssertGreaterThanOrEqual(indicator.frame.minY, scale.frame.maxY)
            XCTAssertLessThan(indicator.frame.minY - scale.frame.maxY, 24)
            XCTAssertEqual(indicator.frame.minX, scale.frame.minX, accuracy: 1)
            XCTAssertLessThan(indicator.frame.height, 40)
            XCTAssertFalse(app.staticTexts["Areas unavailable"].exists)
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screenshot.name = "\(appearance)-compact-offline-indicator"
            screenshot.lifetime = .keepAlways
            add(screenshot)

            app.buttons["map-search-button"].tap()
            let search = app.textFields["map-search-field"]
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText("cuvier\n")
            let area = app.buttons["search-area-cuvier"]
            XCTAssertTrue(area.waitForExistence(timeout: 5))
            app.buttons["map-search-grabber"].tap()
            waitForStablePosition(of: area)
            area.tap()
            let route = app.buttons["route-link-marie-rose"]
            XCTAssertTrue(route.waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["Available offline"].exists)
            let cloud = app.buttons["offline-download-menu"]
            XCTAssertTrue(cloud.waitForExistence(timeout: 3))
            XCTAssertEqual(cloud.value as? String, "Available offline")
            XCTAssertTrue(indicator.exists)
            route.tap()
            XCTAssertTrue(app.staticTexts["route-detail-name"].waitForExistence(timeout: 5))
            let localImage = app.buttons.matching(
                NSPredicate(format: "value == %@", "Available offline")
            ).firstMatch
            for _ in 0..<3 {
                if localImage.exists && localImage.isHittable { break }
                app.scrollViews.firstMatch.swipeUp()
            }
            XCTAssertTrue(localImage.waitForExistence(timeout: 5))
            XCTAssertTrue(localImage.isHittable)
            XCTAssertFalse(app.staticTexts["Topo unavailable"].exists)
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = "\(appearance)-downloaded-topo-from-disk"
            photo.lifetime = .keepAlways
            add(photo)
            localImage.tap()
            let closeViewer = app.buttons["topo-viewer-close"]
            XCTAssertTrue(closeViewer.waitForExistence(timeout: 4))
            closeViewer.tap()
            XCTAssertTrue(localImage.waitForExistence(timeout: 4))
            app.buttons["area-route-back"].tap()
            app.buttons["area-detail-close"].tap()
            reconnectOfflineFixture(app)
            XCTAssertTrue(indicator.waitForNonExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["Areas unavailable"].exists)
            app.terminate()
        }
    }
}
