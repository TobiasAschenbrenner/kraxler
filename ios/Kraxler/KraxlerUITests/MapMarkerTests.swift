import XCTest

@MainActor
final class MapMarkerTests: XCTestCase {
    func testFanExpandsAndRoutesOpenOnlyTheirOwnSelection() {
        let app = focusOnCuvier(arguments: ["-ui-test-markers"])
        func pin(_ id: String) -> XCUIElement {
            app.descendants(matching: .any)[id].firstMatch
        }

        let fan = pin("map-area-group-cuvier")
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        let fanSize = fan.frame.width
        XCTAssertTrue(fan.label.contains("2 climbing areas"))
        XCTAssertEqual(fan.frame.width, 48, accuracy: 1)
        for (side, count) in [("west", 5), ("east", 12)] {
            let group = pin("map-area-group-\(side)-0")
            XCTAssertTrue(group.waitForExistence(timeout: 5))
            XCTAssertEqual(group.label, "\(count) climbing areas")
            XCTAssertEqual(group.frame.width, fanSize, accuracy: 1)
        }
        capture("Area fan")
        fan.tap()
        let area = pin("map-area-cuvier")
        XCTAssertTrue(area.waitForExistence(timeout: 8))
        XCTAssertTrue(pin("map-area-neighbor").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["area-detail-close"].exists)
        capture("Expanded area pins")
        area.pinch(withScale: 2, velocity: 1.5)
        let single = pin("map-route-marie-rose")
        let stack = pin("map-route-group-dalle-marbre")
        XCTAssertTrue(stack.waitForExistence(timeout: 8))
        XCTAssertTrue(single.waitForExistence(timeout: 5))
        XCTAssertEqual(single.frame.width, fanSize, accuracy: 1)
        XCTAssertEqual(stack.label, "3 routes")
        XCTAssertTrue(single.label.contains("6A"))
        capture("Single and stacked route dots")

        stack.tap()
        let groupClose = app.buttons["route-group-close"]
        XCTAssertTrue(groupClose.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["La Marie-Rose"].exists)
        let row = app.buttons["open-route-dernier-jeu"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("Three route list")
        row.tap()
        let back = app.buttons["map-route-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(groupClose.waitForExistence(timeout: 5))
        groupClose.tap()
        XCTAssertTrue(groupClose.waitForNonExistence(timeout: 5))

        single.tap()
        XCTAssertTrue(app.buttons["map-route-close"].waitForExistence(timeout: 5))
        XCTAssertFalse(back.exists)
        XCTAssertTrue(app.staticTexts["La Marie-Rose"].waitForExistence(timeout: 5))
        capture("Single route card")
    }

    func testDeepZoomCentersOffCenterFanAndKeepsAllThreePinsReachable() {
        continueAfterFailure = false
        let app = launchApp(appearance: "dark", extra: ["-ui-test-deep-fan"])
        let pins = app.descendants(matching: .any)
        let fan = pins["map-area-group-deep-0"].firstMatch
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        XCTAssertEqual(fan.label, "3 climbing areas")
        XCTAssertGreaterThan(fan.frame.midX, app.frame.midX + 80)
        XCTAssertGreaterThan(fan.frame.midY, app.frame.midY + 120)
        capture("Three areas near lower right")
        fan.tap()

        let members = (0..<3).map { pins["map-area-deep-\($0)"].firstMatch }
        for pin in members { XCTAssertTrue(pin.waitForExistence(timeout: 5)) }
        waitForStablePosition(of: members[1])
        for pin in members {
            XCTAssertTrue(app.frame.insetBy(dx: 30, dy: 70).contains(pin.frame))
            XCTAssertTrue(pin.isHittable)
        }
        XCTAssertEqual(members[1].frame.midX, app.frame.midX, accuracy: 5)
        // The map centers in the safe area, a little below the physical
        // midpoint on phones with a sensor housing.
        XCTAssertEqual(members[1].frame.midY, app.frame.midY, accuracy: 24)
        capture("All three areas after deep zoom")
    }

    func testSwitchingAreaPinsKeepsTheCardInPlaceAndReplacesRoutes() {
        let app = focusOnCuvier(arguments: ["-ui-test-markers"])
        let pins = app.descendants(matching: .any)
        let fan = pins["map-area-group-cuvier"].firstMatch
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        // Move the fan off center before expanding it.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.40))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)),
                    withVelocity: .slow, thenHoldForDuration: 0.4)

        waitForStablePosition(of: fan)
        let fanY = fan.frame.midY
        XCTAssertLessThan(fanY, app.frame.midY - 50)
        fan.tap()
        let cuvier = pins["map-area-cuvier"].firstMatch
        let neighbor = pins["map-area-neighbor"].firstMatch
        XCTAssertTrue(cuvier.waitForExistence(timeout: 5))
        XCTAssertTrue(neighbor.waitForExistence(timeout: 5))
        waitForStablePosition(of: cuvier)
        let middle = cuvier.frame.union(neighbor.frame)
        XCTAssertEqual(middle.midY, app.frame.midY, accuracy: 24)
        XCTAssertEqual(middle.midX, app.frame.midX, accuracy: 5)

        let title = app.staticTexts["area-detail-name"]
        let route = app.buttons["route-link-marie-rose"]
        cuvier.tap()
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        let top = title.frame.minY
        neighbor.tap()
        XCTAssertTrue(app.staticTexts["No routes yet"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(route.exists)
        XCTAssertEqual(title.label, "neighbor")
        XCTAssertEqual(title.frame.minY, top, accuracy: 1)
        cuvier.tap()
        XCTAssertTrue(route.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Cuvier")
        XCTAssertEqual(title.frame.minY, top, accuracy: 1)
        XCTAssertFalse(app.staticTexts["No routes yet"].exists)
    }

    func testPinRemainsVisibleNearTheLeftEdge() {
        let app = focusOnCuvier(arguments: [])
        let pin = app.descendants(matching: .any)["map-area-cuvier"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 8))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.42))
        let end = start.withOffset(CGVector(dx: 12 - pin.frame.midX, dy: 0))
        start.press(forDuration: 0.12, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.55)
        capture("Area at left edge")
        XCTAssertTrue(pin.waitForExistence(timeout: 3))
        XCTAssertLessThan(pin.frame.midX, 28)
        XCTAssertTrue(pin.isHittable)
        pin.tap()
        XCTAssertTrue(app.buttons["area-detail-close"].waitForExistence(timeout: 5))
    }

    private func focusOnCuvier(arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authenticated"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["map-search-button"].waitForExistence(timeout: 12))
        app.buttons["map-search-button"].tap()
        let field = app.textFields["map-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("cuvier\n")
        let result = app.buttons["search-area-cuvier"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        return app
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
