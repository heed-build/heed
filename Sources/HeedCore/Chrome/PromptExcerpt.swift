import Foundation

/// A prompt quoted on one line: its links become chips (board `prompt-cases`). A GitHub issue or PR is `#N repo`, any
/// other site its host and the end of its path, several links are chips and a count; query strings, fragments and
/// tracking parameters are never shown. The same rule applies wherever a prompt is quoted. Pure.
public enum PromptExcerpt {
    /// Links shown as chips before the rest fold into `+N`.
    public static let chips = 2

    public enum Token: Equatable, Sendable {
        case text(String)
        case issue(IssueRef, url: String)
        case pull(PullRef, url: String)
        /// Any other address: its host, the end of its path (`…/search`; nil for none) and the address without query.
        case link(host: String, tail: String?, url: String)
        /// The links that did not get a chip.
        case more(Int)

        /// The address a chip opens and its hover names: never with a query string or fragment.
        public var url: String? {
            switch self {
            case let .issue(_, url), let .pull(_, url), let .link(_, _, url): url
            case .text, .more: nil
            }
        }

        /// The chip as plain words, for a place that cannot draw one.
        public var plain: String {
            switch self {
            case let .text(text): text
            case let .issue(ref, _): "#\(ref.number) \(ref.repo.name)"
            case let .pull(ref, _): "#\(ref.number) \(ref.repo.name)"
            case let .link(host, tail, _): tail.map { "\(host) \($0)" } ?? host
            case let .more(count): "+\(count)"
            }
        }
    }

    /// The prompt as text and chips, on one line. One link stays where it was written; two or more lead as chips with
    /// `+N` for those past the second, and the words follow without them.
    public static func tokens(_ prompt: String) -> [Token] {
        var words: [Word] = []
        var links: [Token] = []
        var seen = Set<String>()
        for raw in prompt.split(whereSeparator: \.isWhitespace) {
            if let link = parse(String(raw)) {
                guard let url = link.url, seen.insert(url).inserted else { continue }
                words.append(.link(links.count))
                links.append(link)
            } else {
                words.append(.text(String(raw)))
            }
        }
        if links.count < 2 {
            var out: [Token] = []
            var run: [String] = []
            func flush() {
                if !run.isEmpty { out.append(.text(run.joined(separator: " "))) }
                run = []
            }
            for word in words {
                switch word {
                case let .text(text): run.append(text)
                case let .link(index):
                    flush()
                    out.append(links[index])
                }
            }
            flush()
            return out
        }
        var out = Array(links.prefix(chips))
        if links.count > chips { out.append(.more(links.count - chips)) }
        let text = words.compactMap { if case let .text(text) = $0 { text } else { nil } }.joined(separator: " ")
        if !text.isEmpty { out.append(.text(text)) }
        return out
    }

    /// The same, as one plain line: `#88 docs-toolkit Fix the broken anchors`.
    public static func plain(_ prompt: String) -> String {
        tokens(prompt).map(\.plain).joined(separator: " ")
    }

    /// `text` as it is, or as `plain` when it holds a link: for a title or a line that is a prompt until heed names it.
    public static func line(_ text: String) -> String { text.contains("://") ? plain(text) : text }

    private enum Word {
        case text(String)
        case link(Int)
    }

    private static let edge = CharacterSet(charactersIn: ".,;:!?)]}>\"'")
    private static let lead = CharacterSet(charactersIn: "([<\"'")

    /// A word that is an http(s) address, whatever brackets and stops sit around it.
    private static func parse(_ word: String) -> Token? {
        var text = Substring(word)
        while let first = text.unicodeScalars.first, lead.contains(first) {
            text = text.dropFirst()
        }
        while let last = text.unicodeScalars.last, edge.contains(last) {
            text = text.dropLast()
        }
        let lower = text.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://"),
              var parts = URLComponents(string: String(text)), let host = parts.host?.lowercased(), !host.isEmpty
        else { return nil }
        parts.query = nil
        parts.fragment = nil
        parts.user = nil
        parts.password = nil
        parts.scheme = parts.scheme?.lowercased()
        parts.host = host
        var path = parts.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        parts.path = path
        let url = parts.string ?? String(text)
        let segments = path.split(separator: "/").map(String.init)
        if host == "github.com" || host == "www.github.com", segments.count >= 4, let number = Int(segments[3]) {
            let repo = Repo(org: segments[0], name: segments[1])
            // The page of the issue or PR itself, not a tab of it.
            let page = "https://github.com/\(repo.slug)/\(segments[2])/\(number)"
            if segments[2] == "issues" { return .issue(IssueRef(repo: repo, number: number), url: page) }
            if segments[2] == "pull" { return .pull(PullRef(repo: repo, number: number), url: page) }
        }
        return .link(host: host, tail: tail(of: segments), url: url)
    }

    private static func tail(of segments: [String]) -> String? {
        guard let last = segments.last else { return nil }
        let shown = last.count > 24 ? String(last.prefix(23)) + "…" : last
        return segments.count > 1 ? "…/\(shown)" : "/\(shown)"
    }
}
