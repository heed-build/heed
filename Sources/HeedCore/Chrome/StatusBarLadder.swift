import Foundation

/// The status bar's two columns and what yields when the window narrows.
///
/// The bar is `[left] ... [right]`: a plain spacer between them, nothing to keep on the window's centre (the Run
/// split, the history glyph and the commands button moved to the title bar's slot, `ToolbarSlot`). `resolve` is the
/// ladder: the list of things that give way, in order, until the bar fits, cheapest to lose first (the design's
/// level b, `design-r2/toolbar-run`).
///
/// Pure: the view measures (or estimates, `StatusBarMetrics`) the two widths for a set of dropped steps and draws
/// what comes back.
public enum StatusBarLadder {
    /// One thing that gives way. Declared in the order the ladder applies them.
    public enum Step: Int, CaseIterable, Hashable, Sendable {
        /// The update's word; the dot stays.
        case updateText
        /// The diff's file count.
        case diffFiles
        /// The diff's proportion bar.
        case diffBar
        /// The PR number goes; its glyph stays.
        case prNumber
        /// The stepper's "of 14" becomes "/14".
        case stepperWords
        /// The folder name is cut to 128 pt.
        case folderTo128
        /// The repo's name; its tile stays.
        case repoName
        /// The notice's text, down to its glyph.
        case noticeText
        /// The hints' words; their keycaps stay.
        case hintWords
        /// The hints altogether.
        case hintKeys
        /// The stepper's j and k keycaps.
        case stepperKeys
        /// The sync's dirty dot.
        case dirtyDot
        /// The sync block.
        case sync
        /// The folder name is cut to 70 pt.
        case folderTo70
        /// The whole PR segment.
        case prSegment
        /// The diff block.
        case diff
        /// The right rail's summary gives up its review glyph, then its ports (the PR and the loose ends never go).
        case railReview
        case railPorts
        /// What the narrow windows give up last, so the mode and the rail's summary stay: the stepper and then the
        /// whole crumb (a session's folder, branch and PR).
        case stepper
        case crumb
        /// The update's dot: the one item that needs an action, so the last to go.
        case updateDot
    }

    /// The width of each column for a set of dropped steps.
    public struct Widths: Equatable, Sendable {
        public var left: Double
        public var right: Double
        public init(left: Double, right: Double) { (self.left, self.right) = (left, right) }
    }

    /// The bar's padding either side, and the least gap between the columns.
    public static let padding = 8.0
    public static let gap = 24.0

    /// The columns and their gap need more than the bar has.
    public static func overflows(barWidth: Double, widths: Widths) -> Bool {
        widths.left + widths.right + gap > barWidth - 2 * padding + 0.5
    }

    public struct Resolution: Equatable, Sendable {
        public var dropped: Set<Step>
        public var widths: Widths
        public var overflow: Bool
    }

    /// Takes the steps in order, each while the bar overflows. `measure` gives the columns' widths for the steps
    /// taken so far.
    public static func resolve(barWidth: Double, measure: (Set<Step>) -> Widths) -> Resolution {
        var dropped = Set<Step>()
        var widths = measure(dropped)
        for step in Step.allCases where overflows(barWidth: barWidth, widths: widths) {
            dropped.insert(step)
            widths = measure(dropped)
        }
        return Resolution(dropped: dropped, widths: widths, overflow: overflows(barWidth: barWidth, widths: widths))
    }
}
