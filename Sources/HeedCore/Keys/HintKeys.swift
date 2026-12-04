/// The key labels HINT draws beside the views (`gs` Sessions, `gb` Browse, `gG` Goals, `gr` Recall, `gi` Insights), as
/// the live keymap binds them, and what the status card says while one is being typed. They match exactly (`G` is not
/// `g`), where row labels ignore case.
public enum HintKeys {
    public struct Label: Equatable, Sendable {
        public var keys: String
        public var command: String
        public var title: String
    }

    /// The view-switching sequences of `keymap` made of plain characters, prefix-free.
    public static func labels(in keymap: Keymap) -> [Label] {
        let all: [Label] = keymap.bindings.compactMap { binding in
            guard binding.command.hasPrefix("view."),
                  !binding.keys.isEmpty,
                  binding.keys.allSatisfy({ $0.modifiers.isEmpty && !$0.isNamed })
            else { return nil }
            return Label(
                keys: binding.keys.map(\.key).joined(), command: binding.command,
                title: String(binding.command.dropFirst("view.".count)).capitalized
            )
        }
        let kept = Set(HintLabels.prefixFree(all.map(\.keys)))
        var seen = Set<String>()
        return all.filter { kept.contains($0.keys) && seen.insert($0.keys).inserted }
    }

    /// The labels `typed` can still become.
    public static func matching(_ typed: String, in labels: [Label]) -> [Label] {
        labels.filter { $0.keys.hasPrefix(typed) }
    }

    /// The status card's crumb: `Hint · type a key`, or `Hint · g …` once a key narrowed the set.
    public static func crumb(typed: String) -> String {
        typed.isEmpty ? "Hint · type a key" : "Hint · \(typed) …"
    }

    /// What can follow `typed`: `b Browse · G Goals`, then the way out. Empty before a key is typed.
    public static func follow(typed: String, in labels: [Label]) -> String {
        guard !typed.isEmpty else { return "" }
        let rest = matching(typed, in: labels).map { "\($0.keys.dropFirst(typed.count)) \($0.title)" }
        return (rest + ["⌫ back", "⎋ cancel"]).joined(separator: " · ")
    }
}
