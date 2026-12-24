import XCTest

@MainActor
final class LibraryRestorationTests: XCTestCase {
    func testLibraryIsPopulatedOnLaunchRelaunchAndSignIn() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated"]
        app.launch()
        checkBothSections(in: app)

        app.terminate()
        app.launch()
        checkBothSections(in: app)

        app.buttons["map-profile-button"].tap()
        app.buttons["profile-grabber"].tap()
        app.collectionViews.firstMatch.swipeUp()
        let signOut = app.buttons["profile-sign-out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        signOut.tap()
        let signIn = app.buttons["authentication-google"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        signIn.tap()
        checkBothSections(in: app)
    }

    private func checkBothSections(in app: XCUIApplication) {
        let library = app.buttons["map-library-button"]
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()

        let both = app.buttons["library-route-marie-rose"]
        let savedOnly = app.buttons["library-route-scampi-fritti"]
        XCTAssertTrue(both.waitForExistence(timeout: 5))
        XCTAssertTrue(savedOnly.exists)

        app.segmentedControls.buttons["Ticked"].tap()
        XCTAssertTrue(both.exists)
        XCTAssertTrue(savedOnly.waitForNonExistence(timeout: 3))
        app.buttons["library-close"].tap()
        XCTAssertTrue(library.waitForExistence(timeout: 5))
    }
}
