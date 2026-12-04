import Foundation

/// A session with many PRs shows only what needs you as full cards: the failing one, the one in review. Green and
/// approved ones shrink to a line, merged and closed ones fold into a count.
public struct PullTriage: Equatable, Sendable {
    /// From this many tracked PRs the rail triages; fewer are all full cards, as before.
    public static let manyFrom = 4

    public enum Why: String, Equatable, Sendable {
        case failing, review, unknown
    }

    public struct Quiet: Equatable, Sendable {
        public var ref: PullRef
        public var title: String
        /// `approved`, `green`, `running`, `draft`, `waiting for review`.
        public var word: String
        /// Still running (checks pending) rather than settled.
        public var running: Bool
    }

    /// The ones that need you, in the order given.
    public var needsYou: [(ref: PullRef, why: Why)]
    public var quiet: [Quiet]
    /// Merged and closed ones: shown as a count.
    public var finished: [PullRef]

    public static func == (lhs: PullTriage, rhs: PullTriage) -> Bool {
        lhs.needsYou.map(\.ref) == rhs.needsYou.map(\.ref) && lhs.needsYou.map(\.why) == rhs.needsYou.map(\.why)
            && lhs.quiet == rhs.quiet && lhs.finished == rhs.finished
    }

    /// Whether `count` tracked PRs are triaged.
    public static func isMany(_ count: Int) -> Bool { count >= manyFrom }

    /// Sorts `refs` by what `pull` knows of each. A PR heed has no facts of yet counts as needing you: its card says
    /// so and offers a retry.
    public static func of(_ refs: [PullRef], pull: (PullRef) -> PullRequest?) -> PullTriage {
        var triage = PullTriage(needsYou: [], quiet: [], finished: [])
        for ref in refs {
            guard let pull = pull(ref) else {
                triage.needsYou.append((ref, .unknown))
                continue
            }
            guard pull.state == .open else {
                triage.finished.append(ref)
                continue
            }
            if pull.checks.failed > 0 {
                triage.needsYou.append((ref, .failing))
            } else if pull.review == .changesRequested || pull.unresolvedThreads > 0 {
                triage.needsYou.append((ref, .review))
            } else {
                triage.quiet.append(Quiet(
                    ref: ref, title: pull.title, word: word(pull), running: pull.checks.pending > 0
                ))
            }
        }
        return triage
    }

    private static func word(_ pull: PullRequest) -> String {
        if pull.isDraft { return "draft" }
        if pull.review == .approved { return "approved" }
        if pull.checks.pending > 0 { return "running" }
        if pull.checks.passed > 0 { return "green" }
        return "waiting for review"
    }

    /// The header's counts after the total: `1 failing · 1 review · 2 green · 3 merged`; empty ones left out.
    public var summary: String {
        let failing = needsYou.count { $0.why == .failing }
        let review = needsYou.count { $0.why == .review }
        var parts: [String] = []
        if failing > 0 { parts.append("\(failing) failing") }
        if review > 0 { parts.append("\(review) review") }
        let green = quiet.count { $0.word == "approved" || $0.word == "green" }
        if green > 0 { parts.append("\(green) green") }
        if quiet.count > green { parts.append("\(quiet.count - green) waiting") }
        if !finished.isEmpty { parts.append("\(finished.count) merged") }
        return parts.joined(separator: " · ")
    }
}
