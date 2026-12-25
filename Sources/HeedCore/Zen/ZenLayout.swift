import Foundation

/// What the ladder and Zen decide about the window's chrome, as plain values the views read. The two inputs are
/// independent: the shape is how much room there is, `quiet` is whether Zen's flat page is on (`zen.quiet`, `zQ`;
/// the columns it draws are `ZenColumns`).
public struct ZenLayout: Equatable, Sendable {
    public var shape: WindowShape
    public var quiet: Bool

    public init(shape: WindowShape, quiet: Bool = false) {
        self.shape = shape
        self.quiet = quiet
    }

    /// Browse's reader beside its list from Medium up (design default, not yet confirmed by the owner): flip this
    /// to `false` to push the reader over the list below 1100 again, as before.
    public static let browseReaderBesideAtMedium = true

    /// The window as it was before Zen: a Full window with nothing quiet.
    public static let standard = ZenLayout(shape: .full)

    // MARK: Title strip

    /// The views as a row of tabs, or the one menu the current view's name opens. A narrow window has no room for the
    /// row.
    public enum Tabs: Equatable, Sendable { case row, switcher }

    public var tabs: Tabs { shape.size <= .side ? .switcher : .row }

    /// The strip drops the words of the pill below Full.
    public var compactTitle: Bool { shape.size < .full }

    /// The title strip itself. Zen draws its own bare row (the traffic lights and the Zen button).
    public var titleStripShown: Bool { shape.size != .mini && !quiet }

    // MARK: Sessions

    /// How Sessions lists its queue.
    public enum Queue: Equatable, Sendable {
        /// The sidebar of today (330 wide, 260 under 1000), a column beside the focus.
        case sidebar
        /// The queue as one strip over the focus: `rows` rows and a pager.
        case strip(rows: Int)
        /// No queue at all: the card shows the one item.
        case none
    }

    /// Rows the queue strip shows at Side; Slim shows one and a pager of state dots.
    public static let sideStripRows = 4

    public var queue: Queue {
        switch shape.size {
        case .full, .medium: .sidebar
        case .side: .strip(rows: Self.sideStripRows)
        case .slim: .strip(rows: 1)
        case .mini: .none
        }
    }

    /// The inspector (Summary, Pull requests) draws from Full; a quiet window never shows it.
    public var inspectorShown: Bool { shape.size == .full && !quiet }

    // MARK: The bar under the islands

    /// The status strip: the mode, the crumb, the hints. Always at Medium and Full and in Zen (its own line, the mode
    /// pill always on it); below Medium only while the mode is not NORMAL or a message needs the line (a block that
    /// needs you is never hidden: the title strip's pill and `ga` stay).
    public func statusStripShown(modeIsNormal: Bool, messageNeedsLine: Bool) -> Bool {
        if shape.size == .mini { return false }
        if quiet { return true }
        if shape.size < .medium { return !modeIsNormal || messageNeedsLine }
        return true
    }

    // MARK: Glass

    /// Glass only while the window is unpinned, at Medium or larger and not quiet; every other case draws the solid
    /// ladder Reduce Transparency uses. The two accessibility options and `frosted_tint = "solid"` still win (they
    /// are `FrostedMode`'s).
    public func glassAllowed(pinned: Bool) -> Bool {
        !pinned && shape.size >= .medium && !quiet
    }
}

/// What asks for the person, from the model's counts.
public struct NeedsFacts: Equatable, Sendable {
    public var blocked: Int
    public var asking: Int
    /// Questions goals and swarms ask that are not a session's.
    public var goalAsks: Int
    /// Pull requests that ask you (review requested, changes to answer).
    public var pullAsks: Int

    public init(blocked: Int = 0, asking: Int = 0, goalAsks: Int = 0, pullAsks: Int = 0) {
        self.blocked = blocked
        self.asking = asking
        self.goalAsks = goalAsks
        self.pullAsks = pullAsks
    }

    public var anything: Bool { blocked + asking + goalAsks + pullAsks > 0 }

    /// What the glyph in the title strip counts: sessions that need you and asks that are not sessions.
    public var count: Int { blocked + asking + goalAsks }
}

/// The alert in the narrow rungs: a needs-you glyph and count in the title strip, and a 2 pt amber line along the
/// window's top that breathes once when something new needs you (400 ms); static under Reduce Motion. No sound, no
/// focus change, no modal (the menu bar item, the Dock badge and notifications are unchanged). Zen says it in its
/// session rail, its status line and its context rail instead, so it draws no line.
public enum ZenAlert {
    public static let lineHeight = 2.0
    public static let breath = 0.4

    /// The line draws in the narrow rungs while something needs you. At Medium and Full the title strip's pill says it
    /// already, and Zen has its own marks.
    public static func lineShown(_ layout: ZenLayout, needs: NeedsFacts) -> Bool {
        needs.count > 0 && layout.shape.size < .medium && !layout.quiet
    }

    /// It breathes when the count goes up, never when it falls or stays.
    public static func breathes(from old: Int, to new: Int) -> Bool { new > old }
}
