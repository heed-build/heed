/// A session's tracked PRs for the rail: every open one is a full card, most urgent first (failing, in review, then
/// running, waiting and green ones); merged and closed ones fold into a count. How many are open never turns a card
/// into a line: lines and counts belong to a row's strip and the popout.
public struct PullTriage: Equatable, Sendable {
    /// From this many tracked items the rail folds the finished ones into a count; fewer are all shown, as before.
    public static let manyFrom = 4

    /// What an open PR is doing, most urgent first.
    public enum Why: String, Equatable, Sendable, Comparable {
        case failing, review, unknown, running, waiting, green

        private var rank: Int { [Why.failing, .review, .unknown, .running, .waiting, .green].firstIndex(of: self)! }
        public static func < (lhs: Why, rhs: Why) -> Bool { lhs.rank < rhs.rank }
    }

    /// The open ones, each a full card, most urgent first; ties keep the order given.
    public var open: [(ref: PullRef, why: Why)]
    /// Merged and closed ones: shown as a count.
    public var finished: [PullRef]

    public static func == (lhs: PullTriage, rhs: PullTriage) -> Bool {
        lhs.open.map(\.ref) == rhs.open.map(\.ref) && lhs.open.map(\.why) == rhs.open.map(\.why)
            && lhs.finished == rhs.finished
    }

    /// Whether `count` tracked PRs are triaged.
    public static func isMany(_ count: Int) -> Bool { count >= manyFrom }

    /// Sorts `refs` by what `pull` knows of each. A PR heed has no facts of yet counts as open: its card says so and
    /// offers a retry.
    public static func of(_ refs: [PullRef], pull: (PullRef) -> PullRequest?) -> PullTriage {
        var triage = PullTriage(open: [], finished: [])
        var open: [(ref: PullRef, why: Why)] = []
        for ref in refs {
            guard let pull = pull(ref) else {
                open.append((ref, .unknown))
                continue
            }
            guard pull.state == .open else {
                triage.finished.append(ref)
                continue
            }
            open.append((ref, why(pull)))
        }
        // Stable: ties keep the order given.
        triage.open = open.enumerated().sorted { ($0.element.why, $0.offset) < ($1.element.why, $1.offset) }
            .map(\.element)
        return triage
    }

    private static func why(_ pull: PullRequest) -> Why {
        if pull.checks.failed > 0 { return .failing }
        if pull.review == .changesRequested || pull.unresolvedThreads > 0 { return .review }
        if pull.isDraft { return .waiting }
        if pull.review == .approved { return .green }
        if pull.checks.pending > 0 { return .running }
        return pull.checks.passed > 0 ? .green : .waiting
    }

    /// The merged count lives in one place, the fold row under the cards (`31 merged`), so the header's line and the
    /// fold never say it twice. Nil when nothing finished.
    public var mergedLabel: String? { finished.isEmpty ? nil : "\(finished.count) merged" }

    /// The header's line under `Pull requests`: `1 failing · 1 review · 2 green`; empty ones left out, and never the
    /// merged count (`mergedLabel`).
    public var summary: String {
        var parts: [String] = []
        for (why, word) in [(Why.failing, "failing"), (.review, "review"), (.green, "green")] {
            let n = open.count { $0.why == why }
            if n > 0 { parts.append("\(n) \(word)") }
        }
        let waiting = open.count { $0.why == .running || $0.why == .waiting }
        if waiting > 0 { parts.append("\(waiting) waiting") }
        return parts.joined(separator: " · ")
    }
}
