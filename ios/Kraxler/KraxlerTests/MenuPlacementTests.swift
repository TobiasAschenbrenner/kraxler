import CoreGraphics
import Testing
@testable import Kraxler

struct MenuPlacementTests {
    @MainActor
    @Test func eightPointsFromEitherEdgeOfThePressedControl() {
        let bounds = CGRect(x: 0, y: 0, width: 48, height: 48)
        func point(above: CGFloat, below: CGFloat, last: Bool = false) -> CGPoint {
            MenuPlacement.attachment(in: bounds, diameter: CardMenuAnchor.row.diameter, below: below, above: above,
                                     preferAbove: last, menuHeight: 112)
        }
        #expect(point(above: 50, below: 500) == CGPoint(x: 24, y: 48))
        #expect(point(above: 250, below: 250) == CGPoint(x: 24, y: 48))
        #expect(point(above: 250, below: 250, last: true) == CGPoint(x: 24, y: 0))
        #expect(point(above: 500, below: 40) == CGPoint(x: 24, y: 0))
        #expect(point(above: 20, below: 500, last: true) == CGPoint(x: 24, y: 48))
    }
}
