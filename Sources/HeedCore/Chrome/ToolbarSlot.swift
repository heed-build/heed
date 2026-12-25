import Foundation

/// The title bar's one centred slot: the current view's main action. It replaced the status bar's centre cluster
/// (history glyph, Run split, commands button; design `design-r2/toolbar-run`, option 3 centred as in option 2).
/// Sessions has the Run split (when the session has a worktree), Browse a refresh (with how long ago it synced),
/// Goals New goal, Recall New ask; Insights and Settings have nothing, and the bar does not jump for it.
///
/// History (`gm`) and the command line (`:`) left the visible chrome with the cluster; their keys, the palette
/// and the menu entries stay, and the title bar's `⋯` menu lists them (`overflowCommands`).
///
/// Pure: the title bar estimates the widths it has, asks `place`, and draws what comes back.
public enum ToolbarSlot {
    /// The view the title bar is on, as far as the slot is concerned.
    public enum Tab: Equatable, Sendable {
        case sessions, browse
        /// The old PRs view (`:prs`): a refresh too, of the tracked PRs.
        case pulls
        case goals, recall
        /// History, Insights and everything under them; Settings; a Browse page with no list to refresh.
        case none
    }

    public enum Content: Equatable, Sendable {
        case run, refresh, newGoal, newAsk, empty
    }

    /// What the slot holds. A session without a worktree has no Run, and the slot is then empty (Sessions has no
    /// other main action: `+` in its list and `o` start work).
    public static func content(tab: Tab, hasRun: Bool) -> Content {
        switch tab {
        case .sessions: hasRun ? .run : .empty
        case .browse, .pulls: .refresh
        case .goals: .newGoal
        case .recall: .newAsk
        case .none: .empty
        }
    }

    /// The command a click runs (Run has its own, from `RunSplit.face`).
    public static func command(_ content: Content, tab: Tab) -> String? {
        switch content {
        case .run, .empty: nil
        case .refresh: tab == .pulls ? "refresh.pulls" : "browse.refresh"
        case .newGoal: "goal.new"
        case .newAsk: "recall.ask"
        }
    }

    /// The words beside the glyph at Full, and the tooltip's.
    public static func label(_ content: Content) -> String? {
        switch content {
        case .newGoal: "New goal"
        case .newAsk: "New ask"
        case .run: "Run"
        case .refresh, .empty: nil
        }
    }

    // MARK: The refresh's words

    /// What a refresh has to say about the last sync (Browse's fetch, the PRs view's poll).
    public enum Sync: Equatable, Sendable {
        case syncing, offline, failed, unknown
        /// `age` is "2 minutes ago", as `Clock.relative` says it; `hidden` PRs not shown, or `partial` when some were
        /// not refreshed.
        case synced(age: String, hidden: Int = 0, partial: Bool = false)
    }

    /// The words beside the refresh glyph at Full; nil says nothing (the tooltip still does).
    public static func syncText(_ sync: Sync) -> String? {
        switch sync {
        case .syncing: "syncing…"
        case .offline: "offline"
        case .failed: "sync failed"
        case .unknown: nil
        case let .synced(age, hidden, partial):
            "synced \(shortAge(age) == "now" ? "just now" : shortAge(age))" +
                (hidden > 0 ? " · \(hidden) hidden" : partial ? " · some not refreshed" : "")
        }
    }

    /// Offline and a failed sync are warnings: the words wear the amber.
    public static func syncIsWarning(_ sync: Sync) -> Bool { sync == .offline || sync == .failed }

    /// "2 minutes ago" is "2m": the slot is a glance, not a sentence. Anything it does not know stays as it is.
    public static func shortAge(_ age: String) -> String {
        if age == "now" || age.hasPrefix("in ") { return "now" }
        let parts = age.split(separator: " ")
        guard parts.count == 3, parts[2] == "ago", let number = Int(parts[0]) else { return age }
        let unit = String(parts[1])
        let letters = ["second": "s", "minute": "m", "hour": "h", "day": "d", "week": "w", "month": "mo", "year": "y"]
        guard let letter = letters.first(where: { unit.hasPrefix($0.key) })?.value else { return age }
        return "\(number)\(letter)"
    }

    // MARK: The ladder

    /// How the slot is drawn, widest first. `folded` is gone from the bar and in the `⋯` menu; `absent` is an empty
    /// slot.
    public enum Form: Int, Comparable, Sendable {
        case labels, glyph, folded, absent
        public static func < (lhs: Form, rhs: Form) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Labels (the words, the sync age, the run's word) only at Full and wider, as the needs-you pill's words.
    public static let labelsFrom = SizeClass.full.minimumWidth
    /// The least space between the slot and what is beside it.
    public static let margin = 14.0

    /// What the slot needs. `labelChars` is the refresh's sync text ("synced 2m"); `hasTime` a Run showing a duration
    /// or
    /// an elapsed time. Estimates a little wide, like `StatusBarMetrics`: the capsule is 5 pt of padding around 28 pt
    /// controls.
    public static func width(_ content: Content, form: Form, labelChars: Int = 0, hasTime: Bool = false) -> Double {
        switch (content, form) {
        case (.empty, _), (_, .folded), (_, .absent): 0
        case (.run, .labels): hasTime ? 106 : 104
        case (.run, _): hasTime ? 106 : 78
        case (.refresh, .labels): 10 + 28 + 6 + Double(labelChars) * 6.8 + 12
        case (.refresh, _): 38
        case (.newGoal, .labels), (.newAsk, .labels):
            10 + 22 + 8 + Double(label(content)?.count ?? 0) * 6.9 + 12
        case (.newGoal, _), (.newAsk, _): 38
        }
    }

    public struct Placement: Equatable, Sendable {
        public var form: Form
        /// The slot's left edge from the bar's left edge; nil when it is folded or absent.
        public var minX: Double?
    }

    /// Where the slot goes in a bar `barWidth` wide whose left controls end at `leftEnd` and whose right controls
    /// take `rightWidth` (from the bar's right edge in). The slot is centred on the window; when the two sides differ
    /// so that centre is not free, it slides along the gap between them (the design's option 2, `CentredBarLayout`'s
    /// idea) and stays whole. It folds to its glyph, then into the `⋯` menu, when even that does not fit.
    public static func place(
        content: Content, barWidth: Double, leftEnd: Double, rightWidth: Double, labelChars: Int = 0,
        hasTime: Bool = false
    ) -> Placement {
        guard content != .empty else { return Placement(form: .absent, minX: nil) }
        let low = leftEnd + margin
        let high = barWidth - rightWidth - margin
        for form in [Form.labels, .glyph] {
            if form == .labels, barWidth < labelsFrom { continue }
            let size = width(content, form: form, labelChars: labelChars, hasTime: hasTime)
            let latest = high - size
            guard low <= latest else { continue }
            let centred = (barWidth - size) / 2
            return Placement(form: form, minX: min(max(centred, low), latest))
        }
        return Placement(form: .folded, minX: nil)
    }

    // MARK: The overflow

    /// What the `⋯` menu can hold, in order: the folded slot, Zen and the pin when the strip folded them, then the
    /// two commands that left the visible chrome, so every one stays reachable in every state.
    public static let overflowCommands = ["notices.log", "mode.command"]

    /// The `⋯` button is drawn when anything folded into it (the pin goes with Zen: `TitleBarGeometry.zenButton`); it
    /// then also holds Messages and Commands.
    public static func overflowShown(slotFolded: Bool, zen: TitleBarGeometry.ZenButton) -> Bool {
        slotFolded || zen == .overflow
    }

    /// The dot the `⋯` wears: the worst of what it holds. A failed run (slot folded) or an unread error is red, a run
    /// going (slot folded) blue, an unread warning amber; an info message wears none.
    public enum Dot: Int, Comparable, Sendable {
        case warning, running, failed
        public static func < (lhs: Dot, rhs: Dot) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public static func dot(
        slotFolded: Bool,
        content: Content,
        run: RunControl.State?,
        unread: NoticeSeverity?
    ) -> Dot? {
        var dots: [Dot] = []
        if slotFolded, content == .run, let run {
            switch run {
            case .failed: dots.append(.failed)
            case .running: dots.append(.running)
            default: break
            }
        }
        switch unread {
        case .error: dots.append(.failed)
        case .warn: dots.append(.warning)
        default: break
        }
        return dots.max()
    }
}
