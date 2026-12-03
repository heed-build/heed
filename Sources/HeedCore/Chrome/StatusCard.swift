/// One quiet hint on the status card: a key and what it does. The key shows as plain text here (the card is one of
/// the places a key is always readable); `command` is what a click runs, nil for a hint that only says something.
public struct StatusHint: Equatable, Sendable {
    public var key: String
    public var label: String
    public var command: String?

    public init(_ key: String, _ label: String, command: String? = nil) {
        self.key = key
        self.label = label
        self.command = command
    }
}

/// What the status card shows beside the mode pill, per mode. The card carries the mode, what you are looking at and
/// at most two hints: everything else is one `F` away (HINT reveals every action's key). A special state that owns
/// its keys (a confirmation, a picker, VISUAL's selection) keeps its own line, which the app supplies; this is only
/// for the ordinary case.
public enum StatusCard {
    /// The most hints the card shows.
    public static let maxHints = 2

    /// The keys the card names, as bound: the app passes what the live keymap says, so a rebound key shows as bound.
    public struct Keys: Equatable, Sendable {
        public var reveal: String
        public var help: String
        public var insertEscape: String

        public init(reveal: String = "F", help: String = "?", insertEscape: String = "⌃\\") {
            self.reveal = reveal
            self.help = help
            self.insertEscape = insertEscape
        }
    }

    /// The hints for the ordinary case of `mode`. `filtering` is the `/` line, which is NORMAL underneath but reads
    /// as its own mode.
    public static func hints(mode: Mode, filtering: Bool = false, keys: Keys = Keys()) -> [StatusHint] {
        if filtering { return [StatusHint("↩", "keep"), StatusHint("⎋", "clear")] }
        switch mode {
        case .normal:
            return [
                StatusHint(keys.reveal, "keys", command: "mode.hint"),
                StatusHint(keys.help, "help", command: "overlay.help"),
            ]
        case .insert:
            return [StatusHint(keys.insertEscape, "to leave")]
        case .visual:
            return [StatusHint("space", "toggle"), StatusHint("⎋", "clear")]
        case .command:
            return [StatusHint("⇥", "complete"), StatusHint("↩", "run")]
        case .hint:
            return [StatusHint("", "type a label or a key"), StatusHint("⎋", "cancel")]
        }
    }

    /// How a hint reads on one line: `F keys`, `⎋ cancel`; a hint with no key is just its words.
    public static func text(_ hint: StatusHint) -> String {
        hint.key.isEmpty ? hint.label : "\(hint.key) \(hint.label)"
    }

    /// The mode pill's text: the mode's name, or FILTER while the `/` line is open.
    public static func pill(mode: Mode, filtering: Bool) -> String {
        filtering && mode == .normal ? "FILTER" : mode.label
    }
}
