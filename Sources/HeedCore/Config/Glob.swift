import Foundation

/// Shell-style globs, case-insensitive: `*` any run, `?` one character, `a|b` either.
public enum Glob {
    public static func matches(_ pattern: String, _ text: String) -> Bool {
        pattern.split(separator: "|").contains { one(Array($0.lowercased()), Array(text.lowercased())) }
    }

    private static func one(_ pattern: [Character], _ text: [Character]) -> Bool {
        var (p, t) = (0, 0)
        var star: Int?
        var mark = 0
        while t < text.count {
            if p < pattern.count, pattern[p] == "?" || pattern[p] == text[t] {
                p += 1
                t += 1
            } else if p < pattern.count, pattern[p] == "*" {
                star = p
                mark = t
                p += 1
            } else if let star {
                p = star + 1
                mark += 1
                t = mark
            } else {
                return false
            }
        }
        while p < pattern.count, pattern[p] == "*" {
            p += 1
        }
        return p == pattern.count
    }
}
