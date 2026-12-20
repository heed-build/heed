/// Turns key strokes into commands, one mode at a time. Pure state: no UI, no AppKit, so all of key routing except the
/// last hop into the terminal is unit-tested.
///
/// - NORMAL and VISUAL: digits build a count (`3j`) unless the view binds them, keys build a sequence until it is
///   bound (`gg`, `<C-w>v`) or cannot be (`gq` clears and reports itself unbound). `<Esc>` clears what is pending.
/// - INSERT: every key goes to the terminal except single-key bindings (the escape chord, `<D-/>`).
/// - COMMAND and HINT: keys feed the command line or the hint field, except their own bindings (`<Esc>`, `<CR>`).
///
/// Commands named `mode.<name>` switch mode here as well as being reported, so the caller only has to redraw.
public struct ModeEngine: Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Send the key to the focused terminal (INSERT).
        case terminal
        /// Feed the key to the command line or hint field (COMMAND, HINT).
        case text(KeyStroke)
        /// Waiting for more keys; show `pendingDisplay` in the status bar.
        case pending
        /// Run a command.
        case run(CommandInvocation)
        /// The sequence matched nothing; it has been cleared.
        case unbound([KeyStroke])
        /// `<Esc>` with something pending: the count and keys were dropped.
        case cleared
    }

    public private(set) var mode: Mode = .normal
    public private(set) var pending: [KeyStroke] = []
    public private(set) var count: Int?
    public private(set) var keymaps: [Mode: Keymap]
    /// Per-view bindings (`[keys.repos]`), checked before NORMAL's own; VISUAL keeps to its own keymap, except in the
    /// views of `DefaultKeys.visualScopes`.
    public private(set) var scopedKeymaps: [String: Keymap]
    /// Counts `setKeymaps` calls, so what is derived from the keymaps (`CommandKeyHints`) is rebuilt only when they
    /// change.
    public private(set) var keymapsGeneration = 0
    /// The view whose scoped bindings apply, e.g. `repos`.
    public var scope: String?

    /// The view changed to `scope` (inside `view`, which a modal over it does not change). A view without a terminal
    /// (every view but Sessions: `TerminalViews`) cannot hold INSERT, which a session you were typing into leaves
    /// behind when the menu or a command switches views: returns true when it went back to NORMAL.
    public mutating func scopeChanged(to scope: String?, view: String? = nil) -> Bool {
        self.scope = scope
        guard mode == .insert, !TerminalViews.hasTerminal(view ?? scope) else { return false }
        enter(.normal)
        return true
    }

    public init(keymaps: [Mode: Keymap], scoped: [String: Keymap] = [:]) {
        self.keymaps = keymaps
        scopedKeymaps = scoped
    }

    /// What the status bar shows while keys are pending: `3`, `g`, `2<C-w>`.
    public var pendingDisplay: String {
        (count.map(String.init) ?? "") + KeyNotation.format(pending)
    }

    /// What can follow the keys pending now, view bindings first (they win over the mode's own), sorted by key.
    /// Empty when nothing is pending.
    public var continuations: [(rest: [KeyStroke], command: String)] {
        guard !pending.isEmpty, mode == .normal || mode == .visual else { return [] }
        let scoped = scopedKeymap?.continuations(of: pending) ?? []
        let own = (keymaps[mode] ?? Keymap()).continuations(of: pending)
        var seen = Set(scoped.map(\.rest))
        var result = scoped
        for entry in own where !seen.contains(entry.rest) {
            seen.insert(entry.rest)
            result.append(entry)
        }
        // Case-insensitive, lowercase before uppercase: b, B, c.
        return result.sorted {
            let (lhs, rhs) = (KeyNotation.format($0.rest), KeyNotation.format($1.rest))
            return lhs.lowercased() != rhs.lowercased() ? lhs.lowercased() < rhs.lowercased() : lhs > rhs
        }
    }

    public mutating func setKeymaps(_ keymaps: [Mode: Keymap], scoped: [String: Keymap] = [:]) {
        self.keymaps = keymaps
        scopedKeymaps = scoped
        keymapsGeneration += 1
        reset()
    }

    public mutating func enter(_ mode: Mode) {
        self.mode = mode
        reset()
    }

    public mutating func handle(_ stroke: KeyStroke) -> Outcome {
        let keymap = keymaps[mode] ?? Keymap()
        switch mode {
        case .insert:
            if case let .command(line) = keymap.lookup([stroke]) { return run(line, count: nil) }
            return .terminal
        case .command, .hint:
            if case let .command(line) = keymap.lookup([stroke]) { return run(line, count: nil) }
            return .text(stroke)
        case .normal, .visual:
            return handleSequence(stroke, keymap: keymap)
        }
    }

    private mutating func handleSequence(_ stroke: KeyStroke, keymap: Keymap) -> Outcome {
        if stroke == .escape, !pending.isEmpty || count != nil {
            reset()
            return .cleared
        }
        // Digits are counts, as in vim; `0` only continues one, so it stays free to bind. A view that binds a digit
        // itself (the swarm's plan: `1` picks the lead's first option) has it, unless a count is already being typed.
        let scopedDigit = count == nil && pending.isEmpty && scopedKeymap.map { $0.lookup([stroke]) != .none } == true
        if pending.isEmpty, stroke.modifiers.isEmpty, let digit = Int(stroke.key), digit > 0 || count != nil,
           !scopedDigit
        {
            count = min((count ?? 0) * 10 + digit, 9999)
            return .pending
        }
        let keys = pending + [stroke]
        let scoped = scopedKeymap?.lookup(keys) ?? .none
        switch scoped == .none ? keymap.lookup(keys) : scoped {
        case let .command(line):
            let count = count
            reset()
            return run(line, count: count)
        case .prefix:
            pending = keys
            return .pending
        case .none:
            reset()
            return .unbound(keys)
        }
    }

    /// The view's bindings, when they apply. They are NORMAL's: VISUAL has its own (Repos' dd must not turn VISUAL's d
    /// into a prefix), except where they act on the selection (the diff's lines).
    private var scopedKeymap: Keymap? {
        guard let scope else { return nil }
        guard mode == .normal || mode == .visual && DefaultKeys.visualScopes.contains(scope) else { return nil }
        return scopedKeymaps[scope]
    }

    private mutating func run(_ line: String, count: Int?) -> Outcome {
        let invocation = CommandInvocation(parsing: line, count: count)
        if invocation.name.hasPrefix("mode."), let target = Mode(rawValue: String(invocation.name.dropFirst(5))) {
            enter(target)
        }
        return .run(invocation)
    }

    private mutating func reset() {
        pending = []
        count = nil
    }
}

/// A command with its arguments, as bound to a key or typed after `:`. `"pin.jump 3"` is `pin.jump` with `["3"]`.
public struct CommandInvocation: Equatable, Sendable {
    public let name: String
    public let arguments: [String]
    /// The count typed before the keys (`3j`), if any.
    public let count: Int?
    /// What it acts on instead of what the cursor is on: a right-click menu names the thing clicked. Keys and `:`
    /// never set it.
    public let target: CommandTarget?

    public init(name: String, arguments: [String] = [], count: Int? = nil, target: CommandTarget? = nil) {
        self.name = name
        self.arguments = arguments
        self.count = count
        self.target = target
    }

    public init(parsing line: String, count: Int? = nil) {
        let words = CommandInvocation.split(line)
        self.init(name: words.first ?? "", arguments: Array(words.dropFirst()), count: count)
    }

    /// Splits on spaces, keeping `"double quoted"` words together.
    static func split(_ line: String) -> [String] {
        var words: [String] = []
        var current = ""
        var quoted = false
        for char in line {
            if char == "\"" {
                quoted.toggle()
            } else if char == " ", !quoted {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else {
                current.append(char)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words
    }
}

/// Which views draw a terminal. INSERT sends every key to a terminal, so in a view without one it sends them to
/// nothing (⌘K and every key included): a view that shows none is never left in INSERT.
public enum TerminalViews {
    /// Only Sessions has terminals; `nil` (no view known) is left alone.
    public static func hasTerminal(_ view: String?) -> Bool {
        guard let view else { return true }
        return view == "sessions" || view.hasPrefix("sessions")
    }
}
