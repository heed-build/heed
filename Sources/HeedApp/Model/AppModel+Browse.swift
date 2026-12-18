import AppKit
import HeedCore

/// Browse (`gb`): the issues and PRs of an org, a repo or a Project, searched on GitHub, with the thread beside them.
/// The list is `browse.rows`; the cursor and the picks are `itemCursor` and `picked` as in Attention.
extension AppModel {
    /// Whether this is the fake world: no IO, and its own Mac.
    var isFixtureWorld: Bool { isFixture }

    /// A click on a rail row: the list starts again at the top. A query or a For you row belongs to the Issues & PRs
    /// tab, so it leaves the Worktrees tab; a scope keeps the tab you are on, and the table follows it.
    func browseOpenedQuery(query: Bool = false) {
        browse.reading = false
        itemCursor[.browse] = 0
        if query, view == .repos || view.isAutopilot { view = .browse }
        if view == .repos { pickWorktreeScope(browse.scope) }
        // A scope keeps Autopilot's tab: a repo's rows, or Where at the wider scopes. Its queries (Running now,
        // Stalled,
        // Done) start the tab again.
        if view.isAutopilot {
            if case .repo? = browse.scope { view = .autopilotRepo } else { view = .autopilotWhere }
        }
        browseSelectionChanged()
    }

    /// `browse.foryou [entry]` (`gF`): Browse's For you list, the entry by name, else the first, else the next. From
    /// anywhere: the view comes to Browse.
    func openForYou(_ argument: String?) {
        let all = BrowseForYou.Kind.allCases
        let next: BrowseForYou.Kind = if let argument, let kind = BrowseForYou.Kind(word: argument) {
            kind
        } else if let current = browse.forYou, let index = all.firstIndex(of: current) {
            all[(index + 1) % all.count]
        } else {
            all[0]
        }
        view = .browse
        browse.configure(config.browse, viewer: github.viewer, trustedAuthors: config.pilot.defaults.trustedAuthors)
        refreshBrowseCheckouts()
        browse.runForYou(next)
        browseOpenedQuery(query: true)
    }

    /// The tab of the repo Browse is on (`browse.tab`, ⇥): Issues & PRs, Worktrees, or How we work. With an argument
    /// (`issues`, `worktrees`, `notes`) it goes there; without, to the next.
    func openBrowseTab(_ argument: String?) {
        let current: BrowseTab = view == .repos ? .worktrees : view == .notes ? .notes
            : view.isAutopilotTab ? .autopilot : .issues
        var next = argument.flatMap { BrowseTab(rawValue: $0) } ?? current.other
        // How we work is kept per repo: without a repo in Browse's scope the cycle goes past it.
        if argument == nil, next == .notes, notesRepo == nil { next = next.other }
        guard view == .browse || view == .repos || view == .notes || view.isAutopilot else { view = .browse; return }
        switch next {
        case .worktrees:
            pickWorktreeScope(browse.scope)
            view = .repos
        case .notes: showNotes(of: nil)
        case .issues: view = .browse
        case .autopilot: performAutopilot(CommandInvocation(name: "view.autopilot"))
        }
    }

    /// The Worktrees tab on `repo`: Browse goes to it (its scope, the rail's pick) and the table narrows to it.
    func showWorktrees(of repo: Repo?) {
        if let repo { browse.go(to: .repo(repo)) } else { browse.go(to: nil) }
        pickWorktreeScope(browse.scope)
        view = .repos
    }

    var browseRows: [BrowseItem] { browse.rows }

    var browseSelected: BrowseItem? {
        let rows = browse.rows
        let index = itemCursor[.browse] ?? 0
        return rows.indices.contains(index) ? rows[index] : nil
    }

    /// The quick filter at the right of the count: only the items with an agent, a session or a goal, and back. The
    /// cursor goes to the top, since the rows it pointed into change.
    func toggleBrowseFilter(_ filter: BrowseWorkFilter) {
        browse.workFilter = browse.shownFilter == filter ? nil : filter
        itemCursor[.browse] = 0
    }

    /// To a session or goal an item was started from, in Sessions or Goals.
    func openBrowseOrigin(session id: String) {
        view = .sessions
        select(sessionID: id)
    }

    func openBrowseOrigin(goal id: String) {
        view = .goals
        goals.point(to: id)
    }

    /// Which items have sessions or goals started from them: rebuilt when sessions or goals change.
    func refreshBrowseOrigins() {
        let refs = sessions.map { BrowseOrigins.SessionRefs(id: $0.id, issues: issues(of: $0), pulls: $0.trackedPRs) }
        let next = BrowseOrigins.build(sessions: refs, goalItems: goals.snapshot.items)
        // Only a difference is assigned: a session's status changing says nothing of which items it links to, and an
        // assignment of an equal value would redraw everything that reads the origins.
        if next != browse.origins { browse.origins = next }
    }

    /// `sessions` changes often (every status, every tick of a running one): the origins are rebuilt once for a burst
    /// of changes, a moment after it.
    func scheduleBrowseOrigins() {
        guard browseOriginsTask == nil else { return }
        browseOriginsTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self else { return }
            browseOriginsTask = nil
            refreshBrowseOrigins()
        }
    }

    /// Whether heed has a checkout of the repo on this Mac (the fake world's Mac has its own).
    func browseIsCloned(_ repo: Repo) -> Bool {
        !RepoPlace.of(repo, in: browseRecords).clones
    }

    var browseRecords: [RepoRecord] { isFixture ? Fixtures.Browse.records : repos }

    /// Browse works inside what is checked out: the orgs of `repos`, as they are now.
    func refreshBrowseCheckouts() {
        browse.inFront = { [weak self] in self?.view.tab == .browse }
        browse.setCheckouts(BrowseCheckouts(records: browseRecords))
    }

    /// Into Browse: the cached list draws at once, GitHub is asked for a fresh one.
    func enteredBrowse() {
        browse.configure(config.browse, viewer: github.viewer, trustedAuthors: config.pilot.defaults.trustedAuthors)
        refreshBrowseCheckouts()
        goals.onSnapshot = { [weak self] in self?.refreshBrowseOrigins() }
        refreshBrowseOrigins()
        browse.refilter()
        if (itemCursor[.browse] ?? 0) >= browse.rows.count { itemCursor[.browse] = 0 }
        browse.landed = { [weak self] in
            guard let self else { return }
            let last = max(browse.rows.count - 1, 0)
            if (itemCursor[.browse] ?? 0) > last { itemCursor[.browse] = last }
            queueAheadBrowseReads()
        }
        browse.holdState = { [weak self] in
            var state = BrowseRefreshPolicy.State()
            self?.browseHolds(into: &state)
            return state
        }
        browse.cursorState = { [weak self] in
            guard let self else { return (nil, 0, []) }
            return (browseSelected?.id, itemCursor[.browse] ?? 0, pickedIDs(.browse))
        }
        browse.adopt = { [weak self] outcome in self?.browseAdopted(outcome) }
        browseAutoRefresh(.viewSwitch)
        browse.startCounts { [weak self] in self?.view == .browse }
        browse.startForYouCounts { [weak self] in self?.view == .browse || self?.view == .repos }
        browseSelectionChanged()
        queueAheadBrowseReads()
    }

    // MARK: Staying current

    /// What holds the list still: an item the reader shows or a run works on, picks, a pushed reader, a sheet.
    func browseHolds(into state: inout BrowseRefreshPolicy.State) {
        state.cursorInReader = view == .browse && browseSelected != nil
            && (browse.layout.showsReaderBeside || browse.reading)
        state.picks = pickedIDs(.browse).count
        state.readerPushed = browse.reading && !browse.layout.showsReaderBeside
        state.runLive = browse.runs.runs.contains { $0.isLive }
        state.overlayOpen = browse.palette != nil || browse.builder != nil || browse.orgBuilder != nil
            || browse.jumpSheet || browse.runs.input != nil
        state.bulkOpen = browse.bulk != nil
    }

    /// Coming back to Browse (the view, the app, the window): asks GitHub quietly for the view you are on when the last
    /// answer is old enough. Never raises a window or takes focus.
    func browseAutoRefresh(_ trigger: BrowseRefreshPolicy.Trigger) {
        var state = browse.refreshState()
        state.trigger = trigger
        state.frontIsBrowse = view == .browse && tutor == nil
        browseHolds(into: &state)
        if BrowseRefreshPolicy.decide(state: state).fetch { browse.fetch(.refresh) }
    }

    /// The app coming forward and the main window regaining key, while Browse is in front.
    func startBrowseActivation() {
        guard !isFixture else { return }
        let center = NotificationCenter.default
        center
            .addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.browseCameBack(.appActive) }
            }
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] note in
            let main = (note.object as? NSWindow)?.identifier == Self.mainWindowID
            MainActor.assumeIsolated { if main { self?.browseCameBack(.windowKey) } }
        }
    }

    private func browseCameBack(_ trigger: BrowseRefreshPolicy.Trigger) {
        guard view == .browse else { return }
        browse.configure(config.browse, viewer: github.viewer, trustedAuthors: config.pilot.defaults.trustedAuthors)
        browseAutoRefresh(trigger)
    }

    /// A held diff became the list: the cursor stays on its item, the picks that still exist stay picked.
    private func browseAdopted(_ outcome: BrowseRefreshApply.Outcome) {
        if (itemCursor[.browse] ?? 0) != outcome.cursor { itemCursor[.browse] = outcome.cursor }
        if !outcome.droppedPicks.isEmpty {
            pick((picked[.browse] ?? []).subtracting(outcome.droppedPicks), in: .browse)
        }
        if let note = outcome.note { say(note) }
    }

    /// The row under the cursor changed: the thread loads once the cursor rests on it.
    func browseSelectionChanged() {
        updateScope()
        guard view == .browse, !isFixture, let item = browseSelected else { return browseThreadLoad.cancel() }
        // One wait at a time: a cursor that moves on cancels the one before, so a row passed over loads nothing.
        browseThreadLoad.run { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, view == .browse, browseSelected?.id == item.id else { return }
            loadConversation(item.repo, item.number, updatedAt: item.updatedAt)
            browseReadOnOpen(item)
            // Reading a thread in For you is looking at it: it is not new until something changes (not by you).
            if browse.forYou != nil { browse.markSeen([item]) }
        }
    }

    func performBrowse(_ command: CommandInvocation) {
        // `:browse.fix` from Sessions would act on what Browse last showed: Browse comes in front first.
        if BrowseViewGuard.needsBrowse(command: command.name, view: view.rawValue) { view = .browse }
        browse.configure(config.browse, viewer: github.viewer, trustedAuthors: config.pilot.defaults.trustedAuthors)
        refreshBrowseCheckouts()
        switch command.name {
        case "view.browse": view = .browse
        case "sessions.repos.open":
            // The rail's All checkouts, on Issues & PRs: what a click on that row does.
            view = .browse
            browse.go(to: nil)
            browseOpenedQuery()
        case "sessions.worktrees.open": showWorktrees(of: nil)
        case "browse.open":
            guard let item = browseSelected else { return }
            // Half and third widths: the reader is pushed over the list, and esc goes back.
            if !browse.layout.showsReaderBeside { browse.reading = true }
            // On an item with a run, ↩ is the card's first button (clone) or the steer line.
            if let run = browse.runs.current(for: item.id) {
                return run.phase == .needsClone ? browseCloneGo() : browseRunSteer()
            }
            loadConversation(item.repo, item.number)
        case "browse.reader.down", "browse.reader.up":
            scrollBrowseReader(down: command.name.hasSuffix("down"), count: command.count ?? 1)
        case "browse.foryou": openForYou(command.arguments.first)
        case "browse.seen.all":
            guard browse.forYou != nil
            else { return say("Done is for the For you lists: \(keyText(for: "browse.foryou"))") }
            let count = browse.rows.count { browse.isUnseen($0) }
            browse.markAllSeen()
            say(count == 0 ? "nothing new" : "\(count) looked at: nothing is new until it changes")
        case "browse.scope": openBrowsePalette()
        case "browse.scope.next": browse.nextScope(by: 1); browseQueryChanged()
        case "browse.scope.prev": browse.nextScope(by: -1); browseQueryChanged()
        case "browse.scope.toggle":
            guard let owner = browseRailOrg
            else { return say("pick an org first: \(keyText(for: "browse.scope", in: "browse"))") }
            browse.toggleExpansion(of: owner)
        case "browse.repos.order":
            let asked = command.arguments.first.flatMap(BrowseRailScopes.Order.init)
            browse.railOrder = asked ?? browse.railOrder.next
            say("repos: \(browse.railOrder.title.lowercased())")
        case "browse.repos.refresh":
            guard !isFixtureWorld else { return say("fixture: no IO, so the counts stay as they are") }
            say("asking GitHub for the repo counts…")
            browse.refreshScopeCounts()
        case "browse.query.next": browse.nextQuery(by: 1); browseQueryChanged()
        case "browse.query.prev": browse.nextQuery(by: -1); browseQueryChanged()
        case "browse.filter.add": openBrowseBuilder()
        case "browse.filter.remove":
            var next = browse.query
            if browse.forYou != nil {
                // The entry itself is not a filter: only what was added on top of it comes off.
                guard let last = next.tokens.lastIndex(where: { !BrowseForYou.isMarker($0) && $0 != .state(.open) })
                else { return say("no filter to remove") }
                next.tokens.remove(at: last)
            } else {
                guard !next.tokens.isEmpty else { return say("no filter to remove") }
                next.tokens.removeLast()
            }
            browse.applyBuilder(next)
            browseQueryChanged()
        case "browse.query.save":
            openBrowseBuilder()
            browse.builder?.startSaving()
        case "browse.query.rename":
            guard let saved = browseRailQuery
            else { return say("run a saved query first: \(keyText(for: "browse.query.next", in: "browse"))") }
            browse.builder = BrowseBuilder(renaming: saved, context: browse.builderContext(wordsOff: browseWordsOff))
        case "browse.query.delete":
            guard let saved = browseRailQuery
            else { return say("run a saved query first: \(keyText(for: "browse.query.next", in: "browse"))") }
            // y or ↩ removes; n, esc and q leave it, as every confirmation does.
            ask(Confirmation(
                title: "Remove “\(saved.name)” from the rail?",
                lines: ["The saved query goes from the rail. Nothing on GitHub changes."],
                accept: "Remove"
            ) { [weak self] in
                self?.browse.removeQuery(saved.id)
                self?.say("removed “\(saved.name)” from the rail")
            })
        case "browse.query.up", "browse.query.down":
            guard let saved = browseRailQuery
            else { return say("run a saved query first: \(keyText(for: "browse.query.next", in: "browse"))") }
            browse.moveQuery(saved.id, by: command.name == "browse.query.up" ? -1 : 1)
        case "browse.view.new":
            guard let owner = browse.scope?.owner
            else { return say("pick an org first: \(keyText(for: "browse.scope", in: "browse"))") }
            browse.openOrgBuilder(owner: owner)
        case "browse.older":
            browse.toggleOlder()
            browseQueryChanged()
            say(browse.query.showOlder ? "showing older items" : "back to the last \(browse.cap)")
        case "browse.refresh":
            // A banner waits with new, gone and reordered rows: apply it, no new question to GitHub.
            if browse.pending != nil { browse.applyPending() } else if isFixtureWorld {
                say("fixture: no IO, so there is nothing to ask GitHub")
            } else { browse.fetch() }
        case "browse.copy.link": browseCopy(link: true)
        case "browse.copy.ref": browseCopy(link: false)
        case "browse.query.count": browseRefreshCount()
        case "browse.org.open": browseOpenOrgOnGitHub()
        case "browse.scope.own": browseGoToOwnRepos()
        case "browse.read": browseReadNow()
        case "browse.fix": browseVerb(.fix)
        case "browse.implement": browseVerb(.implement)
        case "browse.chat": browseVerb(.chat)
        case "browse.review": browseVerb(.review)
        case "browse.agents": toggleBrowseFilter(.agent)
        case "browse.from.sessions": toggleBrowseFilter(.session)
        case "browse.from.goals": toggleBrowseFilter(.goal)
        case "browse.tell": browseTellRun()
        case "browse.run.close": browseEscape()
        case "browse.run.keep": keepBrowseRun()
        case "browse.run.steer": browseRunSteer()
        case "browse.run.review.post": postBrowseReview()
        case "browse.run.review.edit": editBrowseReview()
        case "browse.run.review.discard": discardBrowseReview()
        case "browse.clone.go": browseCloneGo()
        case "browse.clone.only": browseCloneOnly()
        case "browse.clone.folder": browseCloneFolder()
        case "browse.sort":
            browse.cycleSort()
            itemCursor[.browse] = 0
            say("sorted by \(browse.sort.rawValue)")
        default: performBrowseBulk(command)
        }
    }

    /// ctrl-e and ctrl-y: the reader scrolls. At the half and third widths the reader is only on screen once it is
    /// open.
    private func scrollBrowseReader(down: Bool, count: Int) {
        guard browseSelected != nil else { return }
        guard browse.layout.showsReaderBeside || browse.reading
        else { return say("the reader is not open: \(keyText(for: "browse.open", in: "browse")) opens it") }
        browse.readerScroll = ReaderScrollRequest(
            seq: browse.readerScroll.seq + 1, direction: down ? 1 : -1, count: count
        )
    }

    // MARK: The status bar's line

    /// What the hint line says in Browse while the keys mean something else than the list's: nil is the ordinary list.
    var browseHints: String? {
        guard view == .browse else { return nil }
        if browse.jumpSheet { return BrowseHints.jumpSheet }
        var state = BrowseHints.State(
            picks: pickedIDs(.browse).count, pushedReader: browse.reading && !browse.layout.showsReaderBeside
        )
        if let item = browseSelected, let run = browse.runs.current(for: item.id) {
            state.run = switch run.phase {
            case .needsClone: .needsClone
            case .done where run.draft != nil: .reviewDraft
            case .cloning, .preparing, .working: .busy
            default: run.draft != nil ? .reviewDraft : .waiting
            }
        }
        return BrowseHints.line(state) { command in
            command.hasPrefix("browse.bulk.") ? keyText(for: command, in: "browsebulk") : keyText(
                for: command,
                in: "browse"
            )
        }
    }

    // MARK: The jump sheet (third width)

    /// What the sheet lists, in the order it draws: the rail's scopes, then the saved queries (the rail's order).
    private var browseJumpRowCount: Int { browse.queries.count + browse.railScopes.rows.count }

    /// The sheet opens with the keys on the row that is on now: the active query, else the scope.
    func openBrowseJumpSheet() {
        let queries = browse.queries
        let rows = browse.railScopes.rows
        let active = queries.firstIndex { $0.id == browse.activeQuery }.map { rows.count + $0 }
            ?? rows.firstIndex { $0.scope == browse.scope }
        browse.jumpCursor = BrowseJumpKeys.start(active: active)
        browse.jumpSheet = true
    }

    /// A row of the sheet chosen, by key or click: the sheet closes, the query runs or the scope opens.
    func chooseBrowseJump(_ index: Int) {
        browse.jumpSheet = false
        let queries = browse.queries
        let rows = browse.railScopes.rows
        if rows.indices.contains(index) {
            // An org still opens or closes as in the rail.
            if case let .org(org) = rows[index].scope { browse.clickOrg(org) } else { browse.go(to: rows[index].scope) }
            return browseOpenedQuery()
        }
        guard queries.indices.contains(index - rows.count) else { return }
        browse.run(queries[index - rows.count])
        browseOpenedQuery(query: true)
    }

    /// A key while the sheet is up: j k and the arrows move, ↩ goes there, ⎋ and q close, `/` types to find.
    func answerBrowseJumpSheet(_ stroke: KeyStroke) {
        var cursor = browse.jumpCursor
        let action = BrowseJumpKeys.handle(stroke, cursor: &cursor, count: browseJumpRowCount)
        browse.jumpCursor = cursor
        switch action {
        case .none: break
        case .close: browse.jumpSheet = false
        case let .choose(index): chooseBrowseJump(index)
        case .search:
            browse.jumpSheet = false
            openBrowsePalette()
        }
    }

    /// ⎋ in Browse, from the inside out (`BrowseEscape`): help or a reader on top, a bulk step, a pushed reader, the
    /// picks, the jump sheet, then the run on the item.
    private func browseEscape() {
        var state = BrowseEscape.State()
        state.overlay = overlay != nil
        state.reader = reader != nil || issueReader != nil
        state.bulk = browse.bulk != nil
        state.pushedReader = browse.reading && !browse.layout.showsReaderBeside
        state.picks = !pickedIDs(.browse).isEmpty
        state.jumpSheet = browse.jumpSheet
        switch BrowseEscape.next(state: state) {
        case .closeTopmost: closeTopmost()
        case .cancelBulk: browse.bulk = nil
        case .backFromReader: browse.reading = false
        case .clearPicks: clearPicks()
        case .closeJumpSheet: browse.jumpSheet = false
        case .closeRun: closeBrowseRun()
        }
    }

    private func browseQueryChanged() {
        if view == .repos { pickWorktreeScope(browse.scope) }
        browse.reading = false
        itemCursor[.browse] = 0
        browseSelectionChanged()
        queueAheadBrowseReads()
    }

    // MARK: Quick jump (⌘K)

    /// The saved queries as the jump lists them: newest used first, each with its count.
    private var paletteQueries: [BrowsePalette.QueryRow] {
        BrowsePalette.byRecency(browse.queries, used: browse.queryUsed).map {
            .init(query: $0, count: browse.count(of: $0))
        }
    }

    func openBrowsePalette() {
        if view != .browse { view = .browse }
        if isFixture || tutor != nil {
            let data = Fixtures.Browse.self
            browse.palette = BrowsePalette(
                orgs: data.orgs, listings: data.listings, records: data.records, openCounts: data.openCounts,
                threshold: config.browse.manyRepos, queries: paletteQueries
            )
            return
        }
        // The list cache is a file: read off the main actor, and folded into the palette when it is there.
        if let cache = repoListCache { fillBrowsePalette(from: cache) } else {
            fillBrowsePalette(from: RepoListCache(), ask: false)
            Task { [weak self] in
                let loaded = await Task.detached { RepoListCache.load() }.value
                guard let self else { return }
                if repoListCache == nil { repoListCache = loaded }
                guard browse.palette != nil, let cache = repoListCache else { return }
                fillBrowsePalette(from: cache)
            }
        }
    }

    /// The palette from what is known now (the checked-out orgs, the cache of gh's lists); gh is asked for the rest.
    private func fillBrowsePalette(from cache: RepoListCache, ask: Bool = true) {
        let listed = AddRepoForm.orgs(records: repos, listed: cache.orgs, viewer: github.viewer)
        let checkouts = browse.checkouts
        // Every checked-out org is listed, with or without a GitHub list; the others only as typed text matches.
        let names = checkouts.orgNames + listed.filter { !checkouts.contains(org: $0) }
        var orgs = names.map { name in
            BrowsePalette.Org(
                name: name,
                repoCount: browse.repoCounts[name.lowercased()] ?? cache.lists[name]?.listings.count,
                checkedOut: checkouts.contains(org: name), ownRepos: checkouts.org(name)?.repos.count ?? 0,
                hostReason: checkouts.excludedReason(owner: name)
            )
        }
        if let viewer = github.viewer {
            orgs.insert(
                .init(
                    name: viewer, repoCount: browse.repoCounts[viewer.lowercased()] ?? cache.lists[""]?.listings.count,
                    personal: true, checkedOut: checkouts.contains(org: viewer),
                    ownRepos: checkouts.org(viewer)?.repos.count ?? 0
                ), at: 0
            )
        }
        if var palette = browse.palette {
            // Opened already (the cache arrived late): its typing and cursor stay, its lists are filled.
            for org in orgs {
                palette.addOrg(org)
            }
            palette.addListings(cache.lists.values.flatMap(\.listings))
            browse.palette = palette
        } else {
            browse.palette = BrowsePalette(
                orgs: orgs, listings: cache.lists.values.flatMap(\.listings), records: repos,
                threshold: config.browse.manyRepos, queries: paletteQueries
            )
        }
        guard ask else { return }
        // Only the counts nothing knows yet are asked of GitHub, a few at a time.
        for org in orgs where org.repoCount == nil {
            browse.learnRepoCount(of: org.name)
        }
        refreshPaletteLists(owners: orgs.map(\.name))
    }

    /// Asks gh for the lists the palette lacks, each off the main actor and a few at a time, and for the orgs you
    /// belong to. What gh could not give is said in the palette, not left looking like an org with no repos.
    private func refreshPaletteLists(owners: [String]) {
        guard !paletteListsLoading else { return }
        paletteListsLoading = true
        Task { [weak self] in
            defer { self?.paletteListsLoading = false }
            let known = owners
            var orgs: [String] = []
            switch await GitHub.orgsChecked(caller: "browse.scope") {
            case let .success(found):
                orgs = found
                self?.browse.palette?.recovered(owner: nil)
            case let .failure(failure):
                self?.browse.palette?.failed(owner: nil, reason: failure.description)
            }
            guard let self else { return }
            for org in orgs where !known.contains(org) {
                browse.palette?.addOrg(.init(
                    name: org, checkedOut: browse.checkouts.contains(org: org),
                    hostReason: browse.checkouts.excludedReason(owner: org)
                ))
                browse.learnRepoCount(of: org)
            }
            let stale = (known + orgs.filter { !known.contains($0) }).filter {
                repoListCache?.isStale($0, now: Date()) ?? true
            }
            let gate = browse.loadGate
            await withTaskGroup(of: (String, Result<[RepoListing], GitHub.Failure>)?.self) { group in
                for owner in stale {
                    group.addTask {
                        await gate.run(key: "list:" + owner.lowercased()) {
                            await (owner, GitHub.listRepos(owner: owner, caller: "browse.scope"))
                        }
                    }
                }
                for await answer in group {
                    guard let (owner, result) = answer else { continue }
                    switch result {
                    case let .success(listings):
                        repoListCache?.lists[owner] = .init(at: Date(), listings: listings)
                        browse.palette?.addListings(listings)
                        browse.palette?.recovered(owner: owner)
                    case let .failure(failure):
                        browse.palette?.failed(owner: owner, reason: failure.description)
                    }
                }
            }
            let cache = repoListCache
            Task.detached { cache?.save() }
        }
    }

    func answerBrowsePalette(_ stroke: KeyStroke) {
        guard var palette = browse.palette else { return }
        if stroke == KeyStroke("v", .command), let text = NSPasteboard.general.string(forType: .string) {
            for character in text.prefix(80)
                where character != "\n"
            {
                _ = palette.handle(KeyStroke(String(character)))
            }
            browse.palette = palette
            return
        }
        let action = palette.handle(stroke)
        browse.palette = palette
        switch action {
        case .none, .changed: break
        case .cancel: browse.palette = nil
        case let .choose(scope):
            browse.palette = nil
            browse.go(to: scope)
            browseQueryChanged()
        case let .createOrgView(org):
            browse.palette = nil
            browse.openOrgBuilder(owner: org)
        case let .run(saved):
            browse.palette = nil
            browse.run(saved)
            if view == .repos { view = .browse }
            browseQueryChanged()
        case let .searchGitHub(words):
            // ⌘K is the one dialog for "get me to X or find Y": the words go to the add-filter card as typed there.
            browse.palette = nil
            openBrowseBuilder()
            guard var builder = browse.builder else { return }
            let action = builder.askWords(words)
            browse.builder = builder
            if case let .read(sentence) = action { readBrowseWords(sentence) }
            if case let .apply(query) = action {
                browse.builder = nil
                browse.applyBuilder(query)
                browseQueryChanged()
            }
        }
    }

    // MARK: The add-filter popover (/)

    /// Why words cannot go to the model, or nil when they can: `[llm] enabled`, and never in the fake world's real
    /// call (it answers from a fixture).
    var browseWordsOff: String? {
        config.llm.enabled ? nil : "heed's model calls are off ([llm] enabled = false), so words search as text"
    }

    func openBrowseBuilder() {
        if view != .browse { view = .browse }
        browse.configure(config.browse, viewer: github.viewer, trustedAuthors: config.pilot.defaults.trustedAuthors)
        browse.openBuilder(wordsOff: browseWordsOff)
    }

    func answerBrowseBuilder(_ stroke: KeyStroke) {
        guard var builder = browse.builder else { return }
        if stroke == KeyStroke("v", .command), let text = NSPasteboard.general.string(forType: .string) {
            for character in (text.split(separator: "\n").first ?? "").prefix(600) {
                _ = builder.handle(KeyStroke(character == " " ? "Space" : String(character)))
            }
            browse.builder = builder
            return
        }
        let action = builder.handle(stroke)
        browse.builder = builder
        switch action {
        case .none, .changed: break
        case .close: browse.builder = nil
        case let .apply(query):
            if builder.stage == .fields, builder.input.isEmpty, stroke == KeyStroke("BS") {
                browse.builder?.base = query // stays open: it only removed a token
                browse.query = query
                browse.activeQuery = nil
                browse.refilter()
                browse.changed()
            } else {
                browse.builder = nil
                browse.applyBuilder(query)
            }
            browseQueryChanged()
        case let .read(words): readBrowseWords(words)
        case let .copy(text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            say("copied the GitHub query")
        case let .keep(keep):
            browse.builder = nil
            browse.keep(keep)
            say("kept “\(keep.name)” in the rail")
        }
    }

    /// Words to tokens: the cheap model reads the sentence, the pure parser turns its JSON into typed tokens. In the
    /// fake world the answer is a fixture. A failure, or the model being off, is said on the card.
    private func readBrowseWords(_ words: String) {
        if isFixture || tutor != nil {
            browse.builder?.setReading(.ready(Fixtures.Browse.understood))
            return
        }
        let summarizer = summarizer
        let viewer = github.viewer
        Task { [weak self] in
            do {
                let answer = try await summarizer.summarize(
                    kind: .browseWords, inputs: BrowseWords.inputs(words), caller: BrowseWords.caller,
                    priority: .interactive
                )
                guard let self, browse.builder?.sentence == words else { return }
                browse.builder?.setReading(.ready(BrowseWords.understand(answer, viewer: viewer)))
            } catch {
                guard let self, browse.builder?.sentence == words else { return }
                browse.builder?.setReading(.failed("\(error)"))
            }
        }
    }

    // MARK: Org view builder

    func answerBrowseOrgBuilder(_ stroke: KeyStroke) {
        guard var builder = browse.orgBuilder else { return }
        let action = builder.handle(stroke)
        browse.orgBuilder = builder
        switch action {
        case .none, .changed: break
        case .close: browse.orgBuilder = nil
        case let .create(view):
            browse.create(view)
            browseQueryChanged()
            say("kept “\(view.name)” as a scope: \(view.qualifier)")
        }
    }
}
