/// What a character typed in HINT does. Row labels are matched ignoring case; an uppercase letter anywhere in one
/// jumps and enters INSERT (or opens the row), which is what `F` used to do. Key labels (`HintKeys`: `gs`, `gb`, `gG`)
/// match exactly and run the command. Both sets are prefix-free (`HintLabels`), so a typed prefix narrows and a
/// complete label acts at once. Once a key narrowed the set HINT never lets go: a key that continues no label is
/// ignored and the typed keys stay; Backspace takes one back, Esc cancels. Only a first key that starts no label is not
/// swallowed: it leaves HINT and runs as the NORMAL key it is, so "type a key to run it" works for every key no label
/// uses.
public enum HintTyping {
    public enum Outcome: Equatable, Sendable {
        /// Keep waiting for more of a label.
        case wait(typed: String, thenInsert: Bool)
        case jump(label: String, thenInsert: Bool)
        /// A key label is complete: run the command it names.
        case run(keys: String)
        /// A later key continues no label: stay in HINT with what was typed.
        case stay
        /// The first key starts no label: leave HINT and let NORMAL have the key.
        case passThrough
    }

    public static func type(
        _ key: String, typed: String, thenInsert: Bool, labels: [String], keys: [String] = []
    ) -> Outcome {
        let exact = typed + key
        let keyMatches = keys.filter { $0.hasPrefix(exact) }
        if keyMatches.contains(exact) { return .run(keys: exact) }
        if !keyMatches.isEmpty { return .wait(typed: exact, thenInsert: thenInsert) }
        let lower = key.lowercased()
        let insert = thenInsert || key != lower
        let next = typed.lowercased() + lower
        let matches = labels.filter { $0.hasPrefix(next) }
        if matches.count == 1, let only = matches.first, only == next { return .jump(label: only, thenInsert: insert) }
        if matches.isEmpty { return typed.isEmpty ? .passThrough : .stay }
        return .wait(typed: next, thenInsert: insert)
    }

    /// Backspace: the typed keys without the last one.
    public static func back(typed: String) -> String { String(typed.dropLast()) }
}
