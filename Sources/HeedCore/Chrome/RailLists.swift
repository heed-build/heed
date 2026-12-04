import Foundation

/// The Pull requests and Issues popout for a session that tracks many: rows, state chips, a text filter, groups by
/// state and then by week, and how long ago each list was checked. Pure. Boards `pulls-popout` and `issues-popout`.
public enum RailLists {
    public enum Tab: String, CaseIterable, Sendable {
        case pulls, issues

        public var title: String { self == .pulls ? "Pull requests" : "Issues" }
        public var other: Tab { self == .pulls ? .issues : .pulls }
    }

    public enum Chip: String, CaseIterable, Sendable {
        case all, open, merged, closed, needsMe

        public var title: String {
            switch self {
            case .all: "All"
            case .open: "Open"
            case .merged: "Merged"
            case .closed: "Closed"
            case .needsMe: "Needs me"
            }
        }

        /// The chips a tab offers: issues are open or closed, never merged, and nothing in them needs a review.
        public static func offered(for tab: Tab) -> [Chip] {
            tab == .pulls ? [.all, .open, .merged, .needsMe] : [.all, .open, .closed]
        }

        public func next(in tab: Tab) -> Chip {
            let all = Self.offered(for: tab)
            return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
        }
    }

    public enum State: Equatable, Sendable {
        case open, merged, closed
    }

    /// One line of the popout.
    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String
        public var tab: Tab
        public var pull: PullRef?
        public var issue: IssueRef?
        public var number: Int
        public var title: String
        public var repo: String
        public var state: State
        /// `approved`, `green`, `3 of 5`, `merged`, `open`.
        public var word: String
        /// A second part of the line under the title: `review asked`, `approved`.
        public var note: String?
        public var running: Bool
        public var needsMe: Bool
        public var at: Date
        /// When this row's PR was last read from GitHub.
        public var checkedAt: Date?
    }

    public struct Group: Equatable, Sendable, Identifiable {
        public var title: String
        public var rows: [Row]
        public var id: String { title }
        public var heading: String { "\(title) · \(rows.count)" }
    }

    public static func pullRows(
        _ refs: [PullRef],
        pull: (PullRef) -> PullRequest?,
        checked: (PullRef) -> Date?
    ) -> [Row] {
        refs.map { ref in
            guard let pull = pull(ref) else {
                return Row(
                    id: ref.description, tab: .pulls, pull: ref, issue: nil, number: ref.number, title: ref.description,
                    repo: ref.repo.name, state: .open, word: "no details", note: nil, running: false, needsMe: true,
                    at: .distantPast, checkedAt: checked(ref)
                )
            }
            let state: State = switch pull.state {
            case .open: .open
            case .merged: .merged
            case .closed: .closed
            }
            let (word, note, needsMe): (String, String?, Bool) = {
                guard pull.state == .open else { return (pull.state == .merged ? "merged" : "closed", nil, false) }
                if pull.checks.failed > 0 { return ("failing", pull.review?.note, true) }
                if pull.review == .changesRequested || pull.unresolvedThreads > 0 {
                    return ("changes", "changes requested", true)
                }
                let total = pull.checks.passed + pull.checks.failed + pull.checks.pending
                if pull.checks.pending > 0 { return ("\(pull.checks.passed) of \(total)", "running", false) }
                if pull.isDraft { return ("draft", nil, false) }
                if pull.review == .approved { return ("green", "approved", false) }
                return ("green", pull.review == nil ? "review asked" : nil, false)
            }()
            return Row(
                id: ref.description, tab: .pulls, pull: ref, issue: nil, number: ref.number, title: pull.title,
                repo: ref.repo.name, state: state, word: word, note: note, running: pull.checks.pending > 0,
                needsMe: needsMe, at: pull.updatedAt, checkedAt: checked(ref)
            )
        }
    }

    public static func issueRows(_ refs: [IssueRef], info: (IssueRef) -> IssueInfo?) -> [Row] {
        refs.map { ref in
            let info = info(ref)
            return Row(
                id: ref.description, tab: .issues, pull: nil, issue: ref, number: ref.number,
                title: info?.title ?? ref.description, repo: ref.repo.name,
                state: info?.closed == true ? .closed : .open, word: info?.closed == true ? "closed" : "open",
                note: info?.labels.first, running: false, needsMe: false, at: info?.updatedAt ?? .distantPast,
                checkedAt: nil
            )
        }
    }

    /// The counts on the chips, over the rows before the chip and the filter narrow them: All, Open, Merged, Closed,
    /// Needs me.
    public static func count(_ chip: Chip, in rows: [Row]) -> Int {
        rows.count { matches($0, chip) }
    }

    public static func matches(_ row: Row, _ chip: Chip) -> Bool {
        switch chip {
        case .all: true
        case .open: row.state == .open
        case .merged: row.state == .merged
        case .closed: row.state == .closed
        case .needsMe: row.needsMe && row.state == .open
        }
    }

    /// Whether `row` has every word of `query` in its title, number or repo.
    public static func matches(_ row: Row, query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = "\(row.title) #\(row.number) \(row.repo) \(row.word) \(row.note ?? "")".lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }

    /// The rows the chip and the filter leave, in groups: Open (what needs you first), Merged or Closed this week,
    /// Earlier; newest first inside a group; empty groups left out.
    public static func groups(_ rows: [Row], chip: Chip, query: String, now: Date) -> [Group] {
        let kept = rows.filter { matches($0, chip) && matches($0, query: query) }
        let week = now.addingTimeInterval(-7 * 86400)
        func rank(_ row: Row) -> Int { row.needsMe ? 0 : row.running ? 1 : 2 }
        let open = kept.filter { $0.state == .open }
            .sorted { (rank($0), -$0.at.timeIntervalSince1970, $0.number) < (
                rank($1),
                -$1.at.timeIntervalSince1970,
                $1.number
            ) }
        func newest(_ list: [Row]) -> [Row] {
            list.sorted { ($1.at, $0.number) < ($0.at, $1.number) }
        }
        let finished = kept.filter { $0.state != .open }
        let recent = finished.filter { $0.at >= week }
        let merged = newest(recent.filter { $0.state == .merged })
        let closed = newest(recent.filter { $0.state == .closed })
        let earlier = newest(finished.filter { $0.at < week })
        return [
            Group(title: "Open", rows: open), Group(title: "Merged this week", rows: merged),
            Group(title: "Closed this week", rows: closed), Group(title: "Earlier", rows: earlier),
        ].filter { !$0.rows.isEmpty }
    }

    /// The oldest read among `rows`' PRs, as the popout's "checked 4 min ago"; nil when none was ever read.
    public static func checked(_ rows: [Row], now: Date) -> String? {
        let reads = rows.compactMap(\.checkedAt)
        guard let oldest = reads.min() else { return nil }
        let seconds = max(0, now.timeIntervalSince(oldest))
        if seconds < 60 { return "checked just now" }
        if seconds < 3600 { return "checked \(Int(seconds / 60)) min ago" }
        if seconds < 86400 { return "checked \(Int(seconds / 3600)) h ago" }
        return "checked \(Int(seconds / 86400)) d ago"
    }

    /// `2 h`, `3 d`, `Nov 24`: how long ago a row changed, in the popout's right column.
    public static func age(_ date: Date, now: Date) -> String {
        guard date > .distantPast else { return "" }
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 3600 { return "\(max(1, Int(seconds / 60))) m" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) h" }
        if seconds < 7 * 86400 { return "\(Int(seconds / 86400)) d" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    /// The cursor after `delta` rows in the shown order, stopping at the ends.
    public static func move(_ cursor: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(cursor + delta, 0), count - 1)
    }
}

private extension ReviewDecision {
    var note: String? {
        switch self {
        case .changesRequested: "changes requested"
        case .approved: "approved"
        default: nil
        }
    }
}

public extension RailLists {
    /// The open issue lines the rail shows before the rest fold into `N more open`.
    static let issueLines = 4

    /// The issues split for the rail: open ones (in the order given) and closed ones. One nothing is known of counts as
    /// open, as it shows no state to fold.
    static func issueFold(
        _ refs: [IssueRef],
        info: (IssueRef) -> IssueInfo?
    ) -> (open: [IssueRef], closed: [IssueRef]) {
        var open: [IssueRef] = []
        var closed: [IssueRef] = []
        for ref in refs {
            if info(ref)?.closed == true { closed.append(ref) } else { open.append(ref) }
        }
        return (open, closed)
    }
}
