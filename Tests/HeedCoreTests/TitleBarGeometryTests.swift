@testable import HeedCore
import Testing

@Suite("The top bar's geometry")
struct TitleBarGeometryTests {
    @Test("the buttons sit on the bar's centre line, 20 points in, a system pitch apart")
    func buttons() {
        let origins = (0 ..< 3).map(TitleBarGeometry.buttonOrigin)
        #expect(origins.map(\.x) == [20, 40, 60])
        for origin in origins {
            // Centre of the button == centre of the bar.
            #expect(origin.y + TitleBarGeometry.buttonDiameter / 2 == TitleBarGeometry.barHeight / 2)
        }
    }

    @Test("the bar is the switcher and a gutter above and below it")
    func height() {
        #expect(TitleBarGeometry.barHeight == 50)
    }

    @Test("the tabs start after the last button, and with no buttons in full screen they close up")
    func tabs() {
        let last = TitleBarGeometry.buttonOrigin(2).x + TitleBarGeometry.buttonDiameter
        #expect(TitleBarGeometry.tabsLeading(fullScreen: false) == last + TitleBarGeometry.tabGap)
        #expect(TitleBarGeometry.tabsLeading(fullScreen: true) == TitleBarGeometry.fullScreenLeading)
        #expect(TitleBarGeometry.tabsLeading(fullScreen: true) < TitleBarGeometry.buttonLeading)
    }

    @Test("the titlebar frame is flush with the window's top")
    func frame() {
        let frame = TitleBarGeometry.titlebarFrame(windowWidth: 1440, windowHeight: 900)
        #expect(frame.y + frame.height == 900)
        #expect(frame.height == 50)
        #expect(frame.width == 1440)
    }
}
