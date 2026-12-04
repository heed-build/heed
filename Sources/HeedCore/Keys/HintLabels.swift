/// Home-row hint labels: one letter each when they fit, else two letters for all, so no label is a prefix of another.
/// The key labels HINT shows beside the views (`gs`, `gb`, `gG`) are part of the same set: a row label never starts a
/// key label nor is started by one (compared ignoring case, as HINT matches row labels), so a typed prefix always
/// narrows to labels and no timeout is needed to tell `g` the row from `g` of `gb`.
public enum HintLabels {
    public static let alphabet = Array("asdfghjklqwertyuiopzxcvbnm").map(String.init)

    /// `count` row labels that clash with none of `keys`.
    public static func generate(count: Int, avoiding keys: [String] = []) -> [String] {
        let avoided = keys.map { $0.lowercased() }
        func free(_ label: String) -> Bool {
            !avoided.contains { $0.hasPrefix(label) || label.hasPrefix($0) }
        }
        let singles = alphabet.filter(free)
        if count <= singles.count { return Array(singles.prefix(count)) }
        var labels: [String] = []
        for first in alphabet {
            for second in alphabet where free(first + second) {
                labels.append(first + second)
                if labels.count == count { return labels }
            }
        }
        return labels
    }

    /// The first two labels where one is a prefix of the other (or they are equal), nil when the set is prefix-free.
    public static func clash(in labels: [String]) -> (String, String)? {
        for (index, label) in labels.enumerated() {
            for other in labels[(index + 1)...] where label.hasPrefix(other) || other.hasPrefix(label) {
                return (label, other)
            }
        }
        return nil
    }

    /// `labels` without the ones a longer label starts with (and without repeats): what is left is prefix-free, so a
    /// typed label either completes or needs more keys, never both.
    public static func prefixFree(_ labels: [String]) -> [String] {
        var seen = Set<String>()
        let unique = labels.filter { seen.insert($0).inserted }
        return unique.filter { label in !unique.contains { $0 != label && $0.hasPrefix(label) } }
    }
}
