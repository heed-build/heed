import Testing

@testable import HeedCore

@Suite("Terminal visibility")
struct TerminalVisibilityTests {
    @Test("a pane in a visible window of a shown app is visible")
    func visible() {
        #expect(TerminalVisibility.isVisible(attached: true, windowVisible: true, minimized: false, appHidden: false))
    }

    @Test("each reason alone hides the pane")
    func eachReasonHides() {
        #expect(!TerminalVisibility.isVisible(attached: false, windowVisible: true, minimized: false, appHidden: false))
        #expect(!TerminalVisibility.isVisible(attached: true, windowVisible: false, minimized: false, appHidden: false))
        #expect(!TerminalVisibility.isVisible(attached: true, windowVisible: true, minimized: true, appHidden: false))
        #expect(!TerminalVisibility.isVisible(attached: true, windowVisible: true, minimized: false, appHidden: true))
    }

    @Test("only one combination of the four facts is visible")
    func exhaustive() {
        var visible = 0
        for bits in 0 ..< 16 {
            let on = TerminalVisibility.isVisible(
                attached: bits & 1 != 0, windowVisible: bits & 2 != 0, minimized: bits & 4 != 0,
                appHidden: bits & 8 != 0
            )
            if on { visible += 1 }
        }
        #expect(visible == 1)
    }
}
