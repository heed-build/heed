/// The name the status card, the help dialog and the Keys page give the state the keys are in. Five are the keymap's
/// own `Mode`s; the other four are NORMAL underneath, named because they read as modes of their own:
///
/// - FILTER: the `/` line is open.
/// - ASK: one of Needs you's asks is open in place of a session, and its keys (a number picks an option, `i` types
///   an answer) answer it.
/// - RUN: the Runs card under the agent's has the keys (`⌃w j` onto it): send its output to the agent, run again, stop.
/// - ZOOM: one pane or one thread fills the window (`⌃w z`, a PR or an issue read in full), or the Changes modal is
///   open over the session (`gd`).
///
/// A note's sheet, while its sentence is typed, shows INSERT too: keys go into the text, as in a terminal.
///
/// They are derived, not stored: every key keeps the keymap and scope it had (`asks` and `swarmask` scopes, the
/// readers' `pr` and `issue`), so nothing that is bound changes. A name that is not a `Mode` only ever names NORMAL:
/// in INSERT the keys go to the terminal, in COMMAND, VISUAL and HINT the mode is what you are doing.
public enum ModeName: String, CaseIterable, Sendable {
    case normal, insert, visual, command, hint, filter, ask, run, zoom

    public var pill: String { rawValue.uppercased() }
    public var title: String { rawValue.capitalized }

    /// What is on now. In order: the `/` line, a thread read in full, an ask open in place, the Runs card, a pane
    /// filling its tab. `thread` wins over `asking` because a reader opens over an ask (`↩`), and `asking` over
    /// `paneZoomed` because an ask takes the place of the panes. `running` (the Runs card has the keys) wins over
    /// `paneZoomed`: the card sits under the agent's pane, and zooming it keeps the name.
    public init(
        mode: Mode, filtering: Bool = false, thread: Bool = false, asking: Bool = false, running: Bool = false,
        paneZoomed: Bool = false, typingNote: Bool = false, changes: Bool = false
    ) {
        guard mode == .normal else {
            self = ModeName(rawValue: mode.rawValue) ?? .normal
            return
        }
        if typingNote {
            self = .insert
            return
        }
        self = filtering ? .filter : thread || changes ? .zoom : asking ? .ask : running ? .run : paneZoomed ? .zoom :
            .normal
    }

    /// The keymap mode this name sits on.
    public var mode: Mode {
        switch self {
        case .insert: .insert
        case .visual: .visual
        case .command: .command
        case .hint: .hint
        case .normal, .filter, .ask, .run, .zoom: .normal
        }
    }
}

/// The ASK line: the keys that answer the ask in front of you, as the live keymap has them.
public enum AskLine {
    /// What the ask in front of you offers.
    public enum Kind: Equatable, Sendable {
        /// A swarm's question: `options` choices (picked by number), maybe the controller's suggestion (`y`).
        case question(options: Int, suggestion: Bool)
        /// Anything else Needs you asks: yes and no (`y` `n`), its goal or plan (`↩`).
        case decision
    }

    /// The keys the line names, as bound.
    public struct Keys: Equatable, Sendable {
        public var yes = "y"
        public var no = "n"
        public var answer = "i"
        public var controller = "c"
        public var open = "↩"
        public var move = "j k"
        public var leave = "⎋"

        public init() {}
    }

    /// The line, hints joined with ` · `: the options first, then the way to type an answer, then the way out.
    public static func text(_ kind: Kind, keys: Keys = Keys()) -> String {
        switch kind {
        case let .question(options, suggestion):
            var parts: [String] = []
            if options > 0 { parts.append("\(options == 1 ? "1" : "1…\(min(options, 9))") pick") }
            if suggestion { parts.append("\(keys.yes) take the suggestion") }
            parts.append("\(keys.answer) answer")
            parts.append("\(keys.controller) ask the controller")
            parts.append("\(keys.leave) back")
            return parts.joined(separator: " · ")
        case .decision:
            return "\(keys.yes) \(keys.no) answer · \(keys.open) its goal · \(keys.move) move · \(keys.leave) back"
        }
    }
}
