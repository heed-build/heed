import Foundation

/// What Browse's three docks hold (boards review3 sections 4 and 5): the issue's four verbs, the pull request's four
/// actions, the worktree's three and its Remove under a hairline. Pure: the views draw what this says.
public enum BrowseDock {
    /// Chat, Fix, Implement, Review as a 2 by 2, in the order the board lays them out. Every one is a button of the
    /// same weight (heed suggests nothing here); one that does not fit wears a lock and says why in its tooltip.
    public static func issueActions(_ verbs: BrowseVerbs) -> [DockAction] {
        let glyphs: [BrowseVerb: String] = [
            .chat: "bubble.left", .fix: "bolt", .implement: "play", .review: "eye",
        ]
        return [BrowseVerb.chat, .fix, .implement, .review].filter { !verbs.isHidden($0) }.map { verb in
            action(verbs[verb], label: verb.title, glyph: glyphs[verb] ?? "circle")
        }
    }

    /// Get it green, Get it merged, Review and Chat on an open pull request (Review is left out on your own, and the
    /// three that remain share the row). Get it green is the Fix advice (the PR
    /// tracking's own mode); Get it merged is the merge advice, locked when there is none.
    public static func pullActions(_ verbs: BrowseVerbs) -> [DockAction] {
        let fix = verbs[.fix]
        let green = DockAction(
            "Get it green", glyph: "bolt", command: "pilot.green",
            locked: fix.availability == .unavailable ? fix.reason : nil,
            help: fix.availability == .unavailable ? nil : fix.reason
        )
        let merge = if let advice = verbs.merge {
            DockAction(
                "Get it merged", glyph: "arrow.triangle.merge", command: "pilot.merge",
                locked: advice.availability == .unavailable ? advice.reason : nil,
                help: advice.availability == .unavailable ? nil : advice.reason
            )
        } else {
            DockAction(
                "Get it merged", glyph: "arrow.triangle.merge", command: "pilot.merge",
                locked: "Only an open pull request can be merged"
            )
        }
        let review = verbs.isHidden(.review) ? [] : [action(verbs[.review], label: "Review", glyph: "eye")]
        return [green, merge] + review + [action(verbs[.chat], label: "Chat", glyph: "bubble.left")]
    }

    private static func action(_ advice: BrowseVerbAdvice, label: String, glyph: String) -> DockAction {
        let off = advice.availability == .unavailable
        return DockAction(
            label, glyph: glyph, command: advice.verb.command, locked: off ? advice.reason : nil,
            help: off ? nil : advice.verb.summary, scope: "browse"
        )
    }

    /// The tab at the dock's top right: the item's number and state, `#4937 · open`.
    public static func tab(number: Int, state: String, detail: String? = nil) -> DockTab {
        DockTab(text: "#\(number) · \(state)", mark: .none, detail: detail)
    }

    /// Open session, Open shell and Reveal in one row, Remove under a hairline. The repo's own checkout is never
    /// removed, so there Remove is locked; a worktree on another host has no shell or folder here.
    public static func worktreeActions(isMain: Bool, local: Bool, hasSession: Bool = true) -> [DockAction] {
        let away = "On another host: nothing of it is on this Mac"
        return [
            DockAction(
                "Open session", glyph: "arrow.up.right", command: "select.open",
                help: hasSession ? nil : "It has no session: this imports it as one", scope: "repos"
            ),
            DockAction(
                "Open shell", glyph: "terminal", command: "select.shell", locked: local ? nil : away, scope: "repos"
            ),
            DockAction(
                "Reveal", glyph: "folder", command: "select.reveal", locked: local ? nil : away, scope: "repos"
            ),
            DockAction(
                "Remove", glyph: "trash", command: "select.remove",
                locked: isMain ? "The repo's own checkout is never removed" : nil, destructive: true, scope: "repos"
            ),
        ]
    }
}

/// The checks a pull request shows in Browse: one quiet line for what passed, then only what failed or still runs.
public struct BrowseChecks: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case failed, running }

    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String { name }
        public var name: String
        public var kind: Kind
        /// `failed` or `running`.
        public var word: String { kind == .failed ? "failed" : "running" }
    }

    public var passed: Int
    public var rows: [Row]

    public init(_ summary: CheckSummary) {
        passed = summary.passed
        rows = summary.failedNames.map { Row(name: $0, kind: .failed) }
            + summary.pendingNames.map { Row(name: $0, kind: .running) }
    }

    /// The count of what does not pass, for the card's header: `2 not passing`; nil when everything does.
    public var notPassing: String? { rows.isEmpty ? nil : "\(rows.count) not passing" }

    /// `11 passed`; nil when none did.
    public var passedLine: String? { passed > 0 ? "\(passed) passed" : nil }

    /// Nothing to say: no check at all.
    public var isEmpty: Bool { passed == 0 && rows.isEmpty }

    /// The helper's one quiet line: `helper getting it green 3 m 00 s`.
    public static func helperLine(kind: HelperKind, seconds: Double) -> String {
        let total = max(Int(seconds), 0)
        let word = switch kind {
        case .green: "getting it green"
        case .conflict: "getting it merged"
        case .review: "reviewing it"
        case .part: "building a part"
        }
        return "helper \(word)  \(total / 60) m \(String(format: "%02d", total % 60)) s"
    }
}

/// The repo header's status cluster: the branch, how merging stands, how green stands, as short quiet words.
public enum RepoStatusCluster {
    /// `merging: ok · auto · squash` as `merging ok`; `green: not set up (auto)` as `green not set up (auto)`. The
    /// tooltip keeps the whole line.
    public static func short(_ text: String) -> String {
        let head = text.split(separator: "·", maxSplits: 1).first.map(String.init) ?? text
        return head.replacingOccurrences(of: ":", with: "").trimmingCharacters(in: .whitespaces)
    }

    /// An SF Symbol for how a setup line stands.
    public static func glyph(_ state: RepoSetupStatus.State) -> String {
        switch state {
        case .ok: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .off, .notSetUp: "circle.dashed"
        }
    }
}
