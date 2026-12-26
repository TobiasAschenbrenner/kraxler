import SwiftUI
import Testing
@testable import Kraxler

@MainActor
struct AreaHeaderScrollTests {
    private func position(_ distance: CGFloat, height: CGFloat = 1100) -> AreaHeaderScroll.Position {
        .init(ScrollGeometry(
            contentOffset: CGPoint(x: 0, y: distance - 180),
            contentSize: CGSize(width: 430, height: height),
            contentInsets: EdgeInsets(top: 180, leading: 0, bottom: 0, trailing: 0),
            containerSize: CGSize(width: 430, height: 800)
        ))
    }

    @Test func dragThroughHandoffAndReverseWithoutFlicker() {
        let header = AreaHeaderScroll()
        header.update(position(18), reduceMotion: false)
        #expect(header.distance == 18)
        #expect(!header.compact)
        header.update(position(36), reduceMotion: false)
        #expect(header.compact)
        header.update(position(33), reduceMotion: false)
        #expect(header.compact)
        header.update(position(28), reduceMotion: false)
        #expect(!header.compact)
        #expect(position(195) == position(370))
    }

    @Test func bounceShortListsAndHalfCardsShowTheExpandedTitle() {
        let header = AreaHeaderScroll()
        header.update(position(-15), reduceMotion: true)
        #expect(header.distance == 0)
        header.update(position(90, height: 650), reduceMotion: true)
        #expect(!header.compact)
        #expect(header.distance == 0)
        header.update(position(90), reduceMotion: true)
        #expect(header.compact)
        header.reset()
        #expect(!header.compact)
        #expect(header.distance == 0)
    }
}
