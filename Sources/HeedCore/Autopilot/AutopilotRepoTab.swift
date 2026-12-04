import Foundation

/// A repo's Autopilot tab in Browse: a row per capability with the level it has there, what it did there this week and
/// whether the repo differs from the default. The same levels draw the Where matrix at the all-checkouts scope, where a
/// click moves a cell on to its next level. Reads config and what heed recorded; writes nothing (`AutopilotSwitch`
/// does).
public enum AutopilotRepoTab {
    /// One capability in one repo.
    public struct Row: Hashable, Sendable, Identifiable {
        public var capability: Capability
        public var cell: AutopilotCell
        /// The levels the capability offers: Merge, Copilot and Reviewers have no ask-first.
        public var choices: [AutopilotSwitch.Choice]
        /// The repo sets it itself, and what it sets differs from the default for every repo.
        public var isOverride: Bool
        /// What heed did here this week.
        public var thisWeek: Int
        /// The repo's state is the default's: the words for it on the row (`inherited · off`), empty when it is not.
        public var inherited: String?
        public var id: String { capability.id }

        /// What the row says before its levels: `8 this week`, `inherited · off`, `off here`.
        public var status: String {
            if thisWeek > 0 { return "\(thisWeek) this week" }
            if let inherited { return inherited }
            if isOverride, cell.state == .off { return "off here" }
            return cell.note ?? ""
        }
    }

    /// The capabilities a repo's tab lists, in order: the ones Where has columns for.
    public static let capabilities: [Capability] = [.green, .merge, .copilot, .reviewers, .cleanup, .goals, .summaries]

    /// The levels a capability offers, lowest first.
    public static func choices(_ capability: Capability) -> [AutopilotSwitch.Choice] {
        switch capability {
        case .green, .cleanup: [.off, .ask, .on]
        default: [.off, .on]
        }
    }

    /// The glyph a level carries: a bolt where heed does it on its own, a pointer where it waits to be clicked.
    public static func glyph(_ choice: AutopilotSwitch.Choice) -> PullActions.Glyph { choice == .on ? .bolt : .pointer }

    /// The level a cell is at, as one of the choices the capability offers: a held auto-merge (asks, with a note)
    /// counts as on, since on is what was chosen.
    public static func level(of cell: AutopilotCell, _ capability: Capability) -> AutopilotSwitch.Choice {
        let state: AutopilotSwitch.Choice = switch cell.state {
        case .on: .on
        case .ask: .ask
        case .off: .off
        }
        return choices(capability).contains(state) ? state : .on
    }

    /// The next level up from `current`, round to the lowest: what a click on a matrix cell chooses.
    public static func next(after current: AutopilotSwitch.Choice, _ capability: Capability) -> AutopilotSwitch.Choice {
        let all = choices(capability)
        guard let index = all.firstIndex(of: current) else { return all[0] }
        return all[(index + 1) % all.count]
    }

    public static func rows(
        repo: Repo, config: HeedConfig, facts: AutopilotRepoFacts, week: [AutopilotEntry]
    ) -> [Row] {
        let counts = AutopilotDone.counts(week.filter { $0.repo == repo.slug })
        return capabilities.map { capability in
            let cell = AutopilotCoverage.cell(capability, repo: repo, config: config, facts: facts)
            let overridden = overrides(capability, repo: repo, config: config)
            let base = AutopilotCoverage.global(capability, config: config)
            let isOverride = overridden && base.state != cell.state
            let inherited = capability.scope == .perRepo && !overridden && cell.state == .off ? "inherited · \(cell.value)"
                : nil
            return Row(
                capability: capability, cell: cell, choices: choices(capability), isOverride: isOverride,
                thisWeek: counts[capability] ?? 0, inherited: inherited
            )
        }
    }

    /// Whether the repo's own level (`[repos."org/name"]`) sets the keys of a per-repo capability.
    public static func overrides(_ capability: Capability, repo: Repo, config: HeedConfig) -> Bool {
        guard capability.scope == .perRepo, let own = config.pilot.repos[repo.slug] else { return false }
        let keys: [String] = switch capability {
        case .green: ["green", "watch"]
        case .merge: ["merge"]
        case .copilot: ["copilot_conflicts", "copilot_comments"]
        case .reviewers: ["reviewers"]
        default: []
        }
        return keys.contains { AutopilotSwitch.set(own, $0) }
    }

    /// `53 things off your hands, in 5 repos`, the all-checkouts strip: how many repos heed did something in.
    public static func strip(done: Int, repos: Int) -> (lead: String, figure: String, tail: String) {
        if done == 0 { return ("heed has done nothing on its own this week", "", "") }
        return (
            "This week heed took ", "\(done) thing\(done == 1 ? "" : "s")",
            " off your hands, in \(repos) repo\(repos == 1 ? "" : "s")."
        )
    }
}
