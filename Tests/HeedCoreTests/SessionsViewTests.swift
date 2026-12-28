import Foundation
@testable import HeedCore
import Testing

/// The sidebar's View menu: grouping by status, repo or nothing; sorting; and how long you have been away.
struct SessionsViewTests {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    private func session(
        _ id: String, _ state: AgentState = .working, repo: String? = "docs", touched minutesAgo: Double? = nil,
        started startedAgo: Double = 600, pinned: Bool = false, parked: Bool = false
    ) -> Session {
        var result = Session(
            id: id, title: id, repos: repo.map { [Repo(org: "acme", name: $0)] } ?? [], branch: id, agent: "claude",
            state: ObservedState(state), pinned: pinned, parked: parked,
            lastActivity: base.addingTimeInterval(-startedAgo * 60),
            createdAt: base.addingTimeInterval(-startedAgo * 60)
        )
        result.lastTouched = minutesAgo.map { base.addingTimeInterval(-$0 * 60) }
        return result
    }

    @Test func touchedFallsBackToWhenItStarted() {
        let never = session("a", started: 30)
        #expect(never.touched == never.createdAt)
        let touched = session("b", touched: 5)
        #expect(touched.touched == base.addingTimeInterval(-300))
    }

    @Test func youRecentFirstAndIdleLongestSortByYourTouchNotTheAgents() {
        var busy = session("busy", touched: 120)
        busy.lastActivity = base // the agent is busy right now; you are not
        let sessions = [busy, session("now", touched: 1), session("never", started: 300)]
        let recent = SessionList(sessions, view: SessionsView(sort: .touched))
        #expect(recent.ordered.map(\.id) == ["now", "busy", "never"])
        let idle = SessionList(sessions, view: SessionsView(sort: .idle))
        #expect(idle.ordered.map(\.id) == ["never", "busy", "now"])
        let started = SessionList(sessions, view: SessionsView(sort: .started))
        #expect(started.ordered.map(\.id) == ["never", "busy", "now"])
    }

    @Test func groupingByStatusIsTheSidebarAsItWas() {
        let sessions = [session("park", .done), session("work"), session("ask", .asking)]
        let list = SessionList(sessions)
        #expect(list.sections.map(\.group) == [.needsYou, .working, .parked])
        #expect(list.view == .standard)
    }

    @Test func groupingByRepoHoistsNothing() throws {
        let sessions = [
            session("docs-1", touched: 10), session("graph-1", repo: "graph", touched: 1),
            session("pin", repo: "graph", pinned: true), session("ask", .asking, repo: "docs"),
            session("docs-parked", .done, touched: 0), session("chat", repo: nil, touched: 0),
        ]
        let list = SessionList(sessions, view: SessionsView(grouping: .repo, sort: .touched))
        // No Pinned and no Needs you group: only a repo's own groups, and Chats, which is a repo of none.
        #expect(!list.sections.contains { $0.group == .pinned || $0.group == .needsYou })
        #expect(Set(list.sections.map(\.id)) == ["repo:acme/graph", "repo:acme/docs", "status:Chats"])
        let docs = try #require(list.sections.first { $0.id == "repo:acme/docs" })
        let graph = try #require(list.sections.first { $0.id == "repo:acme/graph" })
        // Each stays in its repo, in the sort's order, the asking one where it was; parked after the live work.
        #expect(Set(docs.sessions.map(\.id)) == ["docs-1", "ask", "docs-parked"])
        #expect(docs.sessions.last?.id == "docs-parked")
        #expect(Set(graph.sessions.map(\.id)) == ["graph-1", "pin"])
        // The header says it instead: its lit count, the pinned one counting for nothing.
        #expect(docs.needing == 1)
        #expect(graph.needing == 0)
        // The session's own state is still known, for its lit row and its pin glyph.
        #expect(list.group(of: "ask") == .needsYou)
        #expect(list.group(of: "pin") == .pinned)
        #expect(list.ordered.count == sessions.count)
    }

    @Test func aWaitingSessionKeepsItsPlaceInItsRepoWhateverTheSort() {
        let sessions = [
            session("a", repo: "graph", touched: 5),
            session("b", .asking, repo: "graph", touched: 9),
            session("c", repo: "graph", touched: 1),
        ]
        for sort in [SessionsView.Sort.touched, .idle, .started, .name, .attention] {
            let withAsk = SessionList(sessions, view: SessionsView(grouping: .repo, sort: sort))
            let quiet = SessionList(
                sessions.map { var copy = $0; copy.state.state = .working; return copy },
                view: SessionsView(grouping: .repo, sort: sort)
            )
            // Asking changes nothing about the order: the signal is the row's, not a move.
            #expect(withAsk.ordered.map(\.id) == quiet.ordered.map(\.id), "\(sort)")
            #expect(withAsk.sections.count == 1)
        }
    }

    @Test func aFoldedRepoStillCountsWhatNeedsYou() {
        let sessions = [
            session("ask", .asking, repo: "docs"),
            session("block", .blocked, repo: "docs"),
            session("quiet", repo: "docs"),
        ]
        let list = SessionList(sessions, view: SessionsView(grouping: .repo), folded: ["repo:acme/docs"])
        let docs = list.sections[0]
        #expect(docs.collapsed && docs.needing == 2)
        #expect(list.foldedNeedingYou != nil)
    }

    @Test func groupedByRepoTheGroupsAndTheirSessionsAreOrderedByWhatYouUsedLast() {
        let sessions = [
            session("a-old", repo: "alpha", touched: 500),
            session("b-new", repo: "bravo", touched: 5),
            session("a-new", repo: "alpha", touched: 60),
            session("c-mid", repo: "charlie", touched: 30),
            session("b-old", repo: "bravo", touched: 300),
        ]
        // Whatever the sort says, the groups are recent first and so are the sessions in each.
        for sort in SessionsView.Sort.allCases where sort != .name && sort != .started {
            let list = SessionList(sessions, view: SessionsView(grouping: .repo, sort: sort))
            #expect(list.sections.map(\.id) == ["repo:acme/bravo", "repo:acme/charlie", "repo:acme/alpha"], "\(sort)")
            #expect(list.sections[0].sessions.map(\.id) == ["b-new", "b-old"], "\(sort)")
            #expect(list.sections[2].sessions.map(\.id) == ["a-new", "a-old"], "\(sort)")
        }
    }

    @Test func nameOrdersTheRepoGroupsAndReverseTurnsThemRound() {
        let sessions = [
            session("c", repo: "charlie", touched: 1),
            session("a", repo: "Alpha", touched: 90),
            session("b1", repo: "bravo", touched: 5),
            session("b2", repo: "bravo", touched: 50),
        ]
        let byName = SessionList(sessions, view: SessionsView(grouping: .repo, sort: .name))
        #expect(byName.sections.map(\.id) == ["repo:acme/Alpha", "repo:acme/bravo", "repo:acme/charlie"])
        // The sessions in a group stay recent first, not by title.
        #expect(byName.sections[1].sessions.map(\.id) == ["b1", "b2"])
        let reversed = SessionList(sessions, view: SessionsView(grouping: .repo, sort: .name, reverse: true))
        #expect(reversed.sections.map(\.id) == ["repo:acme/charlie", "repo:acme/bravo", "repo:acme/Alpha"])
        #expect(reversed.sections[1].sessions.map(\.id) == ["b1", "b2"])
        // Recent is charlie, bravo, Alpha; reversed it is the other way round.
        let recent = SessionList(sessions, view: SessionsView(grouping: .repo))
        #expect(recent.sections.map(\.id) == ["repo:acme/charlie", "repo:acme/bravo", "repo:acme/Alpha"])
        let recentReversed = SessionList(sessions, view: SessionsView(grouping: .repo, reverse: true))
        #expect(recentReversed.sections.map(\.id) == ["repo:acme/Alpha", "repo:acme/bravo", "repo:acme/charlie"])
    }

    @Test func theSortButtonOffersRecentAndNameWhenGroupedByRepo() {
        let byRepo = SessionsView(grouping: .repo)
        #expect(SessionsView.Control.sort.choices(byRepo).map(\.title) == ["Recent", "Name", "Created"])
        #expect(SessionsView.Control.sort.choices(byRepo).map(\.checked) == [true, false, false])
        #expect(SessionsView.Control.sort.value(byRepo) == "Recent")
        #expect(!SessionsView.Control.sort.isChanged(byRepo))
        let byName = SessionsView(grouping: .repo, sort: .name)
        #expect(SessionsView.Control.sort.value(byName) == "Name")
        #expect(SessionsView.Control.sort.isChanged(byName))
        #expect(SessionsView.Control.sort.choice(2, in: byRepo)?.argument == "name")
        #expect(SessionsView.Control.sort.choice(1, in: byName)?.argument == "attention")
        // Another grouping keeps the sort's own choices.
        #expect(SessionsView.Control.sort.choices(SessionsView(grouping: .none)).map(\.title)
            == ["Idle", "Created", "Name", "Auto"])
    }

    @Test func aSectionCountsHowManyOfTheWaitingOnesAreBlocked() {
        let sessions = [
            session("ask", .asking, repo: "docs"), session("block", .blocked, repo: "docs"),
            session("only-ask", .asking, repo: "graph"),
        ]
        let list = SessionList(sessions, view: SessionsView(grouping: .repo))
        let docs = list.sections.first { $0.id == "repo:acme/docs" }
        let graph = list.sections.first { $0.id == "repo:acme/graph" }
        #expect(docs?.needing == 2 && docs?.blocked == 1)
        #expect(graph?.needing == 1 && graph?.blocked == 0)
    }

    @Test func groupingByGoalHoistsNothingEither() {
        let sessions = [session("a"), session("b", .asking), session("c", pinned: true)]
        let list = SessionList(sessions, view: SessionsView(grouping: .goal), goal: { _ in "ship" })
        #expect(list.sections.map(\.id) == ["goal:ship"])
        #expect(list.sections[0].needing == 1)
    }

    @Test func aStoredCampaignGroupingReadsAsStatus() throws {
        let stored = Data(#"{"grouping":"campaign","sort":"idle","rows":"one"}"#.utf8)
        let view = try JSONDecoder().decode(SessionsView.self, from: stored)
        #expect(view == SessionsView(grouping: .status, sort: .idle, rows: .dense))
        #expect(SessionsView.Grouping.allCases.map(\.rawValue) == ["status", "repo", "goal", "none"])
        let repo = try JSONDecoder().decode(
            SessionsView.self,
            from: JSONEncoder().encode(SessionsView(grouping: .repo))
        )
        #expect(repo.grouping == .repo)
        #expect(SessionsView.Grouping(rawValue: "campaign") == nil)
    }

    @Test func aSessionAlwaysHasARepoToShow() {
        let docs = Repo(org: "acme", name: "docs")
        let graph = Repo(org: "acme", name: "graph")
        // Its own repo first.
        #expect(session("a").placeRepo == docs)
        // No repo record: the repo of a PR it tracks.
        var tracked = session("b", repo: nil)
        tracked.trackedPRs = [PullRef(repo: graph, number: 4)]
        #expect(tracked.placeRepo == graph)
        // Neither: its worktree's folder, as a repo heed has no record of.
        var worktree = session("c", repo: nil)
        worktree.worktreePaths = ["/wt/docs/fix-anchors"]
        #expect(worktree.placeRepo == Repo(org: "local", name: "fix-anchors"))
        // Nothing but a branch.
        #expect(session("d", repo: nil).placeRepo == Repo(org: "local", name: "d"))
        // A chat shows its folder instead.
        var chat = session("e", repo: nil)
        chat.workspace = .chat(ChatFolder(.scratch, path: "/tmp/x"))
        #expect(chat.placeRepo == nil)
    }

    @Test func groupingByRepoUsesTheBestRepoNotChats() {
        var viaPR = session("via-pr", repo: nil, touched: 1)
        viaPR.trackedPRs = [PullRef(repo: Repo(org: "acme", name: "graph"), number: 4)]
        let list = SessionList([session("a", touched: 2), viaPR], view: SessionsView(grouping: .repo, sort: .touched))
        #expect(list.sections.map(\.id) == ["repo:acme/graph", "repo:acme/docs"])
    }

    @Test func noGroupingIsOneListInTheSortsOrder() {
        let sessions = [session("a"), session("b", .asking), session("c", repo: "graph", pinned: true)]
        let list = SessionList(sessions, view: SessionsView(grouping: .none))
        #expect(list.sections.map(\.id) == ["all"])
        #expect(list.sections[0].sessions.map(\.id) == ["a", "b", "c"])
    }

    @Test func onlyGroupingByStatusHasPinnedAndNeedsYouGroups() {
        let sessions = [session("a"), session("b", .asking), session("c", pinned: true)]
        let status = SessionList(sessions)
        #expect(status.sections.map(\.group) == [.pinned, .needsYou, .working])
        for grouping in [SessionsView.Grouping.repo, .goal, .none] {
            let list = SessionList(sessions, view: SessionsView(grouping: grouping))
            #expect(!list.sections.contains { $0.group == .pinned || $0.group == .needsYou }, "\(grouping)")
        }
    }

    @Test func theCampaignOfAPieceOfWorkIsTheNearestCampaignAboveIt() {
        var campaign = MindNode(id: "camp", parent: "area", kind: .campaign, title: "Redirects", createdAt: base)
        campaign.stage = .building
        let tree = MindmapTree([
            MindNode(id: "area", kind: .area, title: "Docs", createdAt: base), campaign,
            MindNode(id: "group", parent: "camp", kind: .group, title: "Mine", createdAt: base),
            MindNode(id: "work:s1", parent: "group", kind: .work, title: "w", createdAt: base),
            MindNode(id: "work:s2", kind: .work, title: "w", createdAt: base),
        ])
        #expect(SessionCampaign.of(entry: "s1", in: tree) == SessionCampaign(
            id: "camp", title: "Docs › Redirects", stage: .building
        ))
        #expect(SessionCampaign.of(entry: "s2", in: tree) == nil)
        #expect(SessionCampaign.of(entry: "none", in: tree) == nil)
    }

    @Test func idleAgeIsQuietUnderAQuarterHour() {
        func text(_ minutes: Double) -> String? {
            SessionsView.idleText(since: base.addingTimeInterval(-minutes * 60), now: base)
        }
        #expect(text(14) == nil)
        #expect(text(48) == "48m")
        #expect(text(185) == "3h")
        #expect(text(60 * 24 * 2) == "2d")
        #expect(text(60 * 24 * 35) == "5w")
    }

    @Test func choicesStepAndTheLabelSaysThem() {
        #expect(SessionsView.next(SessionsView.Grouping.none) == .status)
        #expect(SessionsView.next(SessionsView.Sort.attention) == .touched)
        #expect(SessionsView.standard.label == "status")
        #expect(SessionsView(grouping: .goal, sort: .idle).label == "goal · idle")
        // Grouped by repo the sort only orders the groups: recent is the plain `repo`, name says so.
        #expect(SessionsView(grouping: .repo, sort: .idle).label == "repo")
        #expect(SessionsView(grouping: .repo, sort: .name).label == "repo · name")
    }

    @Test func lastTouchedSurvivesTheStore() throws {
        let original = session("a", touched: 3)
        let read = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(original))
        #expect(read.lastTouched == original.lastTouched)
    }
}

/// The three buttons under the sessions filter: Group, Sort and View.
struct SessionsControlTests {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    private func session(_ id: String, title: String? = nil, repo: String = "docs", started: Double = 600) -> Session {
        Session(
            id: id, title: title ?? id, repos: [Repo(org: "acme", name: repo)], branch: id, agent: "claude",
            state: ObservedState(.working), lastActivity: base.addingTimeInterval(-started * 60),
            createdAt: base.addingTimeInterval(-started * 60)
        )
    }

    @Test func eachButtonListsItsChoicesAndChecksTheCurrentOne() {
        let view = SessionsView(grouping: .goal, sort: .name, rows: .dense)
        #expect(SessionsView.Control.group.choices(view).map(\.title) == ["Status", "Repo", "Goal", "None"])
        #expect(SessionsView.Control.group.choices(view).map(\.checked) == [false, false, true, false])
        #expect(SessionsView.Control.sort.choices(view).map(\.title) == ["Idle", "Created", "Name", "Auto"])
        #expect(SessionsView.Control.sort.choices(view).map(\.checked) == [false, false, true, false])
        #expect(SessionsView.Control.view.choices(view).map(\.title) == ["Quiet", "Dense"])
        #expect(SessionsView.Control.view.choices(view).map(\.checked) == [false, true])
    }

    @Test func aNumberPicksTheChoiceInThatPlace() {
        let view = SessionsView.standard
        #expect(SessionsView.Control.group.choice(2, in: view)?.argument == "repo")
        #expect(SessionsView.Control.sort.choice(3, in: view)?.argument == "name")
        #expect(SessionsView.Control.view.choice(2, in: view)?.argument == "dense")
        #expect(SessionsView.Control.view.choice(3, in: view) == nil)
        #expect(SessionsView.Control.group.choice(0, in: view) == nil)
    }

    @Test func aButtonHasADotOnlyWhileItsValueIsNotTheDefault() {
        let standard = SessionsView.standard
        #expect(SessionsView.Control.allCases.allSatisfy { !$0.isChanged(standard) })
        #expect(SessionsView.Control.group.isChanged(SessionsView(grouping: .repo)))
        #expect(SessionsView.Control.sort.isChanged(SessionsView(sort: .idle)))
        #expect(SessionsView.Control.sort.isChanged(SessionsView(reverse: true)))
        #expect(SessionsView.Control.view.isChanged(SessionsView(rows: .dense)))
        #expect(!SessionsView.Control.group.isChanged(SessionsView(sort: .idle, rows: .dense)))
    }

    @Test func eachCellShowsItsCurrentValueAndTheFilterCellACountOnlyWhenFiltered() {
        let view = SessionsView(grouping: .goal, sort: .idle, rows: .dense)
        #expect(SessionsView.Control.group.value(view) == "Goal")
        #expect(SessionsView.Control.sort.value(view) == "Idle")
        #expect(SessionsView.Control.group.value(.standard) == "Status")
        #expect(SessionsView.Control.sort.value(.standard) == "Auto")
        #expect(SessionsView.filterValue(active: 0) == "All")
        #expect(SessionsView.filterValue(active: 1) == "1 filter")
        #expect(SessionsView.filterValue(active: 3) == "3 filters")
        #expect(SessionsView.filterCount(tokens: 2, hasText: true) == 3)
        #expect(SessionsView.filterCount(tokens: 0, hasText: false) == 0)
    }

    @Test func noTwoCellsOfTheBarEverShowTheSameWord() {
        for grouping in SessionsView.Grouping.allCases {
            for sort in SessionsView.Sort.allCases {
                let view = SessionsView(grouping: grouping, sort: sort)
                #expect(
                    SessionsView.Control.group.value(view) != SessionsView.Control.sort.value(view),
                    "Group and Sort both say \(SessionsView.Control.sort.value(view))"
                )
            }
        }
    }

    @Test func viewIsTheOneToggleCellWithTwoValues() {
        #expect(SessionsView.Control.view.toggles)
        #expect(!SessionsView.Control.group.toggles && !SessionsView.Control.sort.toggles)
        #expect(SessionsView.Rows.quiet.other == .dense)
        #expect(SessionsView.Rows.dense.other == .quiet)
        #expect(SessionsView.Rows.allCases.count == 2)
        #expect(SessionsView.standard.rowsHover(key: "zR") == "Quiet rows. Click for dense (zR)")
        #expect(SessionsView(rows: .dense).rowsHover(key: "zR") == "Dense rows. Click for quiet (zR)")
    }

    @Test func hoverNamesTheCurrentValue() {
        #expect(SessionsView.Control.group.hover(SessionsView(grouping: .repo)) == "Group: repo")
        #expect(SessionsView.Control.sort
            .hover(SessionsView(sort: .started, reverse: true)) == "Sort: created, reversed")
        #expect(SessionsView.Control.view.hover(.standard) == "View: quiet")
    }

    @Test func wordsTypedInTheCommandLineNameAChoiceHoweverItIsSpelled() {
        #expect(SessionsView.Sort.named("Status") == .attention)
        #expect(SessionsView.Sort.named("auto") == .attention)
        #expect(SessionsView.Sort.named("attention") == .attention)
        #expect(SessionsView.Sort.named("newest") == .started)
        #expect(SessionsView.Sort.named("created") == .started)
        #expect(SessionsView.Sort.named("started") == .started)
        #expect(SessionsView.Sort.named("name") == .name)
        #expect(SessionsView.Sort.named("nonsense") == nil)
        #expect(SessionsView.Grouping.named("GOAL") == .goal)
        #expect(SessionsView.Rows.named("one") == .dense)
        #expect(SessionsView.Rows.named("quiet") == .quiet)
    }

    @Test func groupAndSortCompleteInTheCommandLine() {
        let context = CompletionContext()
        let group = CommandCompletions.candidates("sessions.group r", context)
        #expect(group.map(\.label) == ["repo"])
        let sort = CommandCompletions.candidates("sessions.sort n", context).map(\.label)
        #expect(sort.contains("name"))
        #expect(CommandCompletions.candidates("sessions.sort c", context).map(\.label) == ["created"])
        #expect(CommandCompletions.candidates("sessions.rows d", context).map(\.label) == ["dense"])
        #expect(CommandCompletions.candidates("sessions.menu s", context).map(\.label) == ["sort"])
    }

    @Test func sortByNameIgnoresCaseAndReverseTurnsItRound() {
        let sessions = [session("a", title: "beta"), session("b", title: "Alpha"), session("c", title: "gamma")]
        let forward = SessionList(sessions, view: SessionsView(sort: .name))
        #expect(forward.ordered.map(\.title) == ["Alpha", "beta", "gamma"])
        let back = SessionList(sessions, view: SessionsView(sort: .name, reverse: true))
        #expect(back.ordered.map(\.title) == ["gamma", "beta", "Alpha"])
    }

    @Test func createdOrdersNewestFirstAndUsingASessionNeverMovesIt() {
        var sessions = [session("old", started: 30), session("new", started: 10), session("mid", started: 20)]
        let view = SessionsView(grouping: .none, sort: .started)
        #expect(SessionList(sessions, view: view).ordered.map(\.id) == ["new", "mid", "old"])
        sessions[0].lastTouched = base // touched now: it would lead a Recent order
        #expect(SessionList(sessions, view: view).ordered.map(\.id) == ["new", "mid", "old"])
        let back = SessionsView(grouping: .none, sort: .started, reverse: true)
        #expect(SessionList(sessions, view: back).ordered.map(\.id) == ["old", "mid", "new"])
    }

    @Test func createdTiesKeepTheOrderTheyCame() {
        let sessions = [session("a", started: 5), session("b", started: 5), session("c", started: 5)]
        let list = SessionList(sessions, view: SessionsView(grouping: .none, sort: .started))
        #expect(list.ordered.map(\.id) == ["a", "b", "c"])
    }

    @Test func createdAppliesInsideEachStatusGroup() {
        var older = session("older", started: 40), newer = session("newer", started: 5)
        older.pinned = true
        newer.pinned = true
        let other = session("other", started: 10)
        let list = SessionList([older, other, newer], view: SessionsView(sort: .started))
        #expect(list.sections.first?.sessions.map(\.id) == ["newer", "older"])
    }

    @Test func groupedByRepoCreatedOrdersTheGroupsAndTheSessionsInThemNewestFirst() {
        var sessions = [
            session("a1", repo: "alpha", started: 50), session("b1", repo: "beta", started: 5),
            session("a2", repo: "alpha", started: 20),
        ]
        sessions[0].lastTouched = base // used last, yet created first: Created does not care
        let view = SessionsView(grouping: .repo, sort: .started)
        let list = SessionList(sessions, view: view)
        #expect(list.sections.map(\.id) == ["repo:acme/beta", "repo:acme/alpha"])
        #expect(list.sections[1].sessions.map(\.id) == ["a2", "a1"])
        let back = SessionList(sessions, view: SessionsView(grouping: .repo, sort: .started, reverse: true))
        #expect(back.sections.map(\.id) == ["repo:acme/alpha", "repo:acme/beta"])
        #expect(back.sections[0].sessions.map(\.id) == ["a1", "a2"])
        #expect(view.groupOrder == .created && view.label == "repo · created")
    }

    @Test func groupedByGoalTheSessionsWithNoGoalComeLast() {
        let sessions = [session("a", started: 10), session("b", started: 20), session("c", started: 30)]
        let goals = ["a": "Docs nav", "c": "Search"]
        let list = SessionList(sessions, view: SessionsView(grouping: .goal), goal: { goals[$0.id] })
        #expect(list.sections.map(\.id) == ["goal:Docs nav", "goal:Search", "goal:"])
        #expect(list.sections.last?.sessions.map(\.id) == ["b"])
    }

    @Test func aStoredViewWithoutReverseReadsAsNotReversed() throws {
        let stored = Data(#"{"grouping":"repo","sort":"name","rows":"two"}"#.utf8)
        let view = try JSONDecoder().decode(SessionsView.self, from: stored)
        #expect(view == SessionsView(grouping: .repo, sort: .name, rows: .quiet, reverse: false))
        let round = try JSONDecoder().decode(
            SessionsView.self, from: JSONEncoder().encode(SessionsView(rows: .dense, reverse: true))
        )
        #expect(round.reverse && round.rows == .dense)
    }

    @Test func theCountExistsOnlyWhileTextIsTyped() {
        #expect(FilterCount.sessions(text: "", matches: 9, total: 9) == nil)
        #expect(FilterCount.sessions(text: "   ", matches: 9, total: 9) == nil)
        #expect(FilterCount.sessions(text: "docs", matches: 2, total: 9) == "2 of 9")
        #expect(FilterCount.sessions(text: "repo:docs", matches: 0, total: 9) == "0 of 9")
    }

    @Test func aFoldedNeighbourIsFoundFromTheRowBesideIt() {
        let sessions = [session("w1"), session("w2"), Session(
            id: "p", title: "p", repos: [Repo(org: "acme", name: "docs")], branch: "p", agent: "claude",
            state: ObservedState(.done)
        )]
        let list = SessionList(sessions, folded: ["status:Parked"])
        #expect(list.foldedNeighbour(of: "w2", forward: true)?.id == "status:Parked")
        #expect(list.foldedNeighbour(of: "w1", forward: true)?.id == "status:Parked")
        #expect(list.foldedNeighbour(of: "w1", forward: false) == nil)
    }
}

struct SessionFoldsPersistenceTests {
    @Test func whatYouFoldedComesBackPerGroupIncludingThePinnedOnes() throws {
        var folds = SessionFolds.standard
        folds.toggle("status:Pinned")
        folds.toggle("repo:acme/docs")
        let back = try JSONDecoder().decode(SessionFolds.self, from: JSONEncoder().encode(folds))
        #expect(back == folds)
        #expect(back.isFolded("status:Pinned") && back.isFolded("repo:acme/docs") && back.isFolded("status:Parked"))
        #expect(!back.isFolded("status:Needs you"))
    }

    @Test func theCountSubtitleLeavesOutZerosAndIsNilWhenQuiet() {
        #expect(SessionsView.countSubtitle(waiting: 3, working: 2) == "3 waiting · 2 working")
        #expect(SessionsView.countSubtitle(waiting: 0, working: 2) == "2 working")
        #expect(SessionsView.countSubtitle(waiting: 1, working: 0) == "1 waiting")
        #expect(SessionsView.countSubtitle(waiting: 0, working: 0) == nil)
    }

    @Test func aGroupHeaderTintsOnlyWhenFoldedAndWaiting() {
        #expect(SessionsView.headerTint(folded: false, needing: 2, blocked: 1) == .none)
        #expect(SessionsView.headerTint(folded: true, needing: 0, blocked: 0) == .none)
        #expect(SessionsView.headerTint(folded: true, needing: 2, blocked: 0) == .asking)
        #expect(SessionsView.headerTint(folded: true, needing: 2, blocked: 1) == .blocked)
    }
}
