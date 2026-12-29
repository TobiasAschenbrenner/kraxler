import XCTest

extension XCTestCase {
    @MainActor
    func waitForStablePosition(of element: XCUIElement) {
        var previousPosition: CGFloat?
        expectation(for: NSPredicate { _, _ in
            guard element.exists else { return false }
            let position = element.frame.minY
            defer { previousPosition = position }
            guard let previousPosition else { return false }
            return abs(position - previousPosition) < 0.5
        }, evaluatedWith: element)
        waitForExpectations(timeout: 12)
    }

    @MainActor
    func assertCollapsedCardInsets(
        _ panel: XCUIElement, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(panel.frame.minX, app.frame.minX + 8, accuracy: 1, file: file, line: line)
        XCTAssertEqual(panel.frame.maxX, app.frame.maxX - 8, accuracy: 1, file: file, line: line)
    }

    @MainActor
    func assertCardButton(
        _ button: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(button.isHittable, file: file, line: line)
        XCTAssertEqual(button.frame.width, 48, accuracy: 1, file: file, line: line)
        XCTAssertEqual(button.frame.height, 48, accuracy: 1, file: file, line: line)
    }

    @MainActor
    func assertRouteHeader(in app: XCUIApplication, origin: String) {
        let back = app.buttons[origin + "-route-back"]
        let close = app.buttons[origin + "-route-close"]
        assertCardButton(back)
        assertCardButton(close)
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        let margin: CGFloat = grabber.value as? String == "Expanded" ? 20 : 28
        XCTAssertEqual(back.frame.minX, app.frame.minX + margin, accuracy: 1)
        XCTAssertEqual(close.frame.maxX, app.frame.maxX - margin, accuracy: 1)
        XCTAssertEqual(back.frame.midY, close.frame.midY, accuracy: 1)
    }
}
