import Foundation

/// How the sidebar lists sessions: what groups them, the order in a group, and Quiet or Dense rows. The three buttons
/// under the filter and `sessions.group` `sessions.sort` `sessions.rows` change it; it is kept per Mac, not in config.
public struct SessionsView: Hashable, Sendable, Codable {
    public enum Grouping: String, CaseIterable, Hashable, Sendable, Codable {
        /// Pinned, Needs you, Stalled, Working, Watching, Chats, Parked: the sidebar as it always was.
        case status
        /// Each session's first repo.
        case repo
        /// The goal each session serves; the ones that serve none come last.
        case goal
        /// One list.
        case none

        /// A `campaign` kept per Mac by an earlier version reads as `status`: there is no such grouping any more.
        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Grouping(rawValue: raw) ?? .status
        }

        public var title: String {
            switch self {
            case .status: "status"
            case .repo: "repo"
            case .goal: "goal"
            case .none: "none"
            }
        }

        /// A word typed for a grouping: its name in any case.
        public static func named(_ word: String) -> Grouping? { Grouping(rawValue: word.lowercased()) }
    }

    public enum Sort: String, CaseIterable, Hashable, Sendable, Codable {
        /// As they came, Parked last touched first: the sidebar as it always was.
        case attention
        /// The ones you touched last first.
        case touched
        /// The ones you have been away from longest first.
        case idle
        /// When the session was created, the newest first. Using a session never moves it.
        case started
        /// The most changed lines first.
        case size
        /// By title, A to Z.
        case name

        public var title: String {
            switch self {
            case .attention: "attention"
            case .touched: "you, recent first"
            case .idle: "idle longest"
            case .started: "created"
            case .size: "size"
            case .name: "name"
            }
        }

        /// The sorts the Sort button offers, in its order. `touched` and `size` stay commands.
        public static let menu: [Sort] = [.idle, .started, .name, .attention]

        /// What the Sort button calls it: the default order is the status groups' own. It is `Auto`, never
        /// `Status`: beside the default Group cell (`Status`) the bar would read the same word twice.
        public var menuTitle: String {
            switch self {
            case .idle: "Idle"
            case .started: "Created"
            case .name: "Name"
            case .attention: "Auto"
            case .touched: "Recent"
            case .size: "Size"
            }
        }

        /// A word typed for a sort: its name, or the name the button gives it.
        public static func named(_ word: String) -> Sort? {
            let key = word.lowercased()
            if let sort = Sort(rawValue: key) { return sort }
            if key == "status" { return .attention } // what the button called it before it said Auto
            if key == "newest" { return .started } // what the button called Created before
            return allCases.first { $0.menuTitle.lowercased() == key || $0.short == key }
        }

        /// One word, for the header.
        public var short: String {
            switch self {
            case .attention: "attention"
            case .touched: "recent"
            case .idle: "idle"
            case .started: "created"
            case .size: "size"
            case .name: "name"
            }
        }
    }

    /// Quiet: two lines a row. Dense: one, with the PRs as bare glyphs and the id last.
    public enum Rows: String, CaseIterable, Hashable, Sendable, Codable {
        case quiet, dense

        public var title: String { self == .quiet ? "Quiet" : "Dense" }

        /// The mode a click on the View cell switches to: there are only two.
        public var other: Rows { self == .quiet ? .dense : .quiet }

        /// A word typed for a row style. `two` and `one` are what an earlier version called them.
        public static func named(_ word: String) -> Rows? {
            switch word.lowercased() {
            case "quiet", "two": .quiet
            case "dense", "one": .dense
            default: nil
            }
        }

        /// A value kept per Mac by an earlier version (`two`, `one`) reads as its successor.
        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Rows.named(raw) ?? .quiet
        }
    }

    public var grouping: Grouping
    public var sort: Sort
    public var rows: Rows
    /// The sort's order turned round.
    public var reverse: Bool

    public init(grouping: Grouping = .status, sort: Sort = .attention, rows: Rows = .quiet, reverse: Bool = false) {
        self.grouping = grouping
        self.sort = sort
        self.rows = rows
        self.reverse = reverse
    }

    private enum CodingKeys: String, CodingKey { case grouping, sort, rows, reverse }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        grouping = try values.decodeIfPresent(Grouping.self, forKey: .grouping) ?? .status
        sort = try values.decodeIfPresent(Sort.self, forKey: .sort) ?? .attention
        rows = try values.decodeIfPresent(Rows.self, forKey: .rows) ?? .quiet
        reverse = try values.decodeIfPresent(Bool.self, forKey: .reverse) ?? false
    }

    public static let standard = SessionsView()

    /// How repo groups are ordered: the one used last first, by the repo's name, or by the newest session created.
    /// The sessions in a group are the ones you used last first, except under `created`, where they are newest first
    /// too, so a new session is at the top of its group and using one never moves it.
    public enum GroupOrder: CaseIterable, Hashable, Sendable {
        case recent, name, created

        public var menuTitle: String {
            switch self {
            case .recent: "Recent"
            case .name: "Name"
            case .created: "Created"
            }
        }

        /// The `Sort` that stands for it: `name` is a name order, `created` a creation order, any other one is recent.
        public var sort: Sort {
            switch self {
            case .recent: .attention
            case .name: .name
            case .created: .started
            }
        }
    }

    /// Whether the list is grouped by repo, where the sort orders the groups and not the sessions.
    public var isByRepo: Bool { grouping == .repo }

    public var groupOrder: GroupOrder {
        switch sort {
        case .name: .name
        case .started: .created
        default: .recent
        }
    }

    /// The three buttons under the filter.
    public enum Control: String, CaseIterable, Hashable, Sendable {
        case group, sort, view

        public var title: String {
            switch self {
            case .group: "Group by"
            case .sort: "Sort by"
            case .view: "View"
            }
        }

        /// What hovering the button says: the control and its current value.
        public func hover(_ view: SessionsView) -> String {
            switch self {
            case .group: "Group: \(view.grouping.title)"
            case .sort: "Sort: \(view.sort.menuTitle.lowercased())\(view.reverse ? ", reversed" : "")"
            case .view: "View: \(view.rows.title.lowercased())"
            }
        }

        /// The word the button's cell shows: its current value (`Status`, `Idle`), not only a glyph. The View cell is
        /// the one narrow toggle: it shows no word, its glyph is the mode.
        public func value(_ view: SessionsView) -> String {
            switch self {
            case .group: view.grouping.title.capitalized
            case .sort: view.isByRepo ? view.groupOrder.menuTitle : view.sort.menuTitle
            case .view: view.rows.title
            }
        }

        /// Whether a click flips the value in place (View: quiet or dense) instead of opening choices.
        public var toggles: Bool { self == .view }

        /// A tint on the cell while its value is not the default.
        public func isChanged(_ view: SessionsView) -> Bool {
            switch self {
            case .group: view.grouping != SessionsView.standard.grouping
            case .sort: view.isByRepo ? (view.groupOrder != .recent || view.reverse)
                : (view.sort != SessionsView.standard.sort || view.reverse)
            case .view: view.rows != SessionsView.standard.rows
            }
        }

        /// The choices its menu lists, in order, each with the word its command takes. The number keys pick by
        /// position.
        public func choices(_ view: SessionsView) -> [Choice] {
            switch self {
            case .group:
                Grouping.allCases.map { Choice($0.title.capitalized, $0.rawValue, view.grouping == $0) }
            case .sort where view.isByRepo:
                // Grouped by repo the sessions are always the ones used last first: the sort orders the groups.
                GroupOrder.allCases.map { Choice($0.menuTitle, $0.sort.rawValue, view.groupOrder == $0) }
            case .sort: Sort.menu.map { Choice($0.menuTitle, $0.rawValue, view.sort == $0) }
            case .view: Rows.allCases.map { Choice($0.title, $0.rawValue, view.rows == $0) }
            }
        }

        /// The command a choice runs.
        public var command: String {
            switch self {
            case .group: "sessions.group"
            case .sort: "sessions.sort"
            case .view: "sessions.rows"
            }
        }

        /// The menu's choice `number` (1 is the first), nil when there is no such one.
        public func choice(_ number: Int, in view: SessionsView) -> Choice? {
            let all = choices(view)
            return all.indices.contains(number - 1) ? all[number - 1] : nil
        }
    }

    /// The Filter cell's word: `All` while nothing narrows the list, else how many filters do (`1 filter`, `2
    /// filters`).
    /// A count shows only when filters are active.
    public static func filterValue(active: Int) -> String {
        switch active {
        case ...0: "All"
        case 1: "1 filter"
        default: "\(active) filters"
        }
    }

    /// The rail title's subtitle: what waits on you and what works, `3 waiting · 2 working`. A zero is left out and
    /// nothing at all gives nil, so the subtitle never says "0 waiting".
    public static func countSubtitle(waiting: Int, working: Int) -> String? {
        var parts: [String] = []
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if working > 0 { parts.append("\(working) working") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// What colours a group header's name: only a folded group hides its rows, so only then does what waits inside it
    /// show on the name, amber as soon as one is blocked and violet while they only ask.
    public enum HeaderTint: Equatable, Sendable { case none, asking, blocked }

    public static func headerTint(folded: Bool, needing: Int, blocked: Int) -> HeaderTint {
        guard folded, needing > 0 else { return .none }
        return blocked > 0 ? .blocked : .asking
    }

    /// How many filters narrow the list: each token, and the typed text as one more.
    public static func filterCount(tokens: Int, hasText: Bool) -> Int { max(tokens, 0) + (hasText ? 1 : 0) }

    /// What hovering the View cell says: the mode it shows and the one a click switches to.
    public func rowsHover(key: String) -> String {
        "\(rows.title) rows. Click for \(rows.other.title.lowercased()) (\(key))"
    }

    public struct Choice: Hashable, Sendable {
        public let title: String
        public let argument: String
        public let checked: Bool

        init(_ title: String, _ argument: String, _ checked: Bool) {
            self.title = title
            self.argument = argument
            self.checked = checked
        }
    }

    /// `repo · idle`: the header's dropdown label, short enough to sit beside the header.
    public var label: String {
        if isByRepo {
            return switch groupOrder {
            case .recent: grouping.title
            case .name: "\(grouping.title) · name"
            case .created: "\(grouping.title) · created"
            }
        }
        return sort == .attention ? grouping.title : "\(grouping.title) · \(sort.short)"
    }

    /// The next value of a choice, wrapping: what `sessions.group` `sessions.sort` `sessions.rows` step to.
    public static func next<Choice: CaseIterable & Equatable>(_ value: Choice) -> Choice {
        let all = Array(Choice.allCases)
        let index = all.firstIndex(of: value) ?? 0
        return all[(index + 1) % all.count]
    }

    /// How long ago you touched a session, for its row: nothing under 15 minutes, then `48m`, `3h`, `2d`, `5w`.
    public static func idleText(since date: Date, now: Date) -> String? {
        let seconds = now.timeIntervalSince(date)
        guard seconds >= 15 * 60 else { return nil }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        let days = hours / 24
        return days < 14 ? "\(days)d" : "\(days / 7)w"
    }
}

/// The Mindmap campaign a session's work sits in, for the filter and the inspector.
public struct SessionCampaign: Hashable, Sendable {
    public var id: String
    /// `Docs nav › Redirects`: the area, when it has one, then the campaign.
    public var title: String
    public var stage: MindNode.Stage?

    public init(id: String, title: String, stage: MindNode.Stage? = nil) {
        self.id = id
        self.title = title
        self.stage = stage
    }

    /// The campaign holding `entry`'s work in `tree`, nil when it is not placed in one.
    public static func of(entry: String, in tree: MindmapTree) -> SessionCampaign? {
        guard let work = tree.work(for: entry) else { return nil }
        let path = tree.path(to: work.id)
        guard let campaign = path.last(where: { $0.kind == .campaign }) else { return nil }
        let area = path.last { $0.kind == .area }
        return SessionCampaign(
            id: campaign.id, title: [area?.title, campaign.title].compactMap(\.self).joined(separator: " › "),
            stage: campaign.stage
        )
    }
}
