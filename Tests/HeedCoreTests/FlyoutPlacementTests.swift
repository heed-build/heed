import CoreGraphics
@testable import HeedCore
import Testing

struct FlyoutPlacementTests {
    private let container = CGSize(width: 1000, height: 700)
    private let size = CGSize(width: 360, height: 300)

    @Test func theStripFlyoutGrowsLeftwardFromTheGlyphWithTheGap() {
        let glyph = CGRect(x: 960, y: 100, width: 28, height: 28)
        let frame = FlyoutPlacement.frame(anchor: glyph, size: size, container: container, side: .before)
        #expect(Double(frame.maxX) == Double(glyph.minX) - FlyoutPlacement.gap)
        #expect(Double(frame.minY) == Double(glyph.minY) - FlyoutPlacement.leadIn)
        #expect(frame.minY <= glyph.midY && glyph.midY <= frame.maxY, "level with the glyph")
    }

    @Test func theRailFlyoutGrowsRightwardFromTheTile() {
        let tile = CGRect(x: 4, y: 200, width: 44, height: 54)
        let frame = FlyoutPlacement.frame(anchor: tile, size: size, container: container, side: .after)
        #expect(Double(frame.minX) == Double(tile.maxX) + FlyoutPlacement.gap)
    }

    @Test func thePillPopoverHangsUnderThePillAlignedToItsLeadingEdge() {
        let pill = CGRect(x: 90, y: 20, width: 300, height: 44)
        let frame = FlyoutPlacement.frame(anchor: pill, size: size, container: container, side: .below)
        #expect(frame.minX == pill.minX && frame.minY == pill.maxY + FlyoutPlacement.gap)
    }

    @Test func aFlyoutIsKeptInsideTheContainer() {
        let low = CGRect(x: 960, y: 680, width: 28, height: 28)
        let frame = FlyoutPlacement.frame(anchor: low, size: size, container: container, side: .before)
        #expect(frame.maxY == container.height - 6, "pushed up off the bottom")
        let high = CGRect(x: 960, y: 0, width: 28, height: 28)
        #expect(FlyoutPlacement.frame(anchor: high, size: size, container: container, side: .before).minY == 6)
        let far = CGRect(x: 100, y: 100, width: 28, height: 28)
        #expect(FlyoutPlacement.frame(anchor: far, size: size, container: container, side: .before).minX == 6)
    }

    @Test func theNotchPointsAtTheAnchorsCentre() {
        let glyph = CGRect(x: 960, y: 100, width: 28, height: 28)
        let frame = FlyoutPlacement.frame(anchor: glyph, size: size, container: container, side: .before)
        #expect(FlyoutPlacement.notch(anchor: glyph, frame: frame, side: .before) == 26)
    }

    @Test func aContainerSmallerThanTheFlyoutPinsTheNearEdge() {
        let frame = FlyoutPlacement.frame(
            anchor: CGRect(x: 200, y: 50, width: 28, height: 28), size: size, container: CGSize(
                width: 300,
                height: 200
            ),
            side: .before
        )
        #expect(frame.minX == 6 && frame.minY == 6)
    }

    @Test func roomBelowIsWhatIsLeftToTheBottomMargin() {
        #expect(FlyoutPlacement.room(below: 100, container: container) == 594)
        #expect(FlyoutPlacement.room(below: 900, container: container) == 0)
    }
}
