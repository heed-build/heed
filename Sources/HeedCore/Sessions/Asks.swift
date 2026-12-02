import Foundation

/// Why heed asks you something that is not a session: the other sources of Needs you, beside the sessions whose
/// agents are asking or blocked. They are not GitHub's: a goal, a swarm or a colleague's change to a goal's issues.
public enum AskReason: String, Hashable, Sendable, CaseIterable {
    /// A goal's GOAL.md has scope edits waiting for you (one ask per goal, however many).
    case goalProposals
    /// heed is unsure which goal a new session or chat belongs to and asks, one key (y n m i).
    case goalAttach
    /// heed marked a goal done: every criterion has evidence and every required lens is at its bar (undo is a key).
    case goalDone
    /// A goal's reviewers are due but its day's reviewer budget is spent: run them anyway, or wait for tomorrow.
    case goalBudget
    /// A goal's reviewers have nowhere to run: the work is in a repo with no clone on this Mac.
    case goalReviewBlocked
    /// An agent asked to spawn work on a goal's items past the goal's cap (`heed goal item spawn`): y starts it.
    case goalSpawn
    /// A goal needs an expert nobody has looked as yet, and heed did not spawn one on its own: P shows who.
    case goalPersonaGap
    /// A goal's swarm asks you: an agent's question that is yours to answer (1…9, i, c, A), a limit it reached and
    /// paused at (y gives it more, n keeps it paused), or PRs heed could not move to their new base (y, n).
    case swarmAsk
    /// A colleague closed or reopened a goal's sub-issue on GitHub against what heed has: does the item follow?
    case goalMirror

    /// A few words: `which goal?`, `swarm asks`, ...
    public var text: String {
        switch self {
        case .goalProposals: "goal proposals"
        case .goalAttach: "which goal?"
        case .goalDone: "goal done"
        case .goalBudget: "reviewers wait"
        case .goalReviewBlocked: "reviewers blocked"
        case .goalSpawn: "spawns wait"
        case .goalPersonaGap: "persona gap"
        case .swarmAsk: "swarm asks"
        case .goalMirror: "from GitHub"
        }
    }
}

/// One ask in Needs you that is not a session: a goal's proposals, heed's which-goal question, a swarm's question,
/// and the rest of `AskReason`. Identified by what it is about (`goal:<goal>:ask:<row>`, `goal-attach:<key>`).
public struct NeedsYouAsk: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var reason: AskReason
    public var updatedAt: Date
    public var repo: Repo?
    public var branch: String?
    /// The session a which-goal ask is about.
    public var session: String?

    public init(
        id: String, title: String, reason: AskReason, updatedAt: Date, repo: Repo? = nil, branch: String? = nil,
        session: String? = nil
    ) {
        self.id = id
        self.title = title
        self.reason = reason
        self.updatedAt = updatedAt
        self.repo = repo
        self.branch = branch
        self.session = session
    }

    /// What the card says about the ask, by its reason.
    public var summary: String {
        switch reason {
        case .goalAttach: "heed is unsure which goal this belongs to."
        case .goalDone:
            "heed marked the goal done: every criterion has evidence and every lens is at its bar. :goal.reopen undoes it."
        case .goalBudget:
            "Reviewers were due but the goal's reviewer runs for today are spent: ↩ shows them, r runs them anyway."
        case .goalSpawn:
            "An agent asked heed to start work on the goal's items, past the goal's spawn cap: y starts it, n drops it."
        case .goalReviewBlocked:
            "The goal's reviewers have nowhere to run: its repo is not cloned on this Mac."
        case .goalPersonaGap:
            "The goal needs an expert nobody has looked as yet: ↩ shows who and why, S, C or N puts one to work."
        case .swarmAsk where id.contains(":ask:"):
            "An agent of the goal's swarm asks you: 1…9 pick an option, i types an answer, c asks the controller, A "
                + "first makes your answer the answer to similar questions too."
        case .swarmAsk where id.hasSuffix(":retarget"):
            "heed could not move a stacked PR to its new base after the PR it stacked on merged: y tries again, n "
                + "leaves it where it is."
        case .swarmAsk:
            "The goal's swarm reached a limit and paused: nothing more starts. y raises the limit by half and goes on, "
                + "n keeps it paused."
        case .goalMirror:
            "A colleague changed one of the goal's sub-issues on GitHub: y follows it, n puts it back as heed has it."
        case .goalProposals: "Changes to the goal's GOAL.md the work suggests: ↩ shows them."
        }
    }

    /// The asks as the queue lists them: newest first.
    public static func ordered(_ asks: [NeedsYouAsk]) -> [NeedsYouAsk] {
        asks.sorted { $0.updatedAt == $1.updatedAt ? $0.id < $1.id : $0.updatedAt > $1.updatedAt }
    }
}

public extension Notices {
    /// The id prefix of an ask's entry: its `session` is `ask:<ask id>`, which Open routes to the ask.
    static let askPrefix = "ask:"

    /// An entry for a swarm's question that waits for you (an agent asking, as a session asking does); nil for any
    /// other ask.
    static func swarmQuestion(_ ask: NeedsYouAsk) -> Entry? {
        guard GoalAttention.question(of: ask) != nil else { return nil }
        // Its time in the id: a reminder (which moves it) notifies again, once.
        return Entry(
            id: askPrefix + ask.id + "@\(Int(ask.updatedAt.timeIntervalSince1970))", title: ask.title,
            agent: "", state: .asking, reason: "a swarm asks you", kind: .ask, session: askPrefix + ask.id
        )
    }

    /// Ask entries are facts heed already settled: no grace, no reminder. They still gather into one notification
    /// when several come at once.
    static let askTiming = Timing(grace: 0, reminder: nil)
}
