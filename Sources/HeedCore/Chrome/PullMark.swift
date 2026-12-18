import Foundation

/// The one PR mark at the right of a calm session row (design round 2, calm rows): where the old row drew a pip per PR,
/// counts, comment totals and a `+N` pill, it now draws a single glyph in one of six states, and the tooltip carries
/// the rest. The state is read from `PilotStatus`, the ranking heed already uses for a session's most urgent PR, so the
/// glyph and the Autopilot groups agree, and conflicts (which `PullGlance` has no state for) show. Pure, so the mapping
/// and the tooltip are tested apart from the view.
public enum PullMark: String, CaseIterable, Sendable {
    /// No PR to say anything about: the slot is empty.
    case none
    /// A PR is open and nothing needs you: checks running or passed, in review, a draft, feedback sent.
    case quiet
    /// A PR meets every merge requirement: the glyph gets a tiny green dot.
    case ready
    /// Changes were requested or threads are open: your turn, amber.
    case changes
    /// Checks failed, the PR conflicts with its base, or heed is stuck or stalled on it: red.
    case failing
    /// Every PR of the session is merged: a plain check, drawn only while the agent is not done (the state glyph is
    /// already a check then, and a done row must not show two).
    case merged

    /// The mark for the most pressing status among a session's PRs (`PullMark.mostPressing`), nil when it tracks none.
    /// `readyToMerge` is the merge verdict of the row (a PR meets every requirement while get it merged is off), which
    /// lifts a quiet mark to ready: the old pips did the same.
    public static func of(_ status: PilotStatus?, readyToMerge: Bool = false, agentDone: Bool = false) -> PullMark {
        guard let status else { return .none }
        switch status {
        case .stuck, .stalled, .conflicted, .failing:
            return .failing
        case .changes:
            return .changes
        case .green:
            return .ready
        case .feeding, .pending, .draft, .passing, .paused, .unwatched:
            return readyToMerge ? .ready : .quiet
        case let .closed(merged):
            return merged && !agentDone ? .merged : .none
        }
    }

    /// One tracked PR, as the tooltip reads it. `detail` is what names the cause when heed knows it: the first failing
    /// check.
    public struct Entry: Equatable, Sendable {
        public var ref: PullRef
        public var status: PilotStatus
        public var detail: String?

        public init(ref: PullRef, status: PilotStatus, detail: String? = nil) {
            self.ref = ref
            self.status = status
            self.detail = detail
        }
    }

    /// The entry that wins the slot: the first of the most urgent group, in the order Autopilot lists them (the same
    /// reduction `AppModel.pilotStatus(of:)` makes).
    public static func mostPressing(_ entries: [Entry]) -> Entry? {
        let order = PilotStatus.Group.allCases
        var best: Entry?
        for entry in entries {
            guard let current = best else {
                best = entry
                continue
            }
            if order.firstIndex(of: entry.status.group)! < order.firstIndex(of: current.status.group)! {
                best = entry
            }
        }
        return best
    }

    /// What a PR's status says in a few words: `failing: lint`, `conflicts: behind main`, `changes requested`.
    public static func words(_ status: PilotStatus, detail: String? = nil) -> String {
        switch status {
        case let .stuck(why): return "needs you: \(why)"
        case let .stalled(rounds): return "stalled after \(rounds) rounds"
        case .feeding: return "feedback sent, waiting for the push"
        case let .conflicted(what): return what.isEmpty ? "conflicts" : "conflicts: \(what)"
        case let .failing(count):
            if let detail, !detail.isEmpty { return "failing: \(detail)" }
            return count == 1 ? "1 check failing" : "\(count) checks failing"
        case let .changes(threads):
            return threads == 1 ? "changes requested: 1 open thread" : "changes requested: \(threads) open threads"
        case .pending: return "waiting on checks or review"
        case .draft: return "draft"
        case .green: return "ready to merge"
        case .passing: return "checks passed"
        case .paused: return "paused"
        case let .closed(merged): return merged ? "merged" : "closed"
        case .unwatched: return "open"
        }
    }

    /// The summary line that leads the tooltip: `2 PRs · most pressing: #44 failing: lint`, or for one PR `#44 failing:
    /// lint`. Nil when the session tracks none.
    public static func summary(_ entries: [Entry]) -> String? {
        guard let top = mostPressing(entries) else { return nil }
        let line = "#\(top.ref.number) \(words(top.status, detail: top.detail))"
        let open = entries.count { if case .closed = $0.status { false } else { true } }
        if entries.count == 1 { return line }
        if open == 0 { return "\(entries.count) PRs · \(line)" }
        return "\(open) \(open == 1 ? "PR" : "PRs") · most pressing: \(line)"
    }

    /// The glyph's tooltip: the summary on top, then everything the old pips said (`PullGlance.hover`: each PR's state,
    /// its comments, changes requested and whether heed is on it, or the counts by state), so no line is lost.
    public static func tooltip(summary: String?, strip: PullGlance.Strip) -> String {
        [summary, PullGlance.hover(strip)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// The words on a session row's other glyphs and on its title, which carry what the removed `+N` pill and `external`
/// chip said.
public enum SessionRowTips {
    /// What the `external` chip's tooltip said, then its trust note.
    public static func external(who: String) -> String {
        "Started from work by \(who), an external contributor: no installs or setup ran.\n"
            + "From an external contributor: heed reads it but runs nothing from it."
    }

    /// The title's tooltip with the repos the session touches beyond its first, which the `+N` pill used to name.
    public static func title(_ base: String, alsoTouching extra: [Repo]) -> String {
        guard !extra.isEmpty else { return base }
        return base + "\nAlso touches: " + RepoGlance.names(extra)
    }
}
