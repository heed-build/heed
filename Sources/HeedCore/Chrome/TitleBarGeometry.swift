import Foundation

/// Where the top bar puts things: its height, the window's three buttons (close, minimise, zoom) and the tabs after
/// them. Pure numbers, so the app only applies them. Points; y grows upward from the bottom of the bar, as in the
/// titlebar view the buttons live in.
public enum TitleBarGeometry {
    /// The bar's height: the switcher with a gutter above and below it (`Gutters`), so the islands under the bar sit
    /// a gutter from the switcher and the switcher a gutter from the window's top.
    public static let barHeight: Double = Gutters.barHeight
    /// The traffic lights' diameter.
    public static let buttonDiameter: Double = 14
    /// From one button's left edge to the next's: the system's own spacing.
    public static let buttonPitch: Double = 20
    /// From the window's left edge to the close button.
    public static let buttonLeading: Double = 20
    /// Between the last button and the first tab.
    public static let tabGap: Double = 14
    /// From the window's left edge to the first tab where there are no buttons (full screen).
    public static let fullScreenLeading: Double = 12

    /// The bottom-left corner of button `index` (0 close, 1 minimise, 2 zoom) in a titlebar view `barHeight` high:
    /// centred on the bar's centre line, which is the tab pills' too.
    public static func buttonOrigin(_ index: Int) -> (x: Double, y: Double) {
        (buttonLeading + Double(index) * buttonPitch, (barHeight - buttonDiameter) / 2)
    }

    /// Where the first tab starts, from the window's left edge. In full screen macOS hides the buttons and the tabs
    /// close up, leaving no gap.
    public static func tabsLeading(fullScreen: Bool) -> Double {
        fullScreen ? fullScreenLeading : buttonOrigin(2).x + buttonDiameter + tabGap
    }

    /// The titlebar view's frame in a window `windowHeight` high: the bar's height, flush with the top.
    public static func titlebarFrame(
        windowWidth: Double,
        windowHeight: Double
    ) -> (x: Double, y: Double, width: Double, height: Double) {
        (0, windowHeight - barHeight, windowWidth, barHeight)
    }

    /// Where Zen's button goes in the title strip (`zen.quiet`, zQ).
    public enum ZenButton: Equatable, Sendable {
        /// A 28 pt button left of the needs-you pill.
        case inline
        /// Folded, with the pin, into one `⋯` menu where the pin stood (the row keeps its width).
        case overflow
        /// No room for another control: the row of five view tabs fills it. zQ, the Zen menu and the palette stay.
        case none
    }

    /// The width a row of view tabs needs beside the needs-you pill, the cog and a Zen button.
    public static let zenRowFrom: Double = 900
    /// The width under which the switcher's row folds the Zen button and the pin into the overflow.
    public static let zenInlineFrom: Double = 460

    public static func zenButton(width: Double, tabsAreRow: Bool) -> ZenButton {
        if tabsAreRow { return width >= zenRowFrom ? .inline : .none }
        return width >= zenInlineFrom ? .inline : .overflow
    }

    // MARK: What the slot has to fit between

    /// Where the left controls end, from the window's left edge: the traffic lights, then the row of view tabs or the
    /// narrow switcher (estimates a little wide, like `StatusBarMetrics`).
    public static func leftEnd(tabsAreRow: Bool, fullScreen: Bool, pill: Double? = nil) -> Double {
        tabsLeading(fullScreen: fullScreen) - 6 + (tabsAreRow ? 576 : (pill ?? 136)) + 6
    }

    /// What the right controls take from the window's right edge in: the cog, the needs-you pill (its words only at
    /// Full), the reminders, Zen, the pin and the `⋯`, each with the gap before it.
    public static func rightWidth(
        compact: Bool, needsPill: Bool, reminders: Int, zenInline: Bool, pinInline: Bool, overflow: Bool
    ) -> Double {
        var width = 6.0 + 10 + 38
        if needsPill { width += (compact ? 64 : 150) + 14 }
        width += Double(reminders) * ((compact ? 60 : 150) + 14)
        if zenInline { width += 34 }
        if pinInline { width += 34 }
        if overflow { width += 34 }
        return width
    }

    /// The `⋯` button with the gap before it.
    public static let overflowWidth = 34.0
}
