import Foundation
@testable import HeedCore
import Testing

/// When a collapsed rail's flyout opens and closes under the pointer, driven with an injected clock.
struct HoverFlyoutTests {
    typealias Hover = HoverFlyout<String>

    @Test func restingOnAGlyphOpensItAfterTheIntentDelay() {
        var hover = Hover()
        hover.enterGlyph("a", at: 10)
        #expect(hover.open == nil)
        #expect(hover.deadline == 10 + Hover.openDelay)
        var moved = hover.tick(at: 10 + Hover.openDelay - 0.01)
        #expect(!moved)
        moved = hover.tick(at: 10 + Hover.openDelay)
        #expect(moved)
        #expect(hover.open == "a")
        #expect(!hover.pinned)
    }

    @Test func aPointerCrossingTheStripOpensNothing() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.leaveGlyph("a", at: 0.05)
        hover.enterGlyph("b", at: 0.05)
        hover.leaveGlyph("b", at: 0.10)
        let moved = hover.tick(at: 5)
        #expect(!moved)
        #expect(hover.open == nil)
        #expect(hover.deadline == nil)
    }

    @Test func anotherGlyphSwitchesAtOnceWhileAFlyoutIsOpen() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.leaveGlyph("a", at: 1)
        hover.enterGlyph("b", at: 1.05)
        #expect(hover.open == "b", "no delay to switch")
        let moved = hover.tick(at: 100)
        #expect(!moved)
        #expect(hover.open == "b", "the close it had started was cancelled")
    }

    @Test func leavingClosesAfterTheDelay() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.leaveGlyph("a", at: 2)
        var moved = hover.tick(at: 2 + Hover.closeDelay - 0.01)
        #expect(!moved)
        #expect(hover.open == "a")
        moved = hover.tick(at: 2 + Hover.closeDelay)
        #expect(moved)
        #expect(hover.open == nil)
    }

    @Test func crossingFromTheGlyphIntoTheFlyoutKeepsItOpen() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.leaveGlyph("a", at: 2)
        // The gap between glyph and flyout takes 0.2 s: inside the grace.
        hover.enterFlyout(at: 2.2)
        var moved = hover.tick(at: 50)
        #expect(!moved)
        #expect(hover.open == "a")
        hover.leaveFlyout(at: 60)
        moved = hover.tick(at: 60 + Hover.closeDelay)
        #expect(moved)
        #expect(hover.open == nil)
    }

    @Test func comingBackToTheGlyphCancelsTheClose() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.leaveGlyph("a", at: 2)
        hover.enterGlyph("a", at: 2.1)
        let moved = hover.tick(at: 9)
        #expect(!moved)
        #expect(hover.open == "a")
    }

    @Test func leavingTheGlyphWhileOverTheFlyoutDoesNotClose() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.enterFlyout(at: 1.5)
        hover.leaveGlyph("a", at: 1.6)
        #expect(hover.deadline == nil)
        let moved = hover.tick(at: 30)
        #expect(!moved)
    }

    @Test func aClickPinsAndAPinnedFlyoutIgnoresLeaving() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.tick(at: 1)
        hover.click("a")
        #expect(hover.pinned && hover.open == "a")
        hover.leaveGlyph("a", at: 2)
        #expect(hover.deadline == nil)
        let moved = hover.tick(at: 99)
        #expect(!moved)
        #expect(hover.open == "a")
        hover.dismiss()
        #expect(hover.open == nil && !hover.pinned)
    }

    @Test func aClickOnAGlyphThatIsNotOpenOpensItPinned() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.click("a")
        #expect(hover.open == "a" && hover.pinned)
        #expect(hover.deadline == nil, "the intent timer is moot")
    }

    @Test func aSecondClickOnThePinnedGlyphClosesIt() {
        var hover = Hover()
        hover.click("a")
        hover.click("a")
        #expect(hover.open == nil && !hover.pinned)
    }

    @Test func aPinnedFlyoutStaysPinnedWhenAnotherGlyphTakesOver() {
        var hover = Hover()
        hover.click("a")
        hover.enterGlyph("b", at: 0)
        #expect(hover.open == "b" && hover.pinned)
    }

    @Test func aFlyoutTheKeyboardOpenedIsPinned() {
        var hover = Hover()
        hover.adopt("a")
        #expect(hover.open == "a" && hover.pinned)
        hover.enterGlyph("a", at: 0)
        hover.leaveGlyph("a", at: 1)
        let moved = hover.tick(at: 50)
        #expect(!moved)
        hover.adopt(nil)
        #expect(hover.open == nil && !hover.pinned)
    }

    @Test func leavingBeforeTheIntentElapsesCancelsTheOpen() {
        var hover = Hover()
        hover.enterGlyph("a", at: 0)
        hover.leaveGlyph("a", at: 0.05)
        let moved = hover.tick(at: 1)
        #expect(!moved)
        #expect(hover.open == nil)
    }
}
