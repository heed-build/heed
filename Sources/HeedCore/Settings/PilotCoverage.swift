import Foundation

/// Where an autopilot setting is on, for the strip at the top of Settings › Autopilot: each repo with the level it
/// resolves to, and whether it says so itself (its own `[repos."org/name"]` or its org's) rather than taking the
/// default.
public struct PilotCoverage: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var repo: String
        public var level: AutopilotSwitch.Choice
        /// The repo or its org sets this itself.
        public var overridden: Bool
    }

    public var setting: PullActions.Setting
    public var entries: [Entry]

    public init(setting: PullActions.Setting, repos: [Repo], rules: PilotRules) {
        self.setting = setting
        entries = repos.map { repo in
            let resolved = rules.resolve(repo)
            let own = rules.repos[repo.slug], org = rules.orgs[repo.org]
            let overridden: Bool = switch setting {
            case .green: own?.green != nil || org?.green != nil
            case .merge: own?.merge != nil || org?.merge != nil
            }
            return Entry(
                repo: repo.name, level: PullActions.level(setting, green: resolved.green, merge: resolved.merge),
                overridden: overridden
            )
        }
    }

    /// Repos where heed does it on its own.
    public var onCount: Int { entries.count { $0.level == .on } }

    /// `Green is on in 2 of 5 repos`; none: says so.
    public var headline: String {
        let name = setting == .green ? "Green" : "Merging"
        if entries.isEmpty { return "\(name): no repos yet" }
        return onCount == 0 ? "\(name) is off in all \(entries.count) repos" : "\(name) is on in \(onCount) of \(entries.count) repos"
    }

    /// The repos that override the default, for the page's own rows: each says so with its chip.
    public var overrides: [Entry] { entries.filter(\.overridden) }
}

public extension SettingsTab {
    /// The short name Autopilot's tabs carry: `Green`, `Merged`, `Reviews`, `Instructions`.
    var pillTitle: String {
        switch self {
        case .green: "Green"
        case .merged: "Merged"
        case .reviews: "Reviews"
        case .instructions: "Instructions"
        default: title
        }
    }
}

public extension AutoFeed {
    /// What Autopilot's level control says: `Off`, `Ask`, `Auto`.
    var levelTitle: String {
        switch self {
        case .off: "Off"
        case .ask: "Ask"
        case .auto: "Auto"
        }
    }
}

public extension MergeMode {
    /// What Autopilot's level control says: `Off`, `Auto` (GitHub's auto-merge), `Heed` (heed's own rules).
    var levelTitle: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}
