import Foundation

/// The two contextual buttons on a PR card in the inspector, and the glyph on each: Make it green and Get it merged.
/// Which one shows, what its click does and whether heed would do it on its own are decided here, from the PR's facts
/// and the repo's settings; the card only draws the answer.
///
/// A click always does it now and never asks twice: the settings (`green`, `merge`) decide what heed does on its own,
/// not what the button does. The glyph says which it is: a bolt when heed would do it by itself for the repo, a
/// pointer when it will not (it asks first, or is off).
public enum PullActions {
    public enum Glyph: Equatable, Sendable {
        /// Heed does it on its own: `green = auto`, or `merge = auto` / `heed`.
        case bolt
        /// Heed does not: `ask` or `off`. It happens when you click.
        case pointer

        /// The SF Symbol the card draws.
        public var symbol: String { self == .bolt ? "bolt.fill" : "cursorarrow" }
    }

    public enum Button: Equatable, Sendable {
        /// Merged or closed, or nothing to do: no button.
        case none
        /// Heed (a run or a helper) works on it: progress and Stop instead.
        case working
        /// A draft, or a PR nobody was asked to review yet and with nothing else to do.
        case requestReview
        case green(Glyph)
        case merge(Glyph)
    }

    public struct Facts: Equatable, Sendable {
        public var state: PullRequest.State
        public var isDraft: Bool
        public var failedChecks: Int
        public var openThreads: Int
        public var review: ReviewDecision?
        /// Every merge requirement is met (`MergeCandidate.isCandidate`): checks passed, approved or none required,
        /// no open threads, mergeable. False while the PR's detail is not known.
        public var mergeable: Bool
        /// A run or a helper of heed's works on it now.
        public var working: Bool
        public var green: AutoFeed
        public var merge: MergeMode

        public init(
            state: PullRequest.State = .open, isDraft: Bool = false, failedChecks: Int = 0, openThreads: Int = 0,
            review: ReviewDecision? = nil, mergeable: Bool = false, working: Bool = false, green: AutoFeed = .ask,
            merge: MergeMode = .off
        ) {
            self.state = state
            self.isDraft = isDraft
            self.failedChecks = failedChecks
            self.openThreads = openThreads
            self.review = review
            self.mergeable = mergeable
            self.working = working
            self.green = green
            self.merge = merge
        }

        public init(
            _ pull: PullRequest, mergeable: Bool, working: Bool, green: AutoFeed, merge: MergeMode
        ) {
            self.init(
                state: pull.state, isDraft: pull.isDraft, failedChecks: pull.checks.failed,
                openThreads: pull.unresolvedThreads, review: pull.review, mergeable: mergeable, working: working,
                green: green, merge: merge
            )
        }

        /// Something is wrong that a round of work can fix: a failed check, an open thread, changes requested.
        public var needsGreen: Bool { failedChecks > 0 || openThreads > 0 || review == .changesRequested }
    }

    /// The button for a PR: finished ones have none, then a working one shows Stop, a draft Request review, then Make
    /// it green when something needs fixing, Get it merged when it can merge, and Request review when nobody has
    /// reviewed it and there is nothing else to do.
    public static func button(_ facts: Facts) -> Button {
        guard facts.state == .open else { return .none }
        if facts.working { return .working }
        if facts.isDraft { return .requestReview }
        if facts.needsGreen { return .green(glyph(green: facts.green)) }
        if facts.mergeable { return .merge(glyph(merge: facts.merge)) }
        if facts.review == nil { return .requestReview }
        return .none
    }

    public static func glyph(green: AutoFeed) -> Glyph { green == .auto ? .bolt : .pointer }
    public static func glyph(merge: MergeMode) -> Glyph { merge == .off ? .pointer : .bolt }

    /// What a click runs, on the PR: `pilot.green.now`, `pilot.merge.now` (`confirmed`: the click was the asking),
    /// `pilot.reviewers`, and Stop.
    public static func command(for button: Button, ref: PullRef) -> CommandInvocation? {
        let target = CommandTarget.pull(ref)
        switch button {
        case .none: return nil
        case .working: return CommandInvocation(name: "pilot.run.stop", target: target)
        case .requestReview: return CommandInvocation(name: "pilot.reviewers", target: target)
        case .green: return CommandInvocation(name: "pilot.green.now", target: target)
        case .merge: return CommandInvocation(name: "pilot.merge.now", arguments: [mergeConfirmed], target: target)
        }
    }

    /// The argument that says the click already was the confirmation: `pilot.merge.now` does not ask `merge_now`.
    public static let mergeConfirmed = "confirmed"

    /// The label.
    public static func title(_ button: Button) -> String? {
        switch button {
        case .none: nil
        case .working: "Stop"
        case .requestReview: "Request review"
        case .green: "Make it green"
        case .merge: "Get it merged"
        }
    }

    /// The hover on the main part: what the click does, and which setting decides whether heed does it by itself.
    public static func tooltip(_ button: Button, repo: String, green: AutoFeed, merge: MergeMode) -> String? {
        switch button {
        case .none, .working: nil
        case .requestReview: "Ask the repo's reviewers to review it now"
        case .green:
            green == .auto
                ? "Heed does this on its own for \(repo) (green = auto). Click to do it now."
                : "Heed will not start this on its own for \(repo) (green = \(green.configName)). Click does it now."
        case .merge:
            merge != .off
                ? "Heed merges this on its own for \(repo) (merge = \(merge.configName)). Click to merge it now."
                : "Heed will not merge this on its own for \(repo) (merge = off). Click merges it now."
        }
    }

    // MARK: The caret's quick settings

    public enum Setting: Equatable, Sendable { case green, merge }

    /// One level in the popover, with its glyph.
    public struct Level: Equatable, Sendable {
        public var title: String
        public var glyph: Glyph
        public var choice: AutopilotSwitch.Choice
    }

    /// The levels a setting offers: Off, Ask, Auto for green; Off and Auto for merge (zM merges one PR now, and a
    /// merge has no ask-first).
    public static func levels(_ setting: Setting) -> [Level] {
        switch setting {
        case .green:
            [
                Level(title: "Off", glyph: .pointer, choice: .off),
                Level(title: "Ask", glyph: .pointer, choice: .ask),
                Level(title: "Auto", glyph: .bolt, choice: .on),
            ]
        case .merge:
            [
                Level(title: "Off", glyph: .pointer, choice: .off),
                Level(title: "Auto", glyph: .bolt, choice: .on),
            ]
        }
    }

    /// The level a PR's effective settings are at.
    public static func level(_ setting: Setting, green: AutoFeed, merge: MergeMode) -> AutopilotSwitch.Choice {
        switch setting {
        case .green: green == .auto ? .on : green == .ask ? .ask : .off
        case .merge: merge == .off ? .off : .on
        }
    }

    /// What picking a level in the popover writes: for the PR's repo, or for everything (`[pilot]`, with the orgs'
    /// and repos' own choices removed so they inherit it).
    public static func writes(
        _ setting: Setting, _ choice: AutopilotSwitch.Choice, repo: Repo, everywhere: Bool, config: HeedConfig
    ) throws(AutopilotSwitch.Refusal) -> [AutopilotSwitch.Write] {
        let capability: Capability = setting == .green ? .green : .merge
        if everywhere {
            var writes = try AutopilotSwitch.writes(capability, choice, repo: nil, config: config)
            let keys = Set(writes.map { $0.path.last ?? "" })
            for (level, overrides) in [("orgs", config.pilot.orgs), ("repos", config.pilot.repos)] {
                for name in overrides.keys.sorted() {
                    for key in keys.sorted() where overrides[name].map({ AutopilotSwitch.set($0, key) }) == true {
                        writes.append(AutopilotSwitch.Write([level, name, key], nil))
                    }
                }
            }
            return writes
        }
        return try AutopilotSwitch.writes(capability, choice, repo: repo, config: config)
    }

    /// The rounds get it green gets before it stops and shows stalled, written for the repo or for everything.
    public static func roundsWrite(_ rounds: Int, repo: Repo, everywhere: Bool) -> AutopilotSwitch.Write {
        AutopilotSwitch.Write((everywhere ? ["pilot"] : ["repos", repo.slug]) + ["max_rounds"], .integer(rounds))
    }
}

public extension PullFeedback {
    /// Queues every item that is new, for Make it green's click: you chose to send what the PR has, so what heed would
    /// have held back (a bot's comment, a stranger's) goes too. Returns how many it queued.
    @discardableResult
    mutating func queueNew() -> Int {
        var count = 0
        for index in items.indices where items[index].status == .new {
            items[index].status = .queued
            count += 1
        }
        return count
    }
}
