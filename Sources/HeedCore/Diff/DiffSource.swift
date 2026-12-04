import Foundation

/// What the Changes modal shows the changes of: the session's worktree, one pull request the session opened, or all
/// of them. The scope bar (All, Committed, Staged, Unstaged) is the worktree's; a pull request has one diff.
public enum DiffSource: Hashable, Sendable {
    case worktree
    case pull(PullRef)
    case allPulls

    public var isWorktree: Bool { self == .worktree }

    /// The argument of `diff.source`: `worktree`, `pulls`, or `acme/docs#12`.
    public var argument: String {
        switch self {
        case .worktree: "worktree"
        case .allPulls: "pulls"
        case let .pull(ref): "\(ref.repo.slug)#\(ref.number)"
        }
    }

    public init?(argument: String) {
        switch argument {
        case "worktree": self = .worktree
        case "pulls": self = .allPulls
        default:
            let parts = argument.split(separator: "#", maxSplits: 1)
            guard parts.count == 2, let number = Int(parts[1]) else { return nil }
            let slug = parts[0].split(separator: "/", maxSplits: 1)
            guard slug.count == 2 else { return nil }
            self = .pull(PullRef(repo: Repo(org: String(slug[0]), name: String(slug[1])), number: number))
        }
    }
}

/// One line of the scope menu: the worktree, a pull request, or all of them, with what to know before choosing it.
public struct DiffSourceOption: Hashable, Sendable, Identifiable {
    public var id: String { source.argument }
    public var source: DiffSource
    /// `Worktree`, `Pull request #2841`, `All open PRs`.
    public var title: String
    /// Under the title: the worktree's size, a PR's title, how many are open.
    public var detail: String
    /// At the right: a PR's checks and review (`1 failing · changes asked`).
    public var status: String
    public var statusIsProblem: Bool
}

public enum DiffSources {
    /// The menu: the worktree first, then each open pull request the session opened, then all of them (when there
    /// are two or more). `pulls` are the session's tracked PRs as last read, in the order it opened them; one that is
    /// not open is left out.
    public static func options(worktreeSummary: String, pulls: [PullRequest]) -> [DiffSourceOption] {
        var options = [DiffSourceOption(
            source: .worktree, title: "Worktree", detail: worktreeSummary, status: "", statusIsProblem: false
        )]
        let open = pulls.filter { $0.state == .open }
        for pull in open {
            let status = status(of: pull)
            options.append(DiffSourceOption(
                source: .pull(pull.ref), title: "Pull request #\(pull.ref.number)", detail: pull.title,
                status: status.text, statusIsProblem: status.problem
            ))
        }
        if open.count > 1 {
            options.append(DiffSourceOption(
                source: .allPulls, title: "All open PRs", detail: "\(open.count) open", status: "",
                statusIsProblem: false
            ))
        }
        return options
    }

    /// Checks then review, as the menu says them: `1 failing · changes asked`, `approved · green`.
    public static func status(of pull: PullRequest) -> (text: String, problem: Bool) {
        var parts: [String] = []
        var problem = false
        let checks = pull.checks
        if checks.failed > 0 {
            parts.append("\(checks.failed) failing")
            problem = true
        } else if checks.pending > 0 {
            parts.append("\(checks.pending) running")
        }
        switch pull.review {
        case .approved: parts.append("approved")
        case .changesRequested:
            parts.append("changes asked")
            problem = true
        case .reviewRequired, nil: break
        }
        if checks.failed == 0, checks.pending == 0, checks.passed > 0 { parts.append("green") }
        if pull.isDraft { parts.append("draft") }
        return (parts.joined(separator: " · "), problem)
    }

    /// The source after `source` in the menu's order, wrapping; `]p` and `[p`.
    public static func step(from source: DiffSource, by delta: Int, in options: [DiffSourceOption]) -> DiffSource {
        guard !options.isEmpty else { return .worktree }
        let index = options.firstIndex { $0.source == source } ?? 0
        return options[((index + delta) % options.count + options.count) % options.count].source
    }
}

/// Where a note written in the diff goes.
public enum NoteTarget: String, Hashable, Sendable {
    /// Queued for the session's agent, with the PR's feedback when the session has one.
    case agent
    /// Posted to GitHub as a review comment on the pull request.
    case prComment
}

public extension FileDiff {
    /// The row of the unified diff a new-side line is drawn on, for a note card to sit under.
    func row(forNewLine line: Int) -> Int? {
        rows.firstIndex { row in
            if case let .line(_, diffLine) = row { diffLine.newNumber == line } else { false }
        }
    }

    /// The new-side lines the unified rows `range` cover, with the side GitHub names each end by: a comment on a
    /// deleted line is on the old side (`LEFT`), else the new (`RIGHT`).
    func commentSpan(rows range: ClosedRange<Int>) -> ReviewCommentSpan? {
        let all = rows
        var picked: [(number: Int, side: ReviewCommentSpan.Side)] = []
        for index in range where all.indices.contains(index) {
            guard case let .line(_, line) = all[index] else { continue }
            if let new = line.newNumber {
                picked.append((new, .right))
            } else if let old = line.oldNumber {
                picked.append((old, .left))
            }
        }
        guard let first = picked.first, let last = picked.last else { return nil }
        // A range that crosses sides cannot be one GitHub comment: it ends on the new side.
        if first.side != last.side {
            let rights = picked.filter { $0.side == .right }
            guard let start = rights.first, let end = rights.last else { return nil }
            return ReviewCommentSpan(start: start.number, end: end.number, side: .right)
        }
        return ReviewCommentSpan(start: first.number, end: last.number, side: first.side)
    }
}

/// The lines a review comment is on: one, or a range on one side of the diff.
public struct ReviewCommentSpan: Hashable, Sendable {
    public enum Side: String, Hashable, Sendable { case left = "LEFT", right = "RIGHT" }

    public var start: Int
    public var end: Int
    public var side: Side

    public var isRange: Bool { end > start }
}

public enum NoteTitle {
    /// What the composer says it is about: `Line 11 · RedirectFile.cs`, `Lines 11 to 12 · RedirectFile.cs`.
    public static func composer(path: String, start: Int, end: Int?) -> String {
        let name = (path as NSString).lastPathComponent
        guard let end, end > start else { return "Line \(start) · \(name)" }
        return "Lines \(start) to \(end) · \(name)"
    }
}
