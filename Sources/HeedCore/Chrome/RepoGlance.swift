import Foundation

/// A session row's other repos: the `+N` of old becomes a pill of overlapping repo tiles with the count, and a popover
/// with a row per extra repo and its state (boards `repos-pop-states`). Pure, so the states and their order are tested
/// apart from the view.
public enum RepoGlance {
    /// From this many extra repos the popover has a filter.
    public static let largeFrom = 8
    /// Tiles drawn in the pill; the count says the rest.
    public static let tiles = 3

    public enum Size: Equatable, Sendable {
        /// One extra repo: one row.
        case small
        /// A short list.
        case medium
        /// A filter with state chips, a scrolling list.
        case large
    }

    public static func size(of count: Int) -> Size { count < 2 ? .small : count < largeFrom ? .medium : .large }

    /// What a repo of the session is doing: a PR of it open, files not committed, commits not pushed, or nothing.
    public enum Status: Equatable, Sendable {
        case pull(PullRef, PullGlance.State, word: String)
        case dirty(Int)
        case ahead(Int)
        case clean
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public var repo: Repo
        public var status: Status
        public var id: String { repo.slug }

        /// `#1920 approved`, `3 files`, `↑2`, `clean`: a short word, never a sentence.
        public var word: String {
            switch status {
            case let .pull(ref, _, word): "#\(ref.number) \(word)"
            case let .dirty(files): files == 1 ? "1 file" : "\(files) files"
            case let .ahead(commits): "↑\(commits)"
            case .clean: "clean"
            }
        }

        /// Most active first: a failing PR, any other PR, files not committed, commits not pushed, the rest.
        var rank: Int {
            switch status {
            case let .pull(_, state, _): state == .failing ? 0 : 1
            case .dirty: 2
            case .ahead: 3
            case .clean: 4
            }
        }

        public var hasPull: Bool { if case .pull = status { true } else { false } }
        public var isDirty: Bool { if case .dirty = status { true } else { false } }
    }

    /// The extra repos `session` is in beyond its first, each with its state, most active first. `pips` are the
    /// session's open PRs (`PullGlance.pips`); `worktrees` its own.
    public static func rows(extra repos: [Repo], pips: [PullGlance.Pip], worktrees: [Worktree]) -> [Row] {
        let rows: [Row] = repos.map { repo in
            if let pip = pips.first(where: { $0.ref.repo == repo }) {
                return Row(repo: repo, status: .pull(pip.ref, pip.state, word: pip.word))
            }
            var seen = Set<String>()
            var dirty = 0
            var ahead = 0
            for worktree in worktrees where worktree.repo == repo && seen.insert(worktree.id).inserted {
                guard let status = worktree.status else { continue }
                dirty += status.changedFiles + status.untrackedFiles
                ahead += status.ahead
            }
            if dirty > 0 { return Row(repo: repo, status: .dirty(dirty)) }
            if ahead > 0 { return Row(repo: repo, status: .ahead(ahead)) }
            return Row(repo: repo, status: .clean)
        }
        return rows.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element)
    }

    /// The names the pill's hover says: `docs-website · ingest · markgraph`.
    public static func names(_ repos: [Repo]) -> String { repos.map(\.name).joined(separator: " · ") }

    public enum Filter: Equatable, Sendable, Hashable, CaseIterable {
        case all, pulls, dirty

        public var title: String {
            switch self {
            case .all: "All"
            case .pulls: "PRs"
            case .dirty: "Dirty"
            }
        }
    }

    public static func count(_ filter: Filter, in rows: [Row]) -> Int { rows.count { matches($0, filter) } }

    public static func matches(_ row: Row, _ filter: Filter) -> Bool {
        switch filter {
        case .all: true
        case .pulls: row.hasPull
        case .dirty: row.isDirty
        }
    }

    /// What a chip and a typed filter leave: every word of `query` in the repo's name.
    public static func shown(_ rows: [Row], filter: Filter, query: String) -> [Row] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return rows.filter { row in
            matches(row, filter) && words.allSatisfy { row.repo.slug.lowercased().contains($0) }
        }
    }
}
