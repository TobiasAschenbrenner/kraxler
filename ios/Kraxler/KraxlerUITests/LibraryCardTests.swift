import XCTest

@MainActor
final class LibraryCardTests: XCTestCase {
    func testRemovingLastTickKeepsDetailOpenUntilBack() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark")
        app.buttons["map-library-button"].tap()
        let entry = app.buttons["library-route-marie-rose"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertFalse(entry.label.contains("Saved"))
        XCTAssertFalse(entry.label.contains("Ticked"))

        let picker = app.segmentedControls.firstMatch
        let list = app.collectionViews.firstMatch
        XCTAssertGreaterThanOrEqual(list.frame.minY - picker.frame.maxY, 12)
        picker.buttons["Ticked"].tap()
        entry.tap()

        let tick = app.buttons["route-tick-button"]
        XCTAssertTrue(tick.waitForExistence(timeout: 5))
        XCTAssertEqual(tick.value as? String, "Selected")
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Not selected")
        XCTAssertEqual(app.buttons["route-save-button"].value as? String, "Selected")
        app.buttons["library-route-back"].tap()
        XCTAssertTrue(app.staticTexts["No ticked routes"].waitForExistence(timeout: 5))
        picker.buttons["Saved"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        app.buttons["library-close"].tap()

        _ = openCuvierFromSearch(in: app)
        let areaRow = app.buttons["route-link-marie-rose"]
        XCTAssertTrue(areaRow.label.contains("Saved"))
        XCTAssertFalse(areaRow.label.contains("Ticked"))
        areaRow.tap()
        let save = app.buttons["route-save-button"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertEqual(save.value as? String, "Not selected")
        app.buttons["area-route-close"].tap()

        app.buttons["map-library-button"].tap()
        XCTAssertTrue(app.buttons["library-route-scampi-fritti"].waitForExistence(timeout: 5))
        XCTAssertFalse(entry.exists)
    }
}
