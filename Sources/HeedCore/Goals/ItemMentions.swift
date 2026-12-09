import Foundation

/// The pull requests and issues a goal item's words name without a URL: `org/repo#12`, `repo#12`, `PR 12`, `issue #12`
/// and a bare `#12`. A hand-added item may say "review #14" and nothing more, and the item is about someone's work all
/// the same: heed asks who wrote it before it sets anything up for it (`ExternalGate`).
///
/// Conservative by construction: a mention that cannot be pinned to one repo (a `repo#12` whose repo the goal does not
/// have, or has twice; a bare `#12` or `PR 12` in a goal that works in several repos) is `.unresolved`, which the gate
/// reads as an author it could not read, and holds back. A URL is not parsed here (`PromptLink` reads those).
public enum ItemMentions {
    public enum Mention: Hashable, Sendable {
        /// `org/repo#12` with no word on whether it is a pull request or an issue: the gate asks `gh` for both.
        case place(String)
        case pull(PullRef)
        case issue(IssueRef)
        /// Named, but not to one repo: the words as they were written.
        case unresolved(String)

        /// What a subject for the gate is made from.
        public var subject: ExternalGate.Subject {
            switch self {
            case let .place(text): .place(text)
            case let .pull(ref): ExternalGate.Subject(.pull(ref))
            case let .issue(ref): ExternalGate.Subject(.issue(ref))
            case let .unresolved(words): .place(words)
            }
        }
    }

    /// The mentions in `text`, once each, in the order they come. `repos` are the repos the goal works in.
    public static func find(in text: String, repos: [Repo]) -> [Mention] {
        var rest = text
        var found: [Mention] = []
        func add(_ mention: Mention) { if !found.contains(mention) { found.append(mention) } }
        let known = distinct(repos)

        // A URL is read by `PromptLink`; its fragments (`/pull/3#issuecomment-9`) must not be read again here.
        _ = take(#"https?://\S+"#, from: &rest) { _ in }
        // `org/repo#12`.
        _ = take(#"(?<![\w/.#-])([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)#(\d+)\b"#, from: &rest) { groups in
            add(.place("\(groups[0])/\(groups[1])#\(groups[2])"))
        }
        // `repo#12`: the repo by its name, when the goal has exactly one by it.
        _ = take(#"(?<![\w/.#-])([A-Za-z0-9_][A-Za-z0-9_.-]*)#(\d+)\b"#, from: &rest) { groups in
            let named = known.filter { $0.name.caseInsensitiveCompare(groups[0]) == .orderedSame }
            guard named.count == 1 else { return add(.unresolved("\(groups[0])#\(groups[1])")) }
            add(.place("\(named[0].slug)#\(groups[1])"))
        }
        // `PR 12`, `pull request #12`, `issue 12`.
        let words = #"(?<![\w/#])(PR|pull request|pull|issue)\s*#?(\d+)\b"#
        _ = take(words, from: &rest, options: .caseInsensitive) { groups in
            guard known.count == 1,
                  let number = Int(groups[1]) else { return add(.unresolved("\(groups[0]) \(groups[1])")) }
            let isIssue = groups[0].lowercased() == "issue"
            add(isIssue ? .issue(IssueRef(repo: known[0], number: number)) : .pull(PullRef(
                repo: known[0], number: number
            )))
        }
        // A bare `#12`.
        _ = take(#"(?<![\w/#&])#(\d+)\b"#, from: &rest) { groups in
            guard known.count == 1 else { return add(.unresolved("#\(groups[0])")) }
            add(.place("\(known[0].slug)#\(groups[0])"))
        }
        return found
    }

    /// The repos of a goal's items: those its PR and issue links name, and the tracker's.
    public static func repos(of items: [GoalItem], tracker: String? = nil) -> [Repo] {
        var repos: [Repo] = []
        let targets = items.flatMap { $0.links.filter { $0.kind == .pr || $0.kind == .issue }.map(\.target) }
            + items.compactMap { $0.sourced?.ref } + [tracker].compactMap(\.self)
        for target in targets {
            let slug = target.split(separator: "#").first.map(String.init) ?? target
            let parts = slug.split(separator: "/")
            if parts.count == 2 { repos.append(Repo(org: String(parts[0]), name: String(parts[1]))) }
        }
        return distinct(repos)
    }

    private static func distinct(_ repos: [Repo]) -> [Repo] {
        var seen: Set<String> = []
        return repos.filter { seen.insert($0.slug.lowercased()).inserted }
    }

    /// Calls `body` with the groups of each match of `pattern` and blanks the match out of `text`, so a later pattern
    /// does not read it again.
    private static func take(
        _ pattern: String, from text: inout String, options: NSRegularExpression.Options = [],
        _ body: ([String]) -> Void
    ) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return 0 }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var blanked = text
        for match in matches {
            let groups = (1 ..< max(match.numberOfRanges, 1)).compactMap { index -> String? in
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
            body(groups)
            if let range = Range(match.range, in: blanked) {
                blanked.replaceSubrange(range, with: String(repeating: " ", count: blanked[range].count))
            }
        }
        text = blanked
        return matches.count
    }
}
