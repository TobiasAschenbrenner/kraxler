import SwiftUI
import Testing
@testable import Kraxler

struct AreaHeaderScrollTests {
    private func position(_ distance: CGFloat, inset: CGFloat, height: CGFloat = 1100) -> CardTitlePosition {
        let geometry = ScrollGeometry(
            contentOffset: CGPoint(x: 0, y: distance - inset),
            contentSize: CGSize(width: 430, height: height),
            contentInsets: EdgeInsets(top: inset, leading: 0, bottom: 0, trailing: 0),
            containerSize: CGSize(width: 430, height: 800)
        )
        return CardTitlePosition(geometry: geometry, centersTitle: true)
    }

    @Test(arguments: [CGFloat]([-15, 0, 6.5, 10, 35, 185]))
    func scrollingSummaryMatchesInsetSettingsTitle(distance: CGFloat) {
        let area = position(distance, inset: 0)
        let settings = position(distance, inset: 80)
        #expect(area == settings)
        #expect(area.compact == (distance >= CardTitlePosition.handoff))
        let expectedLift: CGFloat = min(CardTitlePosition.handoff, max(0, distance))
        #expect(area.lift == expectedLift)
    }

    @Test func shortScrollableListUsesSameHandoffInBothDirections() {
        let positions = [0.0, 9.0, 10.0, 12.0, 9.0, 0.0].map {
            position($0, inset: 0, height: 812).compact
        }
        #expect(positions == [false, false, true, true, false, false])
    }
}
