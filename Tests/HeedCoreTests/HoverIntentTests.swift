import HeedCore
import Testing

struct HoverIntentTests {
    @Test func theCardOpensItAfterTheOpenDelay() {
        var intent = HoverIntent()
        #expect(intent.delay(open: false) == nil)
        intent.set(.card, hot: true)
        #expect(intent.wantsOpen)
        #expect(intent.delay(open: false) == HoverIntent.openDelay)
        #expect(intent.delay(open: true) == nil)
    }

    @Test func movingFromTheCardToTheFlyoutKeepsItOpen() {
        var intent = HoverIntent()
        intent.set(.card, hot: true)
        intent.set(.flyout, hot: true)
        intent.set(.card, hot: false)
        #expect(intent.wantsOpen)
        #expect(intent.delay(open: true) == nil)
    }

    @Test func leavingBothClosesAfterTheCloseDelay() {
        var intent = HoverIntent()
        intent.set(.flyout, hot: true)
        intent.set(.flyout, hot: false)
        #expect(!intent.wantsOpen)
        #expect(intent.delay(open: true) == HoverIntent.closeDelay)
        #expect(intent.delay(open: false) == nil)
    }
}
