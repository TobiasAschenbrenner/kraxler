import XCTest

@MainActor
final class MapMarkerTests: XCTestCase {
    func testFanExpandsAndRoutesOpenOnlyTheirOwnSelection() {
        let app = focusOnCuvier(arguments: ["-ui-test-markers", "-ui-test-large-fan"])
        func pin(_ id: String) -> XCUIElement {
            app.descendants(matching: .any)[id].firstMatch
        }

        let fan = pin("map-area-group-cuvier")
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        let fanSize = fan.frame.width
        XCTAssertTrue(fan.label.contains("2 climbing areas"))
        XCTAssertEqual(fan.frame.width, 48, accuracy: 1)
        for (side, count) in [("west", 349), ("east", 12)] {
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
        area.tap()
        let close = app.buttons["area-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let single = pin("map-route-marie-rose")
        let stack = pin("map-route-group-dalle-marbre")
        XCTAssertTrue(stack.waitForExistence(timeout: 8))
        XCTAssertTrue(single.waitForExistence(timeout: 5))
        XCTAssertEqual(single.frame.width, fanSize, accuracy: 1)
        XCTAssertEqual(stack.label, "3 routes")
        XCTAssertTrue(single.label.contains("6A"))
        let areaRow = app.buttons["route-link-dernier-jeu"]
        XCTAssertTrue(areaRow.waitForExistence(timeout: 5))
        waitForStablePosition(of: areaRow)
        let areaRowFrame = areaRow.frame
        capture("Single and stacked route dots")

        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        stack.tap()
        let groupClose = app.buttons["route-group-close"]
        XCTAssertTrue(groupClose.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["La Marie-Rose"].exists)
        let row = app.buttons["open-route-dernier-jeu"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        waitForStablePosition(of: row)
        XCTAssertEqual(row.frame.minX, areaRowFrame.minX, accuracy: 1)
        XCTAssertEqual(row.frame.width, areaRowFrame.width, accuracy: 1)
        XCTAssertEqual(row.frame.height, areaRowFrame.height, accuracy: 1)
        let middle = app.buttons["open-route-scampi-fritti"]
        XCTAssertLessThan(row.frame.minY, middle.frame.minY)
        XCTAssertLessThan(middle.frame.minY, app.buttons["open-route-dalle-marbre"].frame.minY)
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
        let single = pins["map-route-marie-rose"].firstMatch
        XCTAssertTrue(single.waitForExistence(timeout: 8))
        waitForStablePosition(of: neighbor)
        neighbor.tap()
        XCTAssertTrue(app.staticTexts["No Routes Yet"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(route.exists)
        XCTAssertEqual(title.label, "neighbor")
        XCTAssertEqual(title.frame.minY, top, accuracy: 1)
        // Cuvier now has route dots in place of its original area pin.
        waitForStablePosition(of: single)
        single.tap()
        XCTAssertTrue(app.buttons["map-route-close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["No Routes Yet"].exists)
    }

    func testRouteGroupTitleCentersOnScrollAndReturnsToTheLeft() {
        let app = focusOnCuvier(arguments: ["-ui-test-markers", "-ui-test-long-marker-list"])
        let pins = app.descendants(matching: .any)
        for id in ["map-area-group-cuvier", "map-area-cuvier", "map-route-group-dalle-marbre"] {
            let pin = pins[id].firstMatch
            XCTAssertTrue(pin.waitForExistence(timeout: 8))
            waitForStablePosition(of: pin)
            pin.tap()
        }
        let grabber = app.buttons["route-group-grabber"]
        waitForStablePosition(of: grabber)
        grabber.swipeUp()
        let title = app.staticTexts["route-group-title"]
        waitForStablePosition(of: title)
        XCTAssertEqual(grabber.value as? String, "Expanded")
        let large = title.frame
        XCTAssertLessThan(large.midX, app.frame.midX)
        let close = app.buttons["route-group-close"]
        let originalClose = close.frame
        let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.55))
        func drag(_ points: CGFloat) {
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: points)),
                        withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        drag(-110)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertLessThan(title.frame.height, large.height)
        XCTAssertEqual(close.frame, originalClose)
        capture("Centered Routes header")
        assertCompactHeaderReturnsAfterShortPull(title, row: app.buttons["open-route-long-4"], in: app)
        drag(125)
        XCTAssertEqual(title.frame.minX, large.minX, accuracy: 1)
        XCTAssertEqual(title.frame.height, large.height, accuracy: 1)
        XCTAssertEqual(close.frame, originalClose)
    }

    func testShowOnMapCentersTheRouteAboveTheCard() {
        let app = focusOnCuvier(arguments: ["-ui-test-markers"])
        let pins = app.descendants(matching: .any)
        let fan = pins["map-area-group-cuvier"].firstMatch
        XCTAssertTrue(fan.waitForExistence(timeout: 8))
        fan.tap()
        let area = pins["map-area-cuvier"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 8))
        area.tap()
        let dot = pins["map-route-marie-rose"].firstMatch
        XCTAssertTrue(dot.waitForExistence(timeout: 8))
        waitForStablePosition(of: dot)
        XCTAssertLessThan(dot.frame.midX, app.frame.midX - 40)
        app.buttons["route-link-marie-rose"].tap()
        let action = app.buttons["route-show-area"]
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        XCTAssertEqual(action.label, "Show on Map")
        assertCardButton(action)
        capture("Route map action")
        action.tap()
        let centered = NSPredicate { _, _ in
            dot.exists && abs(dot.frame.midX - app.frame.midX) < 5
        }
        expectation(for: centered, evaluatedWith: dot)
        waitForExpectations(timeout: 6)
        XCTAssertLessThan(dot.frame.maxY, app.buttons["area-detail-grabber"].frame.minY)
        XCTAssertTrue(app.staticTexts["route-detail-name"].exists)
        capture("Selected start above route card")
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
