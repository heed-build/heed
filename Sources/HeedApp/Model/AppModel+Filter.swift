import Foundation
import HeedCore

/// The shared filter (`FilterQuery`'s successor, `FacetQuery`): what each list narrows by besides words, and the
/// bar's reads of it. The text a view keeps stays one string (`filters`), so words match exactly as they did.
extension AppModel {
    /// The facets `view` offers; nil for a list that filters by words only.
    func filterScope(for view: AppView) -> FilterScope? {
        switch view {
        case .sessions: .sessions
        case .history: .history
        case .ledger: .ledger
        case .mindmap: .mindmap
        case .browse: .browse
        case .repos: .worktrees
        default: nil
        }
    }

    func filterQuery(for view: AppView) -> FacetQuery? {
        filterScope(for: view)?.query(filter(for: view))
    }

    /// A session's facets; its goal only when the query asks for one (it is read from the Mindmap).
    func sessionFacets(_ session: Session, query: FacetQuery) -> FacetRow {
        session.facetRow(goal: query.values(of: "goal").isEmpty ? nil : goalTitle(of: session))
    }

    /// The Mindmap campaign's name a session's work is in, whatever the grouping.
    func goalTitle(of session: Session) -> String? {
        for instance in mindmap.instances {
            if let found = SessionCampaign.of(entry: session.id, in: mindmap.tree(instance)) { return found.title }
        }
        return nil
    }

    func worktreeFacets(_ worktree: Worktree) -> FacetRow {
        let session = session(for: worktree)
        let touched = session?.touched ?? lastCommits[worktree.path]
        let idle = touched.map { Int(Clock.now.timeIntervalSince($0) / 86400) }
        return worktree.facetRow(
            hasPR: session?.trackedPRs.contains { $0.repo == worktree.repo } == true,
            idleDays: idle
        )
    }

    /// Every row of `view`'s list before the filter narrows it, as facets: what the Filter menu counts.
    func filterFacetRows(for view: AppView) -> [FacetRow] {
        let now = Clock.now
        let components = ledger.components
        switch view {
        case .sessions:
            let all = FilterScope.sessions.query("goal:x")
            return sessions.map { sessionFacets($0, query: all) }
        case .history:
            return historyBrowser.everyEvent
                ? historyBrowser.items.map {
                    $0.facetRow(outcome: nil, components: $0.session.flatMap { components[$0] } ?? [], now: now)
                }
                : historyBrowser.entries.map { $0.facetRow(now: now, components: components[$0.id] ?? []) }
        case .ledger: return ledger.facetRows
        case .mindmap: return mindmap.allSiblings.map { $0.facetRow(components: mindmap.components(of: $0)) }
        case .browse: return browse.facetRows(now: now)
        case .repos:
            return worktrees.filter { !$0.isMain && !($0.branch.map(Runs.isRunBranch) ?? false) }
                .map(worktreeFacets)
        default: return []
        }
    }

    /// How many rows `view` holds before the filter, for "n of m".
    func filterTotal(_ view: AppView) -> Int {
        switch view {
        case .sessions: sessions.count
        case .history:
            historyBrowser.everyEvent
                ? historyBrowser.items.count
                : historyBrowser.entries.count + historyBrowser.items.count { $0.session == nil }
        case .ledger: ledger.entries.count
        case .mindmap: mindmap.allSiblings.count
        case .browse: browse.facetRows().count
        case .repos: worktrees.count { !$0.isMain && !($0.branch.map(Runs.isRunBranch) ?? false) }
        default: 0
        }
    }

    /// The values of `facet` and how many rows hold each, for the menu and `⇥`.
    func filterValues(_ view: AppView, _ facet: String) -> [(value: String, count: Int)] {
        FacetCounts.values(filterFacetRows(for: view), facet: facet)
    }

    /// The fields and values the filter being typed can complete to, from the rows the view holds right now.
    func filterSchema(for view: AppView) -> FilterSchema? {
        guard let scope = filterScope(for: view) else { return nil }
        let rows = filterFacetRows(for: view)
        return FilterSchema(facets: scope.facets, recent: filterRecent) { FacetCounts.values(rows, facet: $0) }
    }

    /// The completion list under the field while it is typed in; nil when there is none to show.
    var filterSuggestions: FilterSuggestions? {
        guard filtering, !filterListClosed, let schema = filterSchema(for: view) else { return nil }
        let perf = Perf.begin("filter.suggest")
        defer { perf.end() }
        return FilterCompletion.suggestions(filterCaret.text, schema: schema)
    }

    /// The line `⇥` and ↩ on the list take, kept inside the list.
    func chosenFilterIndex(in suggestions: FilterSuggestions) -> Int {
        min(max(filterChoice, 0), suggestions.items.count - 1)
    }

    func moveFilterChoice(_ step: Int, text _: String) {
        guard let list = filterSuggestions else { return }
        let count = list.items.count
        filterChoice = (chosenFilterIndex(in: list) + step + count) % count
    }

    /// The text with the chosen line accepted; nil when no list is showing.
    func acceptedFilter(_ text: String) -> String? {
        guard let list = filterSuggestions, text == filterCaret.text else { return nil }
        return acceptFilter(list.items[chosenFilterIndex(in: list)], text: text)
    }

    /// A click on a line of the list.
    func acceptFilterSuggestion(_ item: FilterSuggestion) {
        let text = filterCaret.text
        setFilterText(view, acceptFilter(item, text: text))
        filterChoice = 0
    }

    private func acceptFilter(_ item: FilterSuggestion, text: String) -> String {
        let next = FilterCompletion.accepting(item, in: text)
        if item.kind == .value { rememberFilterPicks(next) }
        return next
    }

    /// `⌫` in an empty word: the text without the token it ends in.
    func removingLastFilterToken(_ text: String) -> String? {
        guard let scope = filterScope(for: view) else { return nil }
        return FilterCompletion.removingLastToken(text, facets: scope.facets)
    }

    /// Remembers the finished tokens of `text` so the next list ranks them first.
    func rememberFilterPicks(_ text: String) {
        guard let scope = filterScope(for: view) else { return }
        for token in scope.query(text).tokens where !token.partial {
            for value in token.values.reversed() {
                filterRecent = FilterCompletion.remembering(token.facet + ":" + value, in: filterRecent)
            }
        }
    }

    /// `⇥` in the filter: the facet or value being typed, completed.
    func completeFilter(_ text: String) -> String? {
        guard let scope = filterScope(for: view) else { return nil }
        let rows = filterFacetRows(for: view)
        return FacetQuery.complete(text, facets: scope.facets) { facet in
            FacetCounts.values(rows, facet: facet).map(\.value)
        }
    }

    /// Whether a filter (a token or text) narrows the sessions list.
    var sessionsFiltered: Bool { !(filterQuery(for: .sessions)?.isEmpty ?? true) }

    /// The Filter menu's SHOW ONLY rows: each state the sessions hold, with how many.
    var sessionFilterStates: [(value: String, count: Int)] {
        SessionsBar.stateRows(filterValues(.sessions, "state"))
    }

    func toggleFilter(_ view: AppView, _ facet: String, _ value: String) {
        guard let query = filterQuery(for: view) else { return }
        setFilterText(view, query.toggling(facet, value).text)
    }

    func removeFilter(_ view: AppView, _ facet: String) {
        guard let query = filterQuery(for: view) else { return }
        setFilterText(view, query.removing(facet).text)
    }
}
