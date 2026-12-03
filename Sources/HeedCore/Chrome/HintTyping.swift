/// What a character typed in HINT does. Labels are matched ignoring case; an uppercase letter anywhere in a label
/// jumps and enters INSERT (or opens the row), which is what `F` used to do. A first key that starts no label is not
/// swallowed: it leaves HINT and runs as the NORMAL key it is, so HINT's "type a key to run it" works for every key
/// no label uses.
public enum HintTyping {
    public enum Outcome: Equatable, Sendable {
        /// Keep waiting for more of a label.
        case wait(typed: String, thenInsert: Bool)
        case jump(label: String, thenInsert: Bool)
        /// A later letter matched nothing: leave HINT, as before.
        case leave
        /// The first key starts no label: leave HINT and let NORMAL have the key.
        case passThrough
    }

    public static func type(_ key: String, typed: String, thenInsert: Bool, labels: [String]) -> Outcome {
        let lower = key.lowercased()
        let insert = thenInsert || key != lower
        let next = typed + lower
        let matches = labels.filter { $0.hasPrefix(next) }
        if matches.count == 1, let only = matches.first, only == next { return .jump(label: only, thenInsert: insert) }
        if matches.isEmpty { return typed.isEmpty ? .passThrough : .leave }
        return .wait(typed: next, thenInsert: insert)
    }
}
