import Foundation
import HeedCore
import Observation

/// Browse's state: the cached items, the saved queries and the scopes in the rail, the query you are on, and the
/// fetch that fills it. The list is a function of these: `rows` is the cache narrowed by the query (`BrowseFilter`),
/// so a cached answer draws at once and a fresh one replaces it as it arrives. GitHub is asked only on demand: when
/// you enter Browse, change scope or query, show older, or refresh. Never on the sync's poll.
@MainActor @Observable
final class BrowseModel {
    enum Load: Equatable {
        case idle
        case loading
        case failed(String)
    }

    /// What the last fetch said about its search.
    struct Meta: Equatable {
        var total: Int
        /// "All checkouts" took this many searches, of this many its orgs needed.
        var groups = 1
        var groupsTotal = 1
        var capped: Bool
        var hidden: Int
        var fetchedAt: Date
    }

    private(set) var store: BrowseStore?
    /// Set when `browse.sqlite` could not be opened: the list's notice, kept for as long as Browse works without it.
    private(set) var cacheProblem: String?
    /// Set when a write to `browse.sqlite` failed, once per session: the list's notice, which stays.
    private(set) var writeProblem: String?
    @ObservationIgnored private var writeNotice = BrowseWriteNotice()
    /// Why a saved query's count could not be had, by query id: its tooltip says so until it can.
    var countProblems: [String: String] = [:]
    @ObservationIgnored var counts = BrowseCountLedger()
    /// The teams you are in (`org/team`), read once, the first time a review is asked of a team.
    private(set) var viewerTeams: Set<String> = []
    private var teamsAsked = false
    /// The notices of the answer to the query on screen: another query's are not shown.
    var notices: [BrowseNotice] { noticed?.query == query ? noticed?.list ?? [] : [] }
    private var noticed: (query: BrowseQuery, list: [BrowseNotice])?
    /// The agent runs on items (Fix, Implement, Chat, Review).
    let runs = BrowseRunsModel()
    var items: [BrowseItem] = []
    /// The items the query keeps, in the sort order: what the list draws.
    private(set) var allRows: [BrowseItem] = []
    /// The quick filter at the right of the count (`BrowseWorkFilter`): nil shows every row.
    var workFilter: BrowseWorkFilter?
    /// Which items have sessions or goals started from them (`BrowseOrigins`), kept up to date by the app.
    var origins = BrowseOrigins.empty
    /// What the list draws: `allRows`, narrowed by the quick filter while it is on and something qualifies.
    var rows: [BrowseItem] {
        guard let filter = shownFilter else { return allRows }
        return allRows.filter { filter.keeps($0, hasRun: runs.current(for: $0.id) != nil, origins: origins) }
    }

    /// How many rows the quick filter `filter` would keep.
    func count(of filter: BrowseWorkFilter) -> Int {
        allRows.count { filter.keeps($0, hasRun: runs.current(for: $0.id) != nil, origins: origins) }
    }

    /// The filters on offer: those some row qualifies for.
    var offeredFilters: [BrowseWorkFilter] { BrowseWorkFilter.allCases.filter { count(of: $0) > 0 } }

    /// The filter that is on, unless nothing qualifies any more.
    var shownFilter: BrowseWorkFilter? { workFilter.flatMap { count(of: $0) > 0 ? $0 : nil } }
    var queries: [SavedQuery] = []
    /// When each saved query was last run, for the quick jump's order: kept per Mac, not in the fake world.
    private(set) var queryUsed: [String: Date] = [:]
    var scopes: [BrowseScope] = []
    /// Which orgs of the rail's Scopes are open, kept per Mac (not in the fake world).
    private(set) var rail = BrowseRailExpansion()
    var query = BrowseQuery(tokens: [.state(.open)])
    /// The saved query `query` is, until you change it.
    var activeQuery: String?
    private(set) var sort = BrowseSort.updated
    private(set) var search = ""
    private(set) var load = Load.idle
    private(set) var meta: Meta?
    /// What GitHub counted for a scope or a saved query, by id: the rail's numbers (the cache's own count until then).
    private(set) var scopeTotals: [String: Int] = [:]
    var queryTotals: [String: Int] = [:]
    /// Saved queries with something new since you looked: the blue dot.
    private(set) var newQueries: Set<String> = []
    /// How many repos an org has, as GitHub said.
    private(set) var repoCounts: [String: Int] = [:]
    /// heed's reads of items, by item id: local to this Mac, never written to GitHub.
    var reads: BrowseReads = [:]
    /// Reads being written (or queued), and why one failed, by item id.
    var readRuns: [String: SummaryRun] = [:]
    var readFailures: [String: SummaryFailure] = [:]
    var readProgress: SummaryProgress?
    var palette: BrowsePalette?
    /// The add-filter popover (`/`), and the org view builder ("Create <org> view").
    var builder: BrowseBuilder?
    var orgBuilder: BrowseOrgBuilder?
    /// An agent verb that was refused before it made a run (the runs are at their cap), by item id: the reader says so
    /// until it is dismissed (esc), another verb starts, or the item's run begins.
    var startRefusals: [String: StartRefusal] = [:]

    struct StartRefusal: Equatable {
        var verb: BrowseVerb
        var why: String
    }

    /// A GitHub bulk action on the picked items, on its step (typing, confirm, report).
    var bulk: BrowseBulkForm?
    /// The Start work forms a "session per repo" has left to open, one as each form closes.
    var eachQueue: [BrowseEachSession] = []
    /// The layout Browse is drawn in, set by its view from the width it has, so commands can follow it.
    var layout = BrowseLayout.wide
    /// Half and third widths: the reader is pushed over the list (↩), and esc goes back to the list.
    var reading = false
    /// Third width: the scope chip's jump sheet (queries and scopes).
    var jumpSheet = false
    /// Third width: the row the keys are on in the jump sheet (scopes first, then queries).
    var jumpCursor = 0
    /// How tall the rail is drawn (0 until measured): Queries folds by it until you choose, and its rows are capped by
    /// it.
    var railHeight: Double = 0
    /// The last key press that scrolled the reader (ctrl-e, ctrl-y): the reader scrolls when `seq` changes.
    var readerScroll = ReaderScrollRequest()
    /// When each saved query's count was last asked of GitHub, so the rail's refresh is slow.
    @ObservationIgnored var countsTask: Task<Void, Never>?
    @ObservationIgnored var forYouTask: Task<Void, Never>?
    @ObservationIgnored var forYouCountedAt: [BrowseForYou.Kind: Date] = [:]
    @ObservationIgnored private var pruneTask: Task<Void, Never>?
    /// What Browse works inside: the orgs and repos checked out, as `repos` says now (never stored).
    private(set) var checkouts = BrowseCheckouts(records: [])
    private(set) var settings = BrowseSettings()
    private(set) var viewer: String?
    /// `trusted_authors` (the pilot defaults), which the `external` filter and the rows read.
    private(set) var trustedAuthors: [String] = []
    let fixture: Bool
    /// What an answer changes in the list that waits for you (new, gone and reordered rows), while an item is held.
    private(set) var pending: BrowseDiff?
    /// The rows the last automatic refresh brought: marked until the next answer lands.
    private(set) var fresh: Set<String> = []
    /// The refresh in flight asks quietly: no spinner, no "asking GitHub".
    private(set) var silent = false
    /// When each scope and query was last answered, and how many fetches failed in a row, the last one when.
    @ObservationIgnored private var answered: [BrowseQuery: Date] = [:]
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var failedAt: Date?
    /// The held answer: what GitHub listed, and the rows it no longer lists.
    @ObservationIgnored private var held: (fetched: [BrowseItem], gone: Set<String>)?
    /// What the list is held by (the cursor, the picks, the reader, a run, a sheet): set by the app model.
    @ObservationIgnored var holdState: (() -> BrowseRefreshPolicy.State)?
    /// Where the cursor and the picks are, so a held diff keeps them.
    @ObservationIgnored var cursorState: (() -> (id: String?, index: Int, picks: Set<String>))?
    /// The cursor and the picks after a held diff was applied.
    @ObservationIgnored var adopt: ((BrowseRefreshApply.Outcome) -> Void)?
    /// What happens once a fetch landed: the ahead reads of the view.
    @ObservationIgnored var landed: (() -> Void)?
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    @ObservationIgnored private(set) var started = false

    init(fixture: Bool) {
        self.fixture = fixture
        if !fixture, let saved = UserDefaults.standard.dictionary(forKey: "browseQueryUsed") as? [String: Double] {
            queryUsed = BrowseQueryUsed.capped(saved.mapValues { Date(timeIntervalSince1970: $0) })
        }
        if !fixture {
            let defaults = UserDefaults.standard
            rail = BrowseRailExpansion(
                open: Set(defaults.stringArray(forKey: Self.railOpenKey) ?? []),
                seen: Set(defaults.stringArray(forKey: Self.railSeenKey) ?? [])
            )
            railOrder = defaults.string(forKey: Self.railOrderKey).flatMap(BrowseRailScopes.Order.init) ?? .count
        }
    }

    private static let railOpenKey = "browseRailExpanded"
    private static let railOrderKey = "browseRailOrder"
    /// True while the rail's repo counts are being asked again (the refresh button spins).
    private(set) var refreshingScopeCounts = false
    @ObservationIgnored private var scopeCountsTask: Task<Void, Never>?

    /// How the rail lists orgs and repos; kept on this Mac.
    var railOrder: BrowseRailScopes.Order = .count {
        didSet {
            guard !fixture, oldValue != railOrder else { return }
            UserDefaults.standard.set(railOrder.rawValue, forKey: Self.railOrderKey)
        }
    }

    private static let railSeenKey = "browseRailOpenedOnce"

    private func keepRail() {
        guard !fixture else { return }
        UserDefaults.standard.set(rail.open.sorted(), forKey: Self.railOpenKey)
        UserDefaults.standard.set(rail.seen.sorted(), forKey: Self.railSeenKey)
    }

    /// The rows of the rail's Scopes: what is under an org shows only when it is open.
    var railScopes: BrowseRailScopes.Result {
        var latest: [String: Date] = [:]
        if railOrder == .recent {
            for item in items {
                for key in [item.repo.org.lowercased(), item.repo.slug.lowercased()]
                    where item.updatedAt > (latest[key] ?? .distantPast)
                {
                    latest[key] = item.updatedAt
                }
            }
        }
        return BrowseRailScopes.rows(
            pinned: scopes, checkouts: checkouts, expanded: rail.open, order: railOrder
        ) { scope in
            switch scope {
            case let .org(org): .init(open: count(of: scope), active: latest[org.lowercased()])
            case let .repo(repo): .init(open: count(of: scope), active: latest[repo.slug.lowercased()])
            default: .init()
            }
        }
    }

    /// The refresh button: ask GitHub again how many are open in each org and repo the rail shows, one after the
    /// other so a long rail never asks all at once. Nothing is asked in the fake world.
    func refreshScopeCounts() {
        guard !fixture, !refreshingScopeCounts else { return }
        let asked = railScopes.rows.map(\.scope).filter { !$0.isOwnRepos }
        refreshingScopeCounts = true
        scopeCountsTask = Task { [weak self] in
            for scope in asked {
                guard let self, !Task.isCancelled else { break }
                let query = BrowseQuery(scope: scope, tokens: [.state(.open)])
                guard BrowseFetch.refusal(for: query, checkouts: checkouts) == nil else { continue }
                if let total = try? await BrowseFetch.count(
                    query, maxAgeDays: settings.maxAgeDays, checkouts: checkouts
                ) { scopeTotals[scope.id] = total }
            }
            self?.refreshingScopeCounts = false
        }
    }

    /// A click on an org row: it becomes the scope and opens; clicking the org that already is the scope closes it
    /// (and asks GitHub nothing).
    func clickOrg(_ org: String) {
        let wasScope = scope == .org(org)
        rail.clicked(org, wasScope: wasScope)
        keepRail()
        if !wasScope { go(to: .org(org)) }
    }

    /// The chevron, or `browse.scope.toggle`: opens or closes an org without changing the scope.
    func toggleExpansion(of org: String) {
        rail.toggle(org)
        keepRail()
    }

    var scope: BrowseScope? { query.scope }

    // MARK: For you

    /// The For you entry the list is on, read from the query's marker.
    var forYou: BrowseForYou.Kind? { BrowseForYou.kind(of: query) }

    /// What each entry's last answer listed (thread ids), kept in `browse.sqlite` so the list draws at once.
    private(set) var forYouIDs: [BrowseForYou.Kind: [String]] = [:]
    /// Which threads you have looked at, and since when nothing is new.
    private(set) var seen = BrowseSeen()

    /// The fake world's threads that only For you lists, so no other list there changes.
    private(set) var fixtureForYou: [BrowseItem] = []

    /// The threads looked at since the list was opened: they stay in "new since you looked" until the list is asked
    /// for again, so a row you open does not vanish under the cursor.
    private(set) var lookedThisVisit: Set<String> = []

    /// The cached items an entry's last answer listed, and for "new" only the new ones (and those you just opened).
    private func pool(_ kind: BrowseForYou.Kind) -> [BrowseItem] {
        let ids = Set(forYouIDs[kind] ?? [])
        // The fake world's own threads win over a cached one with the same id.
        var seenIDs = Set<String>()
        return (fixtureForYou + items).filter { seenIDs.insert($0.id).inserted }.filter { item in
            ids.contains(item.id) && (BrowseForYou.keeps(kind, item, viewer: viewer, seen: seen)
                || lookedThisVisit.contains(item.id))
        }
    }

    /// The rows of an entry, as its list draws them: the answer narrowed to open items inside the age cap, and for
    /// "new since you looked" to what changed after you looked.
    func forYouRows(_ kind: BrowseForYou.Kind, now: Date = Clock.now) -> [BrowseItem] {
        let filter = BrowseFilter(
            query: BrowseQuery(), viewer: viewer, maxAgeDays: settings.maxAgeDays, reads: reads, checkouts: checkouts,
            trustedAuthors: trustedAuthors
        )
        return pool(kind).filter { filter.matches($0, now: now) }
    }

    /// The rail's number for an entry: what its list holds, nil (a dash) when Browse would not search.
    func count(of kind: BrowseForYou.Kind, now: Date = Clock.now) -> Int? {
        guard BrowseFetch.refusal(for: BrowseForYou.query(kind), checkouts: checkouts) == nil else { return nil }
        return forYouRows(kind, now: now).count
    }

    /// Whether a thread is new to you: the blue dot on its row in a For you list.
    func isUnseen(_ item: BrowseItem) -> Bool { seen.isNew(item, viewer: viewer) }

    /// Opens an entry: its answer so far draws at once, and GitHub is asked.
    func runForYou(_ kind: BrowseForYou.Kind) {
        lookedThisVisit = []
        query = BrowseForYou.query(kind)
        activeQuery = nil
        changed()
    }

    /// You looked at these threads: they are not new until something changes after now (and not by you).
    func markSeen(_ looked: [BrowseItem], at time: Date = Date(), hold: Bool = true) {
        let ids = looked.filter { seen.isNew($0, viewer: viewer) }.map(\.id)
        guard !ids.isEmpty else { return }
        for id in ids {
            seen.marks[id] = time
        }
        if hold { lookedThisVisit.formUnion(ids) } else { lookedThisVisit.subtract(ids) }
        refilter()
        persist("what you have looked at") { try await $0.markSeen(ids, at: time) }
    }

    /// `x all done`: everything new in the list is looked at.
    func markAllSeen() {
        lookedThisVisit = []
        markSeen(allRows, hold: false)
        refilter()
    }

    /// Why the query is not asked, or nil: its org is not checked out, or nothing is.
    var refusal: BrowseFetchError? { BrowseFetch.refusal(for: query, checkouts: checkouts) }

    /// The first scan of the repos is done: before it, an empty or partial list of checkouts is not a Mac with fewer
    /// repos, and nothing is pruned.
    var reposSettled = false {
        didSet { if reposSettled, !oldValue { schedulePrune() } }
    }

    /// The checkouts changed (a clone, a removal, repos loaded): the list and the counts follow.
    func setCheckouts(_ new: BrowseCheckouts) {
        guard new != checkouts else { return }
        checkouts = new
        schedulePrune()
        let plan = BrowseCheckoutsChange.plan(started: started, inFront: inFront())
        guard plan != .nothing else { return }
        refilter()
        counts.reset()
        countProblems = [:]
        switch plan {
        case .refilterAndFetch: fetch()
        // GitHub is asked only on demand: with another view in front the answers are marked stale, and Browse asks
        // when it is next entered.
        case .refilterAndMarkStale: answered = [:]
        case .nothing: break
        }
    }

    /// Whether Browse (any of its tabs) is the view in front; set by the app. Until it is, nothing is asked.
    @ObservationIgnored var inFront: @MainActor () -> Bool = { false }

    /// Drops what the cache holds outside the checkouts, quietly: once the checkouts have been steady for a while (so
    /// a repo list still loading never wipes anything), at utility priority, off the main actor, in batches. Never in
    /// the fake world, and never with nothing checked out (`BrowseStore.prune` does nothing for no orgs).
    func schedulePrune(after delay: Duration = .seconds(20)) {
        pruneTask?.cancel()
        guard !fixture, let store, BrowsePrune.mayRun(reposSettled: reposSettled, orgs: checkouts.orgNames) else {
            return
        }
        // The orgs are read again before every batch: a prune already past its sleep never works from a stale list.
        let current: @Sendable () async -> [String] = { [weak self] in
            await MainActor.run { self?.checkouts.orgNames ?? [] }
        }
        pruneTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            if let removed = try? await store.prune(currentOrgs: current), removed > 0 {
                NSLog("heed: Browse's cache dropped \(removed) items outside what is checked out")
            }
        }
    }

    /// The query a saved one runs as: inside the scope you are in, unless it names a place of its own (then the scope
    /// neither widens nor narrows it). With no scope either, it runs inside the checkouts.
    func effective(_ saved: SavedQuery) -> BrowseQuery {
        var next = saved.query
        if next.scope == nil, !next.hasOwnPlace { next.scope = scope }
        return next
    }

    /// The cached items the query can show: with no place of its own it is the checked-out orgs' items only.
    private func visible(_ query: BrowseQuery) -> [BrowseItem] {
        // A For you entry is its own answer, never the whole cache: the cache holds what other lists fetched.
        if let kind = BrowseForYou.kind(of: query) { return pool(kind) }
        guard query.scope == nil, !query.hasOwnPlace else { return items }
        return items.filter { checkouts.contains(org: $0.repo.org) }
    }

    var activeSaved: SavedQuery? { queries.first { $0.id == activeQuery } }

    // MARK: Opening

    /// Opens `browse.sqlite` beside the domain file, then draws what it kept: queries, scopes, items, and where you
    /// were.
    func open(beside file: URL) async {
        let opened = await BrowseStore
            .open(at: file.deletingLastPathComponent().appendingPathComponent("browse.sqlite"))
        store = opened.store
        guard let store else {
            // Memory only: what is fetched this run is kept this run. Browse is not inert, and the list says why.
            cacheProblem = BrowseCacheNotice.text(reason: opened.problem ?? "unknown error")
            started = true
            refilter()
            return
        }
        do {
            if try await !store.flag("starters") {
                // Agent-ready leads; the others follow.
                for starter in [SavedQuery.agentReady] + SavedQuery.starters {
                    try await store.save(starter)
                }
                try await store.setFlag("starters")
                try await store.setFlag("starter-agent-ready")
            } else if try await !store.flag("starter-agent-ready") {
                // Added with heed's read: once for those who had the first four, at the end.
                try await store.save(SavedQuery.agentReady)
                try await store.setFlag("starter-agent-ready")
            }
            queries = try await store.savedQueries()
            scopes = try await store.scopes()
            items = try await store.items()
            reads = try await store.reads()
            seen = try await store.seen()
            for kind in BrowseForYou.Kind.allCases {
                forYouIDs[kind] = try await store.forYouIDs(kind)
            }
            if let last = try await store.last() {
                query = last.query
                query.scope = last.scope
                if let owner = last.scope?.owner {
                    rail.picked(owner)
                    keepRail()
                }
            }
            try await store.prune(now: Date())
        } catch {
            NSLog("heed: could not read Browse's cache: \(error)")
        }
        started = true
        refilter()
        schedulePrune()
    }

    /// Writes `work` to `browse.sqlite` off the main actor. A failure is logged every time and said once per session
    /// (`writeProblem`): what could not be kept is gone at the next start, which the person should know.
    func persist(_ what: String, _ work: @escaping @Sendable (BrowseStore) async throws -> Void) {
        guard let store else { return }
        Task { [weak self] in
            do { try await work(store) } catch {
                let reason = BrowseCacheNotice.reason(for: error)
                NSLog("heed: Browse could not save \(what): \(reason)")
                self?.writeFailed(what, reason)
            }
        }
    }

    private func writeFailed(_ what: String, _ reason: String) {
        if let text = writeNotice.failed(what: what, reason: reason) { writeProblem = text }
    }

    /// The fake world's: the notice a failed write shows.
    func showWriteProblem(_ what: String, _ reason: String) { writeFailed(what, reason) }

    /// The fake world's: the notice as it reads for `reason`, for the shots.
    func showCacheProblem(_ reason: String) { cacheProblem = BrowseCacheNotice.text(reason: reason) }

    /// The fake world's: no store, what the fixtures say.
    func adoptFixtures() {
        let data = Fixtures.Browse.self
        items = data.cached
        reads = data.reads
        queries = data.queries
        scopes = data.scopes
        scopeTotals = data.scopeTotals
        queryTotals = data.queryTotals
        newQueries = data.newQueries
        query = data.last.query
        checkouts = BrowseCheckouts(records: data.records)
        forYouIDs = data.forYouIDs
        fixtureForYou = data.forYouItems
        seen = data.seen
        viewer = "you"
        rail = BrowseRailExpansion(open: data.expanded, seen: data.expanded)
        meta = Meta(total: data.total, capped: true, hidden: 0, fetchedAt: Clock.now)
        started = true
        refilter()
    }

    func configure(_ settings: BrowseSettings, viewer: String?, trustedAuthors: [String] = []) {
        let moved = settings.maxAgeDays != self.settings.maxAgeDays || viewer != self.viewer
            || trustedAuthors != self.trustedAuthors
        self.settings = settings
        self.viewer = viewer
        self.trustedAuthors = trustedAuthors
        if moved { refilter() }
    }

    /// Who you are arrived (or changed) while Browse was already showing: what `@me` stands for moved, so the list and
    /// the rail's counts are judged again.
    func setViewer(_ viewer: String?) {
        guard viewer != self.viewer else { return }
        self.viewer = viewer
        refilter()
    }

    // MARK: What the list shows

    /// Draws the cache narrowed by the query. While an answer is held, the rows keep the places they have: a read
    /// arriving or a bulk action must not reorder the list under the cursor.
    func refilter(now: Date = Clock.now) {
        let next = BrowseFetch.refusal(for: query, checkouts: checkouts) == nil ? narrowed(query, now: now) : []
        guard held != nil else { return allRows = next }
        let place = Dictionary(allRows.enumerated().map { ($1.id, $0) }) { first, _ in first }
        allRows = next.enumerated().sorted {
            (place[$0.element.id] ?? Int.max, $0.offset) < (place[$1.element.id] ?? Int.max, $1.offset)
        }.map(\.element)
        recomputePending(now: now)
    }

    /// The items `query` keeps, in the sort order, and what `/` says over them: its words, as before, and its
    /// `facet:value` tokens.
    private func narrowed(
        _ query: BrowseQuery, now: Date, from pool: [BrowseItem]? = nil, searching: Bool = true
    ) -> [BrowseItem] {
        var filter = BrowseFilter(
            query: query, viewer: viewer, maxAgeDays: settings.maxAgeDays, reads: reads, checkouts: checkouts,
            trustedAuthors: trustedAuthors
        )
        filter.listed = listedIDs[query] ?? []
        let kept = filter.apply(to: pool ?? visible(query), sort: sort, now: now)
        guard searching else { return kept }
        let typed = FilterScope.browse.query(search.trimmingCharacters(in: .whitespaces))
        guard !typed.isEmpty else { return kept }
        let parts = typed.words
        return kept.filter { item in
            typed.matchesTokens(item.facetRow(read: reads[item.id], now: now))
                && parts.allSatisfy { part in
                    item.title.contains(part) || item.place.localizedCaseInsensitiveContains(part)
                        || item.labels.contains { $0.localizedCaseInsensitiveContains(part) }
                }
        }
    }

    /// The list before `/` narrows it: what the Filter menu counts.
    func facetRows(now: Date = Clock.now) -> [FacetRow] {
        guard BrowseFetch.refusal(for: query, checkouts: checkouts) == nil else { return [] }
        return narrowed(query, now: now, searching: false).map { $0.facetRow(read: reads[$0.id], now: now) }
    }

    /// The rows heed may read: the view without heed's own filters (they need a read to match, so a view narrowed by
    /// them would never show what is still unread).
    func readCandidates(now: Date = Clock.now) -> [BrowseItem] {
        var open = query
        open.tokens = query.githubTokens
        return narrowed(open, now: now)
    }

    /// Keeps heed's read of an item: in memory, on this Mac's disk, and in the list (a filter on it may now match).
    func keepRead(_ read: BrowseRead) {
        reads[read.itemID] = read
        readFailures[read.itemID] = nil
        refilter()
        persist("heed's read of \(read.itemID)") { try await $0.save(read) }
    }

    /// Items changed on GitHub by a bulk action: replaced in the cache and the list, and kept on disk.
    func apply(_ changed: [BrowseItem]) {
        guard !changed.isEmpty else { return }
        let byID = Dictionary(changed.map { ($0.id, $0) }) { _, last in last }
        items = items.map { byID[$0.id] ?? $0 }
        refilter()
        persist("the items you changed") { try await $0.record(changed, now: Date()) }
    }

    func setSearch(_ text: String) {
        search = text
        discardPending()
        refilter()
    }

    func cycleSort() {
        let all = BrowseSort.allCases
        sort = all[(all.firstIndex(of: sort)! + 1) % all.count]
        discardPending()
        refilter()
    }

    /// The count the rail shows for a scope: GitHub's when a fetch said, else the cache's.
    /// nil (a dash) for an org that is not checked out: nothing of it is searched.
    func count(of scope: BrowseScope, now: Date = Clock.now) -> Int? {
        let asked = BrowseQuery(scope: scope, tokens: [.state(.open)])
        guard BrowseFetch.refusal(for: asked, checkouts: checkouts) == nil else { return nil }
        return scopeTotals[scope.id] ?? BrowseFilter.count(
            asked, in: items, viewer: viewer, maxAgeDays: settings.maxAgeDays, now: now, reads: reads,
            checkouts: checkouts, trustedAuthors: trustedAuthors
        )
    }

    /// The tab's number: what the scope holds; nil for All checkouts (the rail says how many orgs).
    func scopeCount(_ scope: BrowseScope?) -> Int? { scope.flatMap { count(of: $0) } }

    /// nil (a dash) when the query would not be asked.
    func count(of saved: SavedQuery, now: Date = Clock.now) -> Int? {
        let asked = effective(saved)
        guard BrowseFetch.refusal(for: asked, checkouts: checkouts) == nil else { return nil }
        // heed's own filters count what heed has read: before it has read anything, that is not "0" but not known yet.
        if saved.query.tokens.contains(where: \.needsRead), reads.isEmpty, !fixture { return nil }
        // A query with heed's own filters has more than GitHub's total: the cache's count, narrowed by the reads.
        return (saved.query.localTokens.isEmpty || fixture ? queryTotals[saved.id] : nil) ?? BrowseFilter.count(
            asked, in: visible(asked), viewer: viewer, maxAgeDays: settings.maxAgeDays, now: now, reads: reads,
            checkouts: checkouts, trustedAuthors: trustedAuthors
        )
    }

    var newCount: Int { newQueries.count }

    /// `3 months` or `90 days`: the cap, as the header says it.
    var cap: String {
        let days = settings.maxAgeDays
        return days % 30 == 0 && days >= 60 ? "\(days / 30) months" : "\(days) days"
    }

    // MARK: Going somewhere

    /// Browses `scope`: opens its open items, keeps it in the rail, and asks GitHub.
    func go(to scope: BrowseScope?) {
        // A saved query you are on goes with you (Stale 30d+ in another org), unless it names a place of its own.
        var next = BrowseQuery(scope: scope, tokens: [.state(.open)])
        var keep = activeQuery
        if let saved = activeSaved, !saved.query.hasOwnPlace {
            next = saved.query
            next.scope = scope
        } else {
            keep = nil
        }
        next.showOlder = false
        query = next
        activeQuery = keep
        if let scope, checkouts.allows(BrowsePlace(owner: scope.owner)) {
            let before = rail
            rail.picked(scope.owner)
            if rail != before { keepRail() }
        }
        // Only a scope that is searched joins the rail: an org with no checkout shows the clone-first card instead.
        // An org's own repos is the first row under its org, never a row of its own.
        if let scope, !scopes.contains(scope), !scope.isOwnRepos,
           checkouts.allows(BrowsePlace(owner: scope.owner))
        {
            scopes.append(scope)
            persist("the scope \(scope.title)") { try await $0.pin(scope) }
        }
        changed()
    }

    func unpin(_ scope: BrowseScope) {
        scopes.removeAll { $0 == scope }
        persist("that the scope \(scope.title) is unpinned") { try await $0.unpin(scope) }
    }

    /// Runs a saved query, within the scope you are in when it names none (see `effective`).
    func run(_ saved: SavedQuery) {
        query = effective(saved)
        activeQuery = saved.id
        queryUsed[saved.id] = Clock.now
        if !fixture {
            queryUsed = BrowseQueryUsed.capped(queryUsed, alive: queries.isEmpty ? nil : Set(queries.map(\.id)))
            UserDefaults.standard.set(queryUsed.mapValues(\.timeIntervalSince1970), forKey: "browseQueryUsed")
        }
        newQueries.remove(saved.id)
        changed()
    }

    func nextScope(by step: Int) {
        guard !scopes.isEmpty else { return }
        let index = scope.flatMap { scopes.firstIndex(of: $0) }
        go(to: scopes[((index ?? (step > 0 ? -1 : 0)) + step + scopes.count) % scopes.count])
    }

    func nextQuery(by step: Int) {
        guard !queries.isEmpty else { return }
        let index = queries.firstIndex { $0.id == activeQuery }
        run(queries[((index ?? (step > 0 ? -1 : 0)) + step + queries.count) % queries.count])
    }

    /// "Show older" lifts the cap for this view; the same again puts it back.
    func toggleOlder() {
        query.showOlder.toggle()
        changed()
    }

    func changed() {
        discardPending()
        refilter()
        remember()
        fetch()
    }

    private func remember() {
        var last = query
        last.scope = nil
        let record = BrowseLast(scope: query.scope, query: last)
        persist("where you were") { try await $0.setLast(record) }
    }

    // MARK: Asking GitHub

    /// How an answer meets the list.
    enum Landing {
        /// You asked (a new scope or query, `r`): the list becomes the answer.
        case replace
        /// Coming back asked: rows you can see change in place, and new, gone and reordered rows wait when an item is
        /// held.
        case refresh
    }

    /// Asks GitHub for the query, off the main actor. What the cache held stays on screen until the answer lands; a
    /// failure leaves it and says why. Never in the fake world.
    func fetch(_ landing: Landing = .replace) {
        fetchTask?.cancel()
        // Nothing is sent for a place that is not checked out (the list says so), and nothing for no place with no
        // checkouts: `BrowseFetch` refuses both again, so this is only to not show "asking GitHub".
        guard !fixture, started, refusal == nil else { return load = .idle }
        let asked = query
        let days = settings.maxAgeDays
        let checkouts = checkouts
        // A For you entry is several searches (GitHub's has no OR across them), each through the same gate.
        let kind = BrowseForYou.kind(of: asked)
        load = .loading
        silent = landing == .refresh
        fetchTask = Task { [weak self] in
            do {
                let result: BrowseFetch.Result = if let kind {
                    try await BrowseFetch.searchAll(
                        BrowseForYou.searches(kind, over: asked), maxAgeDays: days, checkouts: checkouts
                    )
                } else {
                    try await BrowseFetch.search(asked, maxAgeDays: days, checkouts: checkouts)
                }
                guard !Task.isCancelled, let self else { return }
                if let kind { keepForYou(kind, result.items) }
                land(result, for: asked, landing)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self else { return }
                failures += 1
                failedAt = Date()
                silent = false
                load = .failed((error as? CustomStringConvertible)?.description ?? error.localizedDescription)
            }
        }
    }

    /// A quiet answer: its items join the cache and the entry's list, and the list on screen is redrawn from them.
    func absorb(_ listed: [BrowseItem], for kind: BrowseForYou.Kind) {
        var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
        for item in listed {
            byID[item.id] = item
        }
        items = Array(byID.values)
        keepForYou(kind, listed)
        persist("the items GitHub listed") { try await $0.record(listed, now: Date()) }
        // The list on screen keeps its rows while an item is held: only a list that is not this entry's is redrawn.
        if forYou != kind { refilter() }
    }

    /// What an entry's answer listed: kept in memory and on disk, before the list is drawn from it.
    private func keepForYou(_ kind: BrowseForYou.Kind, _ listed: [BrowseItem]) {
        let ids = listed.map(\.id)
        forYouIDs[kind] = ids
        persist("what \(kind.title) listed") { try await $0.setForYouIDs(ids, for: kind) }
    }

    /// What the refresh policy reads of this model: how old the last answer for this scope and query is, whether a
    /// fetch runs, how the last ones went.
    func refreshState(now: Date = Date()) -> BrowseRefreshPolicy.State {
        var state = BrowseRefreshPolicy.State()
        state.autoRefresh = settings.autoRefresh
        state.refreshAfter = settings.refreshAfter
        state.age = answered[query].map { now.timeIntervalSince($0) }
        state.inFlight = load == .loading
        state.failures = failures
        state.sinceFailure = failedAt.map { now.timeIntervalSince($0) }
        state.fixture = fixture || !started
        state.hasQuery = query.scope != nil || !query.tokens.isEmpty
        return state
    }

    /// The ids GitHub listed for the query on screen, from its last answer.
    private var listedIDs: [BrowseQuery: Set<String>] = [:]
    /// A review asked of a team is yours only when you are in it: the teams are read the first time one shows up.
    private func loadTeams(whenAskedOf items: [BrowseItem]) {
        guard !teamsAsked, !fixture,
              items.contains(where: { $0.requestedReviewers?.contains { $0.contains("/") } == true }) else { return }
        teamsAsked = true
        Task { [weak self] in
            let teams = await GitHub.viewerTeams(caller: "browse.teams")
            self?.viewerTeams = teams
        }
    }

    private func land(_ result: BrowseFetch.Result, for asked: BrowseQuery, _ landing: Landing) {
        guard asked == query else { return }
        meta = Meta(
            total: result.total, groups: result.groups, groupsTotal: result.groupsTotal, capped: result.capped,
            hidden: result.hidden, fetchedAt: result.fetchedAt
        )
        answered[asked] = result.fetchedAt
        // What GitHub listed is its judgement, on bodies and labels heed does not hold: the list keeps all of it.
        listedIDs = [asked: Set(result.items.map(\.id))]
        noticed = (asked, result.notices)
        loadTeams(whenAskedOf: result.items)
        failures = 0
        failedAt = nil
        if let scope = asked.scope, asked.tokens == [.state(.open)] { scopeTotals[scope.id] = result.total }
        if let id = activeQuery, asked.localTokens.isEmpty {
            queryTotals[id] = result.total
            counts.succeeded(id, at: Date())
            countProblems[id] = nil
        }
        load = .idle
        silent = false
        fresh = []
        let gone = BrowseRefreshApply.gone(
            shown: allRows, fetched: result.items, capped: result.capped, partial: result.groups < result.groupsTotal
        )
        let kept = result.items
        persist("the items GitHub listed") { try await $0.record(kept, now: Date()) }
        let holding = landing == .refresh && (holdState?().holds ?? false)
        if holding {
            hold(result.items, gone: gone)
        } else if landing == .refresh, let cursor = cursorState?() {
            // Nothing is held: the list becomes the answer, the cursor staying on its item.
            held = nil
            pending = nil
            let outcome = replace(with: result.items, gone: gone, cursor: cursor)
            adopt?(outcome)
        } else {
            held = nil
            pending = nil
            var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
            for item in result.items {
                byID[item.id] = item
            }
            items = byID.values.filter { !gone.contains($0.id) }
            forget(gone)
            refilter()
        }
        landed?()
    }

    /// An answer under a held item: the rows on screen take their new fields at once, where they are; the rest waits.
    private func hold(_ fetched: [BrowseItem], gone: Set<String>) {
        let shown = Set(allRows.map(\.id))
        var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
        for item in fetched where shown.contains(item.id) {
            byID[item.id] = item
        }
        items = Array(byID.values)
        held = (fetched, gone)
        let latest = Dictionary(fetched.map { ($0.id, $0) }) { _, last in last }
        allRows = allRows.map { latest[$0.id] ?? $0 }
        recomputePending()
    }

    /// The list a held answer would make, against what is on screen.
    private func recomputePending(now: Date = Clock.now) {
        guard let held else { return pending = nil }
        var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
        for item in held.fetched {
            byID[item.id] = item
        }
        let target = narrowed(query, now: now, from: byID.values.filter { !held.gone.contains($0.id) })
        let latest = Dictionary(held.fetched.map { ($0.id, $0) }) { _, last in last }
        // Rows on screen take their fields now, so what is left is only what moves, comes or goes.
        allRows = allRows.map { latest[$0.id] ?? $0 }
        let diff = BrowseDiff.between(current: allRows, fetched: target, order: sort)
        if diff.isStructural {
            pending = diff
        } else {
            pending = nil
            self.held = nil
        }
    }

    private func replace(
        with fetched: [BrowseItem], gone: Set<String>, cursor: (id: String?, index: Int, picks: Set<String>)
    ) -> BrowseRefreshApply.Outcome {
        var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
        for item in fetched {
            byID[item.id] = item
        }
        items = byID.values.filter { !gone.contains($0.id) }
        forget(gone)
        let target = narrowed(query, now: Clock.now)
        let diff = BrowseDiff.between(current: allRows, fetched: target, order: sort)
        let outcome = BrowseRefreshApply.apply(
            diff, to: allRows, cursorID: cursor.id, cursorIndex: cursor.index, picks: cursor.picks
        )
        allRows = outcome.rows
        fresh = outcome.fresh
        return outcome
    }

    /// Makes the held answer the list (`r` on the banner): the cursor stays on its item, the picks that still exist
    /// stay picked.
    func applyPending() {
        guard let held, let cursor = cursorState?() else { return }
        recomputePending()
        guard pending != nil else { return }
        var byID = Dictionary(items.map { ($0.id, $0) }) { _, last in last }
        for item in held.fetched {
            byID[item.id] = item
        }
        items = byID.values.filter { !held.gone.contains($0.id) }
        forget(held.gone)
        self.held = nil
        pending = nil
        let outcome = replace(with: [], gone: [], cursor: cursor)
        adopt?(outcome)
    }

    /// The fake world's: a held diff drawn as given (the shots and previews), with no answer behind it.
    func previewPending(_ diff: BrowseDiff?) { pending = diff }

    private func discardPending() {
        held = nil
        pending = nil
        fresh = []
    }

    /// Drops rows GitHub no longer lists from the cache, so a restart does not bring them back.
    private func forget(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        let gone = Array(ids)
        persist("which items are gone") { try await $0.forget(ids: gone) }
    }

    /// The palette's calls to gh (an org's repos, its repo count) run through this: three at a time, one per key.
    @ObservationIgnored let loadGate = BrowseLoadGate(limit: 3)

    /// How many repos an org has, asked once for the guidance on big ones: not again while it is being asked, and
    /// a few orgs at a time.
    func learnRepoCount(of owner: String) {
        guard !fixture, repoCounts[owner.lowercased()] == nil else { return }
        let gate = loadGate
        Task { [weak self] in
            let asked = await gate.run(key: "count:" + owner.lowercased()) { await BrowseFetch.repoCount(owner: owner) }
            guard let count = asked ?? nil else { return }
            self?.repoCounts[owner.lowercased()] = count
            self?.palette?.setRepoCount(count, of: owner)
        }
    }
}

/// One of the Start work forms a "session per repo" opens: the repo and the prompt for its picks.
struct BrowseEachSession: Equatable {
    var repo: String
    var prompt: String
    /// The session's work is an external contributor's: it gets no setup (`StartWorkPlan.external`).
    var external: ExternalWork?
}

/// One press of a reader scroll key: a new `seq` is a new press, `direction` is +1 (down) or -1 (up).
struct ReaderScrollRequest: Equatable {
    var seq = 0
    var direction = 1
    var count = 1
}
