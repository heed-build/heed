import Foundation
@testable import HeedCore
import Testing

@Suite("Calm sessions: rows, folds and the PR buttons")
struct CalmSessionsTests {
    // MARK: Lit rows

    @Test("A blocked session lights amber, an asking one violet, nothing else lights")
    func light() {
        #expect(SessionRowText.light(state: .blocked) == .blocked)
        #expect(SessionRowText.light(state: .asking) == .asking)
        for state in [AgentState.working, .idle, .done, .limited, .exited] {
            #expect(SessionRowText.light(state: state) == .none)
        }
        // What heed last heard of a session it cannot hear is stale: it does not light.
        #expect(SessionRowText.light(state: .blocked, unheard: true) == .none)
    }

    @Test("The phrase says what the session wants, in the colour of who waits")
    func phrase() {
        #expect(SessionRowText.phrase(.init(state: .blocked, activity: "wants to run dotnet publish"))
            == .init("wants to run dotnet publish", .blocked))
        #expect(SessionRowText.phrase(.init(state: .blocked)) == .init("waiting on a permission", .blocked))
        #expect(SessionRowText.phrase(.init(state: .asking, activity: "3 questions waiting"))
            == .init("3 questions waiting", .asking))
        #expect(SessionRowText.phrase(.init(state: .working, stalledRounds: 3)) == .init(
            "stalled after 3 rounds",
            .bad
        ))
        #expect(SessionRowText.phrase(.init(state: .working, heedLabel: "getting it green · 2 checks failing"))
            == .init("getting it green", .busy))
        #expect(SessionRowText.phrase(.init(state: .working, activity: "writing tests · 4m"))
            == .init("writing tests", .busy))
        #expect(SessionRowText.phrase(.init(state: .working)) == .init("working", .busy))
        #expect(SessionRowText.phrase(.init(state: .done, closeReason: "merged")) == .init("merged", .done))
        #expect(SessionRowText.phrase(.init(state: .done, readyToMerge: true)) == .init("ready to merge", .done))
        #expect(SessionRowText.phrase(.init(state: .idle)) == nil)
        #expect(SessionRowText.phrase(.init(state: .working, unheard: true)) == .init("can't hear it", .quiet))
    }

    @Test("What waits on you outranks what heed does about a PR")
    func order() {
        let facts = SessionRowText.Facts(
            state: .blocked, activity: "wants to run make", stalledRounds: 3, heedLabel: "getting it green",
            readyToMerge: true, helperOnIt: true
        )
        #expect(SessionRowText.phrase(facts)?.tone == .blocked)
    }

    @Test("How long a blocked session has waited")
    func waited() {
        let now = Date(timeIntervalSince1970: 100_000)
        #expect(SessionRowText.waited(state: .blocked, since: now.addingTimeInterval(-30), now: now) == nil)
        #expect(SessionRowText
            .waited(state: .blocked, since: now.addingTimeInterval(-5 * 60), now: now) == "waiting 5 m")
        #expect(SessionRowText
            .waited(state: .asking, since: now.addingTimeInterval(-2 * 3600), now: now) == "waiting 2 h")
        #expect(SessionRowText
            .waited(state: .blocked, since: now.addingTimeInterval(-3 * 86400), now: now) == "waiting 3 d")
        #expect(SessionRowText.waited(state: .working, since: now.addingTimeInterval(-7200), now: now) == nil)
    }

    // MARK: Folds

    private static func session(_ id: String, pinned: Bool = false, parked: Bool = false, state: AgentState = .working)
        -> Session
    {
        Session(
            id: id, title: id, repos: [Fixtures.docsToolkit], branch: id, agent: "claude", state: ObservedState(state),
            activity: "", pinned: pinned, parked: parked
        )
    }

    @Test("A folded group keeps its header and count and leaves its rows out of the cursor's list")
    func foldedSections() {
        let sessions = [Self.session("a"), Self.session("b", parked: true), Self.session("c", parked: true)]
        let list = SessionList(sessions, folded: SessionFolds.standard.folded)
        let parked = list.sections.first { $0.group == .parked }
        #expect(parked?.collapsed == true)
        #expect(parked?.sessions.count == 2)
        #expect(list.ordered.map(\.id) == ["a"])
        #expect(list.index(of: "b") == nil)
    }

    @Test("Parked starts folded, and an empty fold set shows everything")
    func defaultFold() {
        #expect(SessionFolds.standard.isFolded("status:Parked"))
        let list = SessionList([Self.session("b", parked: true)], folded: [])
        #expect(list.ordered.map(\.id) == ["b"])
    }

    @Test("Pinned and Needs you fold like any group, and the pin keys and ga still reach their rows")
    func specialGroupsFold() {
        let sessions = [Self.session("p", pinned: true), Self.session("n", state: .blocked), Self.session("w")]
        let list = SessionList(sessions, folded: ["status:Pinned", "status:Needs you"])
        #expect(list.sections.filter(\.collapsed).map(\.id) == ["status:Pinned", "status:Needs you"])
        #expect(list.ordered.map(\.id) == ["w"])
        // The pin keys count a folded pin; ga finds the folded session that needs you.
        #expect(list.pins.map(\.id) == ["p"])
        #expect(list.pinIndex(of: "p") == 0)
        #expect(list.nextNeedingYou(after: 0) == nil)
        #expect(list.foldedNeedingYou?.id == "n")
    }

    @Test("The session under the cursor keeps its folded group open")
    func cursorKeepsGroupOpen() {
        let sessions = [Self.session("a"), Self.session("b", parked: true)]
        let hold = SessionHold(id: "b", group: .parked, parked: true)
        let list = SessionList(sessions, hold: hold, folded: ["status:Parked"])
        #expect(list.ordered.map(\.id) == ["a", "b"])
    }

    @Test("Folding toggles one group and leaves the others")
    func toggle() {
        var folds = SessionFolds.standard
        folds.toggle("status:Working")
        #expect(folds.isFolded("status:Working") && folds.isFolded("status:Parked"))
        folds.toggle("status:Parked")
        #expect(!folds.isFolded("status:Parked"))
        folds.open("status:Working")
        #expect(folds.folded.isEmpty)
    }

    @Test("Grouped by repo a repo's group folds by its slug")
    func repoFold() {
        let sessions = [Self.session("a"), Self.session("b")]
        let view = SessionsView(grouping: .repo)
        let id = "repo:\(Fixtures.docsToolkit.slug)"
        let list = SessionList(sessions, view: view, folded: [id])
        #expect(list.ordered.isEmpty)
        #expect(list.sections.first?.id == id)
    }

    // MARK: The buttons

    private func button(
        _ state: PullRequest.State = .open, draft: Bool = false, failed: Int = 0, threads: Int = 0,
        review: ReviewDecision? = nil, mergeable: Bool = false, working: Bool = false, green: AutoFeed = .ask,
        merge: MergeMode = .off
    ) -> PullActions.Button {
        PullActions.button(.init(
            state: state, isDraft: draft, failedChecks: failed, openThreads: threads, review: review,
            mergeable: mergeable, working: working, green: green, merge: merge
        ))
    }

    @Test("Make it green shows for a failed check, an open thread or changes requested")
    func greenShows() {
        #expect(button(failed: 1) == .green(.pointer))
        #expect(button(threads: 2) == .green(.pointer))
        #expect(button(review: .changesRequested) == .green(.pointer))
        #expect(button(failed: 1, green: .off) == .green(.pointer))
    }

    @Test("The glyph is a bolt only when heed would do it on its own")
    func glyphs() {
        #expect(button(failed: 1, green: .auto) == .green(.bolt))
        #expect(button(failed: 1, green: .ask) == .green(.pointer))
        #expect(button(review: .approved, mergeable: true, merge: .auto) == .merge(.bolt))
        #expect(button(review: .approved, mergeable: true, merge: .heed) == .merge(.bolt))
        #expect(button(review: .approved, mergeable: true, merge: .off) == .merge(.pointer))
    }

    @Test("Get it merged shows only when every requirement is met")
    func mergeShows() {
        #expect(button(review: .approved, mergeable: true) == .merge(.pointer))
        #expect(button(review: .approved, mergeable: false) == .none)
        // Something to fix comes before merging, even if the detail says it could merge.
        #expect(button(threads: 1, review: .approved, mergeable: true) == .green(.pointer))
    }

    @Test("While a helper works there is Stop, not a second start")
    func working() {
        #expect(button(failed: 2, working: true) == .working)
        #expect(button(review: .approved, mergeable: true, working: true) == .working)
    }

    @Test("Drafts and unreviewed PRs with nothing to do show Request review; merged ones show nothing")
    func reviewAndFinished() {
        #expect(button(draft: true, failed: 1) == .requestReview)
        #expect(button(review: nil) == .requestReview)
        #expect(button(review: .reviewRequired) == .none)
        #expect(button(.merged, failed: 1) == .none)
        #expect(button(.closed) == .none)
        #expect(button(.merged, working: true) == .none)
    }

    @Test("A click runs now: the commands, and merge never asks twice")
    func clicks() throws {
        let ref = PullRef(repo: Fixtures.docsToolkit, number: 2841)
        #expect(PullActions.command(for: .green(.bolt), ref: ref)?.name == "pilot.green.now")
        #expect(PullActions.command(for: .green(.pointer), ref: ref)?.name == "pilot.green.now")
        let merge = try #require(PullActions.command(for: .merge(.pointer), ref: ref))
        #expect(merge.name == "pilot.merge.now" && merge.arguments == [PullActions.mergeConfirmed])
        #expect(PullActions.command(for: .working, ref: ref)?.name == "pilot.run.stop")
        #expect(PullActions.command(for: .requestReview, ref: ref)?.name == "pilot.reviewers")
        #expect(PullActions.command(for: .none, ref: ref) == nil)
    }

    @Test("The hover names the setting that decides it")
    func tooltips() {
        let auto = PullActions.tooltip(.green(.bolt), repo: "docs-toolkit", green: .auto, merge: .off)
        #expect(auto?.contains("green = auto") == true && auto?.contains("on its own") == true)
        let ask = PullActions.tooltip(.green(.pointer), repo: "docs-toolkit", green: .ask, merge: .off)
        #expect(ask?.contains("will not") == true && ask?.contains("green = ask") == true)
        let merge = PullActions.tooltip(.merge(.pointer), repo: "docs-toolkit", green: .ask, merge: .off)
        #expect(merge?.contains("merge = off") == true)
    }

    // MARK: Quick settings

    @Test("The popover's levels carry the same glyphs as the button")
    func levels() {
        #expect(PullActions.levels(.green).map(\.glyph) == [.pointer, .pointer, .bolt])
        #expect(PullActions.levels(.merge).map(\.title) == ["Off", "Auto"])
        #expect(PullActions.level(.green, green: .auto, merge: .off) == .on)
        #expect(PullActions.level(.green, green: .ask, merge: .off) == .ask)
        #expect(PullActions.level(.merge, green: .off, merge: .heed) == .on)
    }

    @Test("A level writes for the repo, or for everything with the overrides removed")
    func levelWrites() throws {
        var config = HeedConfig.default
        let repo = Fixtures.docsToolkit
        let own = try PullActions.writes(.green, .on, repo: repo, everywhere: false, config: config)
        #expect(own.first == AutopilotSwitch.Write(["repos", repo.slug, "green"], .string("auto")))
        config.pilot.repos[repo.slug] = PilotOverrides(green: .off)
        let all = try PullActions.writes(.green, .on, repo: repo, everywhere: true, config: config)
        #expect(all.first == AutopilotSwitch.Write(["pilot", "green"], .string("auto")))
        #expect(all.contains(AutopilotSwitch.Write(["repos", repo.slug, "green"], nil)))
        #expect(throws: AutopilotSwitch.Refusal.self) {
            try PullActions.writes(.merge, .ask, repo: repo, everywhere: false, config: config)
        }
    }

    @Test("Max rounds is written where the level is")
    func rounds() {
        let repo = Fixtures.docsToolkit
        #expect(PullActions.roundsWrite(5, repo: repo, everywhere: false) == AutopilotSwitch.Write(
            ["repos", repo.slug, "max_rounds"],
            .integer(5)
        ))
        #expect(PullActions.roundsWrite(2, repo: repo, everywhere: true) == AutopilotSwitch.Write(
            ["pilot", "max_rounds"],
            .integer(2)
        ))
        var config = HeedConfig.default
        AutopilotSwitch.apply([PullActions.roundsWrite(5, repo: repo, everywhere: false)], to: &config)
        #expect(config.pilot.resolve(repo).maxRounds == 5)
    }

    @Test("Make it green queues what is new, whoever wrote it, and counts only those")
    func queueNew() {
        let ref = PullRef(repo: Fixtures.docsToolkit, number: 1)
        var pipeline = PullFeedback(ref: ref, items: [
            FeedbackItem(id: "a", kind: .check(name: "lint"), text: "lint failed", status: .new),
            FeedbackItem(id: "b", kind: .check(name: "unit"), text: "unit failed", status: .sent),
            FeedbackItem(id: "c", kind: .check(name: "docs"), text: "docs failed", status: .new),
        ])
        #expect(pipeline.queueNew() == 2)
        #expect(pipeline.queued.map(\.id) == ["a", "c"])
        #expect(pipeline.items[1].status == .sent)
        #expect(pipeline.queueNew() == 0)
    }
}

/// A row's second line has no sentences for what a glyph, a colour or the PR pips already say.
struct RowNoteTests {
    @Test("A needs-you row, a PR, a helper or the agent's own activity leave no sentence")
    func noSentences() {
        #expect(SessionRowText.note(.init(state: .blocked, activity: "wants to run dotnet publish")) == nil)
        #expect(SessionRowText.note(.init(state: .asking, activity: "3 questions waiting")) == nil)
        #expect(SessionRowText.note(.init(state: .working, heedLabel: "getting it green")) == nil)
        #expect(SessionRowText.note(.init(state: .working, activity: "writing tests")) == nil)
        #expect(SessionRowText.note(.init(state: .done, readyToMerge: true, helperOnIt: true)) == nil)
        #expect(SessionRowText.note(.init(state: .blocked, stalledRounds: 3)) == nil)
    }

    @Test("What has no glyph of its own keeps its words")
    func keptWords() {
        #expect(SessionRowText.note(.init(state: .done, closeReason: "merged")) == .init("merged", .done))
        #expect(SessionRowText.note(.init(state: .working, unheard: true)) == .init("can't hear it", .quiet))
        #expect(SessionRowText.note(.init(state: .idle, agentless: true)) == .init("agent not running", .quiet))
        #expect(SessionRowText.note(.init(state: .limited)) == .init("rate limited", .blocked))
        #expect(SessionRowText.note(.init(state: .working, stalledRounds: 3)) == .init("stalled after 3 rounds", .bad))
    }
}
