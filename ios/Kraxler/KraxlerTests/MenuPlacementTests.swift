import Testing
import UIKit
@testable import Kraxler

@MainActor
struct MenuPlacementTests {
    @Test(arguments: [CardMenuAnchor.row, .camera, .area])
    func nativeMenuStartsAtCenterAndKeepsTheEntireHitArea(_ anchor: CardMenuAnchor) {
        let target = CardMenuTarget(anchor: anchor)
        let side = anchor.targetSize
        target.frame = CGRect(x: 0, y: 0, width: side, height: side)
        target.layoutIfNeeded()

        let source = target.button
        #expect(source.showsMenuAsPrimaryAction)
        #expect(source.frame.midX == side / 2)
        #expect(source.frame.midY == side / 2)
        #expect(source.frame.width == (anchor == .area ? 56 : 32))
        #expect(source.frame.width == source.frame.height)
        #expect(side >= 48)
        #expect(target.hitTest(CGPoint(x: 1, y: side / 2), with: nil) === source)
        #expect(target.hitTest(CGPoint(x: side, y: side / 2), with: nil) == nil)
    }
}
