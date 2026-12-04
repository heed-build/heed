import Foundation

/// One of the small pills under the compact Summary. Each opens a popover beside it and moves nothing in the rail.
public enum RailPillKind: String, CaseIterable, Sendable {
    case why, affects, how, repos

    public var title: String {
        switch self {
        case .why: "Why"
        case .affects: "Affects"
        case .how: "How"
        case .repos: "repos"
        }
    }
}

/// What the right rail's compact Summary shows: What clamped to three lines, then a pill for each of Why, Affects (with
/// its count), How and the repos that has something to say. A pill with nothing behind it is not drawn. Pure; the
/// popovers' content is the same values in full. Boards `rail-compact` and `rail-affects`.
public struct RailSummary: Equatable, Sendable {
    /// What shows as the clamped paragraph: the structured What, else an old entry's summary or the agent's last words.
    public var lead: String?
    public var why: String?
    public var how: String?
    public var affects: [String]
    /// `docs-toolkit and docs-website`: where the affected components are.
    public var inRepos: String?
    public var repos: [String]
    /// The lines the paragraph is clamped to.
    public static let lines = 3

    public struct Pill: Equatable, Sendable {
        public var kind: RailPillKind
        /// `Why`, `Affects 6`, `6 repos`.
        public var label: String
    }

    public init(
        lead: String? = nil, why: String? = nil, how: String? = nil, affects: [String] = [], inRepos: String? = nil,
        repos: [String] = []
    ) {
        self.lead = lead
        self.why = why
        self.how = how
        self.affects = affects
        self.inRepos = inRepos
        self.repos = repos
    }

    public static func of(panel: SummaryPanel, repos: [Repo]) -> RailSummary {
        RailSummary(
            lead: panel.what ?? panel.legacy, why: panel.why, how: panel.how, affects: panel.affects,
            inRepos: panel.inRepos, repos: repos.map(\.name)
        )
    }

    /// The pills, in order: Why, Affects, How, repos.
    public var pills: [Pill] {
        var out: [Pill] = []
        if why != nil { out.append(Pill(kind: .why, label: "Why")) }
        if !affects.isEmpty { out.append(Pill(kind: .affects, label: "Affects \(affects.count)")) }
        if how != nil { out.append(Pill(kind: .how, label: "How")) }
        if !repos
            .isEmpty { out.append(Pill(kind: .repos, label: repos.count == 1 ? "1 repo" : "\(repos.count) repos")) }
        return out
    }

    public func has(_ kind: RailPillKind) -> Bool { pills.contains { $0.kind == kind } }

    /// The pill after `kind` among those shown, wrapping; the first when `kind` is nil or not shown.
    public func next(after kind: RailPillKind?) -> RailPillKind? {
        let shown = pills.map(\.kind)
        guard let kind, let index = shown.firstIndex(of: kind) else { return shown.first }
        return shown[(index + 1) % shown.count]
    }

    /// The popover for `kind`, as lines of text: a heading, the components or repos, and for Affects the Why line.
    public struct Popover: Equatable, Sendable {
        public var heading: String
        public var chips: [String]
        public var body: String?
        /// Affects carries the Why line under its components.
        public var why: String?
    }

    public func popover(_ kind: RailPillKind) -> Popover? {
        guard has(kind) else { return nil }
        switch kind {
        case .why: return Popover(heading: "Why", chips: [], body: why, why: nil)
        case .how: return Popover(heading: "How", chips: [], body: how, why: nil)
        case .affects:
            return Popover(
                heading: inRepos.map { "Affects · in \($0)" } ?? "Affects", chips: affects, body: nil, why: why
            )
        case .repos: return Popover(heading: "Repos", chips: repos, body: nil, why: nil)
        }
    }
}

/// The two rows of the docked Helpers card: its first rows, and how many more there are.
public enum RailLayout {
    /// Helpers are two rows at most in the dock; the pane has the rest.
    public static let helperRows = 2
}
