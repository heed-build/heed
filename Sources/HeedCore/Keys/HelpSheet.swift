/// The keyboard help (`?`, `⌘/`): what it shows, as values, so the app only draws it. A tab per mode, the keys of the
/// view you are in first, then Move, Views, Panes and tabs and Modes, and the legend of the glyphs. Rows name
/// commands, not keys: the app asks the live keymap which key runs each, so a rebound key shows as bound.
public enum HelpSheet {
    /// A mode's tab. FILTER, ASK, RUN and ZOOM are NORMAL underneath but read as modes of their own, as their pills do
    /// (`ModeName`).
    public enum Tab: String, CaseIterable, Sendable {
        case normal, insert, visual, command, hint, filter, ask, run, zoom

        public var title: String { rawValue.capitalized }
        public var pill: String { rawValue.uppercased() }

        /// The tab for what is on now: the mode, or FILTER while the `/` line is open.
        public init(mode: Mode, filtering: Bool) {
            self.init(name: ModeName(mode: mode, filtering: filtering))
        }

        /// The tab for a name: each name has its own.
        public init(name: ModeName) {
            self = Tab(rawValue: name.rawValue) ?? .normal
        }

        /// One line under the tabs: what the mode is.
        public var blurb: String {
            switch self {
            case .normal: "Keys drive the app and nothing reaches a terminal."
            case .insert: "Every key goes to the focused terminal. Only the escape chord is caught."
            case .visual: "Select several sessions, worktrees or panes, then act on all of them."
            case .command: "Type a command by name; it completes as you type."
            case .hint: "Letters over everything you can reach, and every action's key beside it."
            case .filter: "Typing narrows the list in this view."
            case .ask: "Answer what an agent or a swarm asks, in place, without going to its session."
            case .run: "The Runs card under the agent has the keys: its output, run again, stop."
            case .zoom: "One pane or one thread fills the window; the rest of heed waits behind it."
            }
        }
    }

    /// What a key cap in a row is: a command (the live keymap says which key) or keys that are not commands.
    public enum Key: Equatable, Sendable {
        case command(String)
        case literal(String)
    }

    public struct Row: Equatable, Sendable {
        public var label: String
        public var keys: [Key]
        /// The command a click runs, when the row is one command.
        public var runs: String? {
            if keys.count == 1, case let .command(name) = keys[0] { return name }
            return nil
        }

        public init(_ label: String, _ keys: [Key]) {
            self.label = label
            self.keys = keys
        }
    }

    public struct Section: Equatable, Sendable {
        public var title: String
        /// A chip after the title (`you are here`).
        public var chip: String?
        /// Which of the four columns it sits in.
        public var column: Int
        public var rows: [Row]
    }

    /// What `sections` was asked for.
    public struct Query {
        public var tab: Tab
        /// The view you are in: its title (`Sessions`) and whether its curated keys exist (only Sessions has them; the
        /// others list what their own keymap binds, `viewCommands`).
        public var viewTitle: String
        public var isSessions: Bool
        public var viewCommands: [String]
        public var insertEscape: String
        public var text: String
        /// The key a command has now, for searching by key; nil when it has none.
        public var keyText: (String) -> String?

        public init(
            tab: Tab, viewTitle: String, isSessions: Bool, viewCommands: [String] = [], insertEscape: String = "⌃\\",
            text: String = "", keyText: @escaping (String) -> String? = { _ in nil }
        ) {
            self.tab = tab
            self.viewTitle = viewTitle
            self.isSessions = isSessions
            self.viewCommands = viewCommands
            self.insertEscape = insertEscape
            self.text = text
            self.keyText = keyText
        }
    }

    /// The sections of one tab, or, with something typed in the search field, every command that matches it.
    public static func sections(_ query: Query) -> [Section] {
        let typed = query.text.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty { return [matches(typed, query)] }
        switch query.tab {
        case .normal: return normal(query)
        case .insert:
            return [Section(title: "In INSERT", chip: nil, column: 0, rows: [
                Row("Leave", [.literal("⇧⎋")] + (query.insertEscape == "⇧⎋" ? [] : [.literal(query.insertEscape)])),
                Row("Show this help", [.literal("⌘/")]),
                Row("Lesson for this view", [.literal("t")]),
            ])]
        case .visual:
            return [Section(title: "In VISUAL", chip: nil, column: 0, rows: [
                Row("Down · up", [.command("row.next"), .command("row.prev")]),
                Row("Toggle", [.command("select.toggle")]),
                Row("Remove", [.command("select.remove")]),
                Row("Pin", [.command("select.pin")]),
                Row("Park · close (sessions; the bar deletes)", [.command("session.park"), .command("session.close")]),
                Row("Copy path", [.command("select.copy")]),
                Row("Open", [.command("select.open")]),
                Row("Back to normal", [.command("mode.normal")]),
            ])]
        case .command:
            return [Section(title: "In COMMAND", chip: nil, column: 0, rows: [
                Row("Complete", [.literal("⇥")]),
                Row("Choose", [.literal("↑"), .literal("↓")]),
                Row("Run", [.literal("↩")]),
                Row("Cancel", [.literal("⎋")]),
                Row("Lessons on a pretend world", [.literal(":tutor")]),
            ])]
        case .hint:
            return [Section(title: "In HINT", chip: nil, column: 0, rows: [
                Row("Jump to anything", [.literal("f")]),
                Row("Jump and type into it", [.literal("F")]),
                Row("A view's keys, one at a time", [.literal("g"), .literal("b")]),
                Row("Take a key back", [.literal("⌫")]),
                Row("Cancel", [.literal("⎋")]),
            ])]
        case .filter:
            return [Section(title: "In FILTER", chip: nil, column: 0, rows: [
                Row("Start", [.command("session.filter")]),
                Row("Keep", [.literal("↩")]),
                Row("Clear", [.literal("⎋")]),
            ])]
        case .ask:
            return [Section(title: "In ASK", chip: nil, column: 0, rows: [
                Row("Pick an option", [.literal("1…9")]),
                Row("Type an answer", [.command("swarm.answer")]),
                Row("Ask the controller", [.command("swarm.controller")]),
                Row("Yes · no", [.command("goal.ask.yes"), .command("goal.ask.no")]),
                Row("Read its plan or goal", [.command("open.reader")]),
                Row("Back to the sessions", [.command("asks.leave")]),
            ])]
        case .run:
            return [Section(title: "In RUN", chip: nil, column: 0, rows: [
                Row("Send the output to the agent", [.command("taskrun.send")]),
                Row("Run again", [.command("taskrun.again")]),
                Row("Stop", [.command("taskrun.stop")]),
                Row("Copy the output", [.command("taskrun.copy")]),
                Row("Open full width", [.command("taskrun.zoom")]),
                Row("Next · previous run", [.command("taskrun.next"), .command("taskrun.prev")]),
                Row("Close this tab", [.command("taskrun.close")]),
                Row("Close the finished", [.command("taskrun.close.finished")]),
                Row("Close all", [.command("taskrun.close.all")]),
                Row("Type into the run", [.command("mode.insert")]),
                Row("Back to the agent", [.command("taskrun.leave")]),
            ])]
        case .zoom:
            return [Section(title: "In ZOOM", chip: nil, column: 0, rows: [
                Row("Zoom or unzoom the pane", [.command("pane.zoom")]),
                Row("Leave a thread", [.literal("⎋")]),
                Row("Show every key", [.command("mode.hint")]),
            ])]
        }
    }

    private static func normal(_ query: Query) -> [Section] {
        [Section(
            title: "In \(query.viewTitle)", chip: "you are here", column: 0,
            rows: query.isSessions ? sessionsRows : derived(query.viewCommands)
        )] + generic
    }

    /// The sections every view shares.
    private static let generic: [Section] = [
        Section(title: "Move", chip: nil, column: 1, rows: [
            Row("Down · up", [.command("row.next"), .command("row.prev")]),
            Row("Pane left · right", [.command("pane.left"), .command("pane.right")]),
            Row("First · last", [.command("row.first"), .command("row.last")]),
            Row("Half page", [.command("row.halfpage.down"), .command("row.halfpage.up")]),
            Row("Group · group", [.command("group.prev"), .command("group.next")]),
        ]),
        Section(title: "Views", chip: nil, column: 1, rows: [
            Row("Sessions", [.command("view.sessions")]),
            Row("Browse", [.command("view.browse")]),
            Row("Goals", [.command("view.goals")]),
            Row("Autopilot", [.command("view.autopilot")]),
            Row("Insights", [.command("view.insights")]),
        ]),
        Section(title: "Panes and tabs", chip: nil, column: 2, rows: [
            Row("Split right", [.command("pane.split.right")]),
            Row("Split below", [.command("pane.split.below")]),
            Row("Zoom", [.command("pane.zoom")]),
            Row("Plan", [.command("pane.plan")]),
            Row("New tab", [.command("tab.new")]),
            Row("Next · previous tab", [.command("tab.next"), .command("tab.prev")]),
            Row("Close tab", [.command("tab.close")]),
        ]),
        Section(title: "Modes", chip: nil, column: 2, rows: [
            Row("Type into the agent", [.command("mode.insert")]),
            Row("Select several", [.command("mode.visual")]),
            Row("Command line", [.command("mode.command")]),
            Row("Show keys", [.command("mode.hint")]),
            Row("Back out", [.command("overlay.close")]),
        ]),
    ]

    /// Sessions' own keys, in the order you reach for them.
    static let sessionsRows: [Row] = [
        Row("New session", [.command("work.start")]),
        Row("Filter", [.command("session.filter")]),
        Row("Pin", [.command("session.pin")]),
        Row("Park", [.command("session.park")]),
        Row("Close", [.command("session.close")]),
        Row("Next needing you", [.command("session.attention")]),
        Row("Make it green", [.command("pilot.green")]),
        Row("Get it merged", [.command("pilot.merge")]),
    ]

    /// A view with no curated list: what its own keymap binds that the other sections do not already show.
    static func derived(_ commands: [String]) -> [Row] {
        let shown = Set(normalCommands)
        var seen = Set<String>()
        var rows: [Row] = []
        for name in commands {
            guard !shown.contains(name), !Commands.keyOnly.contains(name), seen.insert(name).inserted,
                  let spec = Commands.spec(name) else { continue }
            rows.append(Row(shortLabel(spec.summary), [.command(name)]))
            if rows.count == 9 { break }
        }
        return rows
    }

    /// Every command the generic sections name.
    private static var normalCommands: [String] {
        generic.flatMap { section in
            section.rows.flatMap { row in
                row.keys.compactMap { key in if case let .command(name) = key { name } else { nil } }
            }
        }
    }

    /// Every command whose name, summary or key has `typed` in it.
    private static func matches(_ typed: String, _ query: Query) -> Section {
        let needle = typed.lowercased()
        let found = Commands.all.filter { spec in
            !Commands.keyOnly.contains(spec.name)
                && (spec.name.lowercased().contains(needle) || spec.summary.lowercased().contains(needle)
                    || (query.keyText(spec.name)?.lowercased().contains(needle) ?? false))
        }
        return Section(
            title: found.isEmpty ? "Nothing matches “\(typed)”" : "Matches", chip: nil, column: 0,
            rows: found.prefix(40).map { Row(shortLabel($0.summary), [.command($0.name)]) }
        )
    }

    /// A command's summary as a row label: its first clause, capitalised, and short.
    public static func shortLabel(_ summary: String) -> String {
        var text = summary
        for stop in [";", ":", " (", " — ", ", "] {
            if let range = text.range(of: stop) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: .whitespaces)
        if text.count > 34 {
            let cut = text.prefix(34)
            text = (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "…"
        }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    // MARK: The legend

    public enum Glyph: Equatable, Sendable {
        case state(AgentState, guessed: Bool)
        /// heed does it on its own (the bolt on Make it green and Get it merged).
        case autopilot
        /// Only when you click it (the pointer).
        case pointer
    }

    public struct LegendEntry: Equatable, Sendable {
        public var glyph: Glyph
        public var text: String
    }

    /// What the glyphs mean: every agent state, the dotted ring, the autopilot bolt and the pointer.
    public static let legend: [LegendEntry] = AgentState.allCases.map { LegendEntry(
        glyph: .state($0, guessed: false),
        text: stateText($0)
    ) }
        + [
            LegendEntry(
                glyph: .state(.working, guessed: true),
                text: "dotted ring: a guess from the terminal"
            ),
            LegendEntry(glyph: .autopilot, text: "heed does this on its own"),
            LegendEntry(glyph: .pointer, text: "only when you click"),
        ]

    private static func stateText(_ state: AgentState) -> String {
        switch state {
        case .working: "working"
        case .idle: "idle"
        case .blocked: "blocked: waiting on a permission"
        case .asking: "asking you a question"
        case .done: "done"
        case .limited: "rate limited"
        case .exited: "exited, shell alive"
        }
    }
}

/// The leader panel (after `g`, `z`, `⌃w`, `'`): what it is called, over the keys that can follow.
public enum LeaderPanel {
    /// The panel's title for the keys pressed so far, as key caps (`g`, `⌃w`).
    public static func title(forPending caps: String) -> String {
        switch caps {
        case "g": "go to"
        case "z": "view and pilot"
        case "⌃w": "panes and tabs"
        case "'": "jump to a pin"
        case "]": "next"
        case "[": "previous"
        default: "then"
        }
    }
}
