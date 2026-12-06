import Foundation

/// How the Goals list rail lists goals: what groups them, the order inside a group, which goals show, and quiet or
/// dense rows. The controls bar under the filter field and `goals.group` `goals.sort` `goals.show` `goals.rows` change
/// it; it is kept per Mac, not in config. Pure: the rail draws what `sections` says.
public struct GoalsListView: Hashable, Sendable, Codable {
    public enum Grouping: String, CaseIterable, Hashable, Sendable, Codable {
        /// By `GoalPhase`, in state order: what asks for you first, what rests last.
        case status
        /// By the goal's first repo.
        case repo
        /// One list.
        case none

        public var title: String {
            switch self {
            case .status: "Status"
            case .repo: "Repo"
            case .none: "None"
            }
        }
    }

    public enum Sort: String, CaseIterable, Hashable, Sendable, Codable {
        /// The goal touched last first.
        case recent
        /// The furthest along first.
        case progress
        case name

        public var title: String {
            switch self {
            case .recent: "Recent"
            case .progress: "Progress"
            case .name: "Name"
            }
        }
    }

    public enum Show: String, CaseIterable, Hashable, Sendable, Codable {
        case all
        /// Goals that ask for you: needs you, stalled, failed.
        case needsYou
        case running

        public var title: String {
            switch self {
            case .all: "All"
            case .needsYou: "Needs you"
            case .running: "Running"
            }
        }

        func admits(_ phase: GoalPhase) -> Bool {
            switch self {
            case .all: true
            case .needsYou: phase.needsAttention
            case .running: phase == .running
            }
        }
    }

    public enum Rows: String, CaseIterable, Hashable, Sendable, Codable {
        case quiet, dense

        public var title: String { self == .quiet ? "Quiet" : "Dense" }
    }

    /// One of the bar's four cells.
    public enum Control: String, CaseIterable, Hashable, Sendable {
        case group, sort, show, rows

        public var title: String {
            switch self {
            case .group: "Group"
            case .sort: "Sort"
            case .show: "Filter"
            case .rows: "View"
            }
        }
    }

    public var grouping = Grouping.status
    public var sort = Sort.recent
    public var show = Show.all
    public var rows = Rows.quiet

    public init() {}

    /// The next value of a control: what a click on its cell does.
    public mutating func next(_ control: Control) {
        switch control {
        case .group: grouping = Self.after(grouping)
        case .sort: sort = Self.after(sort)
        case .show: show = Self.after(show)
        case .rows: rows = Self.after(rows)
        }
    }

    /// Sets a control from a typed word (`goals.group repo`); false when the word names no value.
    @discardableResult
    public mutating func set(_ control: Control, to word: String) -> Bool {
        let key = word.lowercased().filter(\.isLetter)
        switch control {
        case .group: if let value = Grouping.allCases
            .first(where: { $0.rawValue == key }) { grouping = value; return true }
        case .sort: if let value = Sort.allCases.first(where: { $0.rawValue == key }) { sort = value; return true }
        case .show:
            let alias = key == "needs" ? "needsyou" : key
            if let value = Show.allCases
                .first(where: { $0.rawValue.lowercased() == alias }) { show = value; return true }
        case .rows: if let value = Rows.allCases.first(where: { $0.rawValue == key }) { rows = value; return true }
        }
        return false
    }

    private static func after<Value: CaseIterable & Equatable>(_ value: Value) -> Value
        where Value.AllCases.Index == Int
    {
        let all = Array(Value.allCases)
        return all[((all.firstIndex(of: value) ?? 0) + 1) % all.count]
    }

    /// What a cell says now.
    public func value(_ control: Control) -> String {
        switch control {
        case .group: grouping.title
        case .sort: sort.title
        case .show: show.title
        case .rows: rows.title
        }
    }

    /// A cell whose value is not the default is tinted.
    public func isChanged(_ control: Control) -> Bool {
        let fresh = GoalsListView()
        switch control {
        case .group: return grouping != fresh.grouping
        case .sort: return sort != fresh.sort
        case .show: return show != fresh.show
        case .rows: return rows != fresh.rows
        }
    }

    public var dense: Bool { rows == .dense }

    /// The measures of the rows: a quiet row is two lines, a dense one a line.
    public var rowHeight: Double { dense ? 30 : 48 }

    // MARK: The list

    /// One goal in the list: the goal, its glance, and its first repo (`name`; nil when none is known).
    public struct Entry: Hashable, Sendable, Identifiable {
        public var goal: HeedGoal
        public var glance: GoalGlance
        public var repo: String?

        public var id: String { goal.id }

        public init(goal: HeedGoal, glance: GoalGlance, repo: String? = nil) {
            self.goal = goal
            self.glance = glance
            self.repo = repo
        }
    }

    /// A group of the rail: a state, a repo, or everything.
    public struct Section: Hashable, Sendable, Identifiable {
        /// Names the group for its fold (`RailCollapse.groupKey`): the phase's raw value, the repo, or `all`.
        public var key: String
        public var title: String
        public var phase: GoalPhase?
        public var repo: String?
        public var entries: [Entry]

        public var id: String { key }
    }

    /// The states in the order the rail lists them: what asks for you, what moves, what is being made, what went
    /// wrong, what rests.
    public static let phaseOrder: [GoalPhase] = [
        .needsYou,
        .running,
        .planning,
        .stalled,
        .failed,
        .paused,
        .done,
        .archived,
    ]

    /// What a group of a phase is called: `Needs you`.
    public static func title(_ phase: GoalPhase) -> String {
        phase.title.prefix(1).uppercased() + phase.title.dropFirst()
    }

    /// The goals that show, in the order the sort says (ties in the order given).
    public func visible(_ entries: [Entry]) -> [Entry] {
        let shown = entries.filter { show.admits($0.glance.phase) }
        switch sort {
        case .recent: return shown.sorted { $0.goal.updatedAt > $1.goal.updatedAt }
        case .progress:
            return shown.sorted {
                $0.glance.progress == $1.glance.progress ? $0.goal.updatedAt > $1.goal.updatedAt
                    : $0.glance.progress > $1.glance.progress
            }
        case .name: return shown
            .sorted { $0.goal.title.localizedCaseInsensitiveCompare($1.goal.title) == .orderedAscending }
        }
    }

    /// The groups, empty ones left out.
    public func sections(_ entries: [Entry]) -> [Section] {
        let shown = visible(entries)
        switch grouping {
        case .status:
            return Self.phaseOrder.compactMap { phase in
                let mine = shown.filter { $0.glance.phase == phase }
                return mine.isEmpty ? nil : Section(
                    key: phase.rawValue, title: Self.title(phase), phase: phase, repo: nil, entries: mine
                )
            }
        case .repo:
            var order: [String] = []
            for entry in shown {
                let repo = entry.repo ?? ""
                if !order.contains(repo) { order.append(repo) }
            }
            return order.sorted { ($0.isEmpty ? 1 : 0, $0) < ($1.isEmpty ? 1 : 0, $1) }.map { repo in
                Section(
                    key: repo.isEmpty ? "no-repo" : repo, title: repo.isEmpty ? "No repo" : repo, phase: nil,
                    repo: repo.isEmpty ? nil : repo, entries: shown.filter { ($0.repo ?? "") == repo }
                )
            }
        case .none:
            return shown.isEmpty ? [] : [Section(key: "all", title: "", phase: nil, repo: nil, entries: shown)]
        }
    }

    /// The goals in the order the rail draws them, leaving out those in a folded group: what `j` and `k` walk.
    public func ordered(_ entries: [Entry], folded: Set<String> = []) -> [Entry] {
        sections(entries).filter { !folded.contains($0.key) }.flatMap(\.entries)
    }

    /// The gap above a group, and the hairline in it: 20 pt quiet and 12 pt dense, none above the first group.
    public func gap(first: Bool) -> Double { SessionListLayout.gapAbove(first: first, dense: dense) }

    /// How many goals ask for you (the collapsed rail's `!` and the header's count).
    public static func attention(_ entries: [Entry]) -> Int { entries.count { $0.glance.phase.needsAttention } }
}
