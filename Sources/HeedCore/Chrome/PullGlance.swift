import Foundation

/// A session row's second line: its open PRs at a glance, with no words (boards `row-pr-states` and
/// `row-pr-popovers`). Up to three open PRs are one pip each (a state glyph, a comment count, a bolt when heed works
/// on it); from four up the pips become counts by state. Merged and closed PRs never show. Pure, so the sorting into
/// states is tested apart from the view.
public enum PullGlance {
    /// From this many open PRs the strip shows counts, not pips.
    public static let countsFrom = 4

    /// What an open PR is doing, as its pip draws it: a red cross, a ring-dot, a merge glyph, a quiet check.
    public enum State: String, Equatable, Sendable, CaseIterable {
        case failing, running, ready, waiting

        /// Most urgent first: the failing one needs you, the ready one wants one click, the running one waits.
        public var urgency: Int {
            switch self {
            case .failing: 0
            case .ready: 1
            case .running: 2
            case .waiting: 3
            }
        }

        public var word: String {
            switch self {
            case .failing: "failing"
            case .running: "running"
            case .ready: "ready to merge"
            case .waiting: "waiting"
            }
        }
    }

    /// One open PR's facts for the glance.
    public struct Pip: Equatable, Sendable, Identifiable {
        public var ref: PullRef
        public var title: String
        public var state: State
        /// Open review threads.
        public var comments: Int
        /// Changes were requested: the comment count is amber.
        public var changesRequested: Bool
        /// Heed is working on it now (a get it green run, a helper): the bolt.
        public var working: Bool
        public var isDraft: Bool
        public var review: ReviewDecision?
        public var checks: CheckSummary
        public var id: String { ref.description }

        /// `waiting` names what it waits on: a draft, an approval it has, or a review it lacks.
        public var word: String {
            guard state == .waiting else { return state.word }
            if isDraft { return "draft" }
            if review == .approved { return "approved" }
            return "in review"
        }

        /// The hover of one pip: `#2841 failing · 2 comments · heed is on it`.
        public var hover: String {
            var parts = ["#\(ref.number) \(word)"]
            if comments > 0 { parts.append(comments == 1 ? "1 comment" : "\(comments) comments") }
            if changesRequested { parts.append("changes requested") }
            if working { parts.append("heed is on it") }
            return parts.joined(separator: " · ")
        }
    }

    /// The four counts a strip with many PRs shows, in the order it shows them.
    public enum Kind: String, Equatable, Sendable, CaseIterable {
        case running, failing, comments, ready

        public var word: String {
            switch self {
            case .running: "running"
            case .failing: "failing"
            case .comments: "with comments"
            case .ready: "ready to merge"
            }
        }
    }

    public struct Count: Equatable, Sendable, Identifiable {
        public var kind: Kind
        public var number: Int
        /// Comments only: changes were requested on one of them.
        public var amber: Bool
        public var id: Kind { kind }
    }

    public enum Strip: Equatable, Sendable {
        case empty
        case pips([Pip])
        case counts([Count])
    }

    /// The state of one open PR. `ready` is the merge verdict when the caller has one (the PR's detail was read);
    /// without it, a PR whose checks passed, that is no draft and has no open review is ready.
    public static func state(of pull: PullRequest, ready: Bool? = nil) -> State {
        if pull.checks.failed > 0 { return .failing }
        if pull.checks.pending > 0 { return .running }
        let verdict = ready ?? (
            !pull.isDraft && pull.checks.passed > 0 && pull.unresolvedThreads == 0
                && (pull.review == .approved || pull.review == nil)
        )
        return verdict ? .ready : .waiting
    }

    /// The open PRs of `refs` as pips, most urgent first (ties keep the order given). A PR heed has no facts of, and
    /// a merged or closed one, leaves nothing to draw.
    public static func pips(
        _ refs: [PullRef], pull: (PullRef) -> PullRequest?, ready: (PullRef) -> Bool? = { _ in nil },
        working: (PullRef) -> Bool = { _ in false }
    ) -> [Pip] {
        let all: [Pip] = refs.compactMap { ref in
            guard let pull = pull(ref), pull.state == .open else { return nil }
            // The merge verdict can cost a computation: asked only of a PR whose checks settled.
            let settled = pull.checks.failed == 0 && pull.checks.pending == 0
            return Pip(
                ref: ref, title: pull.title, state: state(of: pull, ready: settled ? ready(ref) : nil),
                comments: pull.unresolvedThreads,
                changesRequested: pull.review == .changesRequested, working: working(ref), isDraft: pull.isDraft,
                review: pull.review, checks: pull.checks
            )
        }
        return all.enumerated().sorted { ($0.element.state.urgency, $0.offset) < ($1.element.state.urgency, $1.offset) }
            .map(\.element)
    }

    /// The strip for `pips`: nothing for none, a pip each for up to three, counts from four.
    public static func strip(_ pips: [Pip]) -> Strip {
        if pips.isEmpty { return .empty }
        if pips.count < countsFrom { return .pips(pips) }
        return .counts(counts(pips))
    }

    /// Running, failing, comments, ready; zeros left out. A PR counts once as running, failing or ready, and its open
    /// threads add to the comment count whatever its state.
    public static func counts(_ pips: [Pip]) -> [Count] {
        var out: [Count] = []
        for kind in Kind.allCases {
            let number: Int = switch kind {
            case .running: pips.count { $0.state == .running }
            case .failing: pips.count { $0.state == .failing }
            case .ready: pips.count { $0.state == .ready }
            case .comments: pips.reduce(0) { $0 + $1.comments }
            }
            guard number > 0 else { continue }
            out.append(Count(
                kind: kind,
                number: number,
                amber: kind == .comments && pips.contains { $0.changesRequested }
            ))
        }
        return out
    }

    /// The hover of a strip: `4 running · 1 failing · 6 with comments · 3 ready to merge`, or one pip's line each.
    public static func hover(_ strip: Strip) -> String {
        switch strip {
        case .empty: ""
        case let .pips(pips): pips.map(\.hover).joined(separator: "\n")
        case let .counts(counts): counts.map { "\($0.number) \($0.kind.word)" }.joined(separator: " · ")
        }
    }

    // MARK: The popover

    /// The chips of the popover for many: All, then the four counts' kinds that exist.
    public enum Filter: Equatable, Sendable, Hashable {
        case all
        case kind(Kind)

        public var title: String {
            switch self {
            case .all: "All"
            case let .kind(kind): kind.rawValue
            }
        }
    }

    public struct Chip: Equatable, Sendable, Identifiable {
        public var filter: Filter
        public var number: Int
        public var id: Filter { filter }
    }

    /// `All 12` and one chip per kind that has PRs. Comments count PRs with open threads here (the rows it filters),
    /// not threads.
    public static func chips(_ pips: [Pip]) -> [Chip] {
        var out = [Chip(filter: .all, number: pips.count)]
        for kind in Kind.allCases {
            let number = pips.count { matches($0, .kind(kind)) }
            if number > 0 { out.append(Chip(filter: .kind(kind), number: number)) }
        }
        return out
    }

    public static func matches(_ pip: Pip, _ filter: Filter) -> Bool {
        switch filter {
        case .all: true
        case .kind(.running): pip.state == .running
        case .kind(.failing): pip.state == .failing
        case .kind(.ready): pip.state == .ready
        case .kind(.comments): pip.comments > 0
        }
    }

    /// What a chip leaves, most urgent first: failing, then changes requested, then ready, running, the rest.
    public static func rows(_ pips: [Pip], filter: Filter) -> [Pip] {
        func rank(_ pip: Pip) -> Int {
            if pip.state == .failing { return 0 }
            if pip.changesRequested { return 1 }
            return 1 + pip.state.urgency
        }
        return pips.enumerated().filter { matches($0.element, filter) }
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    public static func next(_ filter: Filter, in chips: [Chip]) -> Filter {
        guard let index = chips.firstIndex(where: { $0.filter == filter }) else { return .all }
        return chips[(index + 1) % chips.count].filter
    }

    // MARK: The checks bar

    public enum Segment: Equatable, Sendable {
        case passed, failed, pending
    }

    /// A short bar for a PR's checks: one dash a check up to `limit`, else shares of `limit` (each kind that exists
    /// keeps at least one). Empty when there are no checks.
    public static func bar(_ checks: CheckSummary, limit: Int = 5) -> [Segment] {
        let parts: [(Segment, Int)] = [(.passed, checks.passed), (.failed, checks.failed), (.pending, checks.pending)]
            .filter { $0.1 > 0 }
        let total = parts.reduce(0) { $0 + $1.1 }
        guard total > 0, limit > 0 else { return [] }
        if total <= limit { return parts.flatMap { Array(repeating: $0.0, count: $0.1) } }
        // Largest remainder, with one dash kept for every kind there is.
        var shares = parts.map { max(1, $0.1 * limit / total) }
        while shares.reduce(0, +) > limit, let big = shares.indices.max(by: { shares[$0] < shares[$1] }),
              shares[big] > 1
        {
            shares[big] -= 1
        }
        while shares.reduce(0, +) < limit {
            // The kind furthest under its true share gets the next dash.
            let index = parts.indices.max {
                parts[$0].1 * limit - shares[$0] * total < parts[$1].1 * limit - shares[$1] * total
            } ?? 0
            shares[index] += 1
        }
        return zip(parts, shares).flatMap { Array(repeating: $0.0.0, count: $0.1) }
    }
}
