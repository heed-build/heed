import Foundation
@testable import HeedCore
import Synchronization
import Testing

/// The structured summary's versions, the gate that decides whether to write one, and the titles that follow `what`.
struct SummaryFieldsTests {
    private let repo = Repo(org: "acme", name: "ingest")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry(
        what: String? = "Retry transient GitHub API failures.", why: String? = "Previews failed on 5xx.",
        how: String? = "A retry wrapper.", affects: [String]? = ["GitHub client"], title: String = "Retry failures",
        summary: String? = nil
    ) -> LedgerEntry {
        LedgerEntry(
            id: "s1", title: title, startedAt: now, summary: summary ?? what, what: what, why: why, how: how,
            affects: affects, source: .model, trigger: "PR opened", summarizedAt: now
        )
    }

    // MARK: Versions

    @Test func aChangeInAnyOfTheFourFieldsMakesAVersion() {
        let first = entry()
        #expect(LedgerVersioning.shouldWrite(first, after: nil))
        #expect(!LedgerVersioning.shouldWrite(first, after: first))
        #expect(LedgerVersioning.shouldWrite(entry(what: "Other."), after: first))
        #expect(LedgerVersioning.shouldWrite(entry(why: "Other."), after: first))
        #expect(LedgerVersioning.shouldWrite(entry(how: "Other."), after: first))
        #expect(LedgerVersioning.shouldWrite(entry(affects: ["GitHub client", "bundler"]), after: first))
        // The same components in another order are the same version.
        #expect(!LedgerVersioning.shouldWrite(
            entry(affects: ["b", "a"]), after: entry(affects: ["a", "b"])
        ))
        // A structured entry after an old one (summary only) is a new version.
        let old = LedgerEntry(id: "s1", title: "Retry failures", startedAt: now, summary: "Old words.")
        #expect(LedgerVersioning.shouldWrite(first, after: old))
        #expect(LedgerVersioning.shouldWrite(old, after: nil))
    }

    @Test func theVersionDiffNamesWhichFieldsChanged() {
        let before = entry()
        let after = entry(
            what: "Retry GitHub failures.", why: "Previews failed on 5xx.", how: "Backoff with jitter.",
            affects: ["GitHub client", "preview bundler"]
        )
        let change = LedgerVersioning.change(from: before, to: after)
        #expect(change.fields == [.what, .how, .affects])
        #expect(change.fieldsText == "what, how and affects")
        #expect(change.lines == ["Changed: what, how and affects", "+ Affects: preview bundler"])
        #expect(LedgerVersioning.change(from: before, to: entry(why: "New reason.")).fieldsText == "why")
        #expect(LedgerVersioning.change(from: before, to: entry(what: "Else.")).fieldsText == "what")
        // The old summary mirrors what and how, so it does not say "rewritten" beside them.
        #expect(!LedgerVersioning.change(from: before, to: after).lines.contains("Summary rewritten"))
        // An old entry's own summary still does.
        let old = LedgerEntry(id: "s1", title: "t", startedAt: now, summary: "A.")
        var newer = old
        newer.summary = "B."
        #expect(LedgerVersioning.change(from: old, to: newer).lines == ["Summary rewritten"])
    }

    @Test func aTitleOnlyChangeIsRenamed() {
        let first = entry()
        #expect(LedgerVersioning.trigger(of: entry(title: "New title"), after: first) == "renamed")
        #expect(LedgerVersioning.trigger(of: entry(what: "Else.", title: "New title"), after: first) == "PR opened")
    }

    // MARK: The gate

    private func basis(
        commits: Int = 2, head: String? = "abc", pulls: [String: SummaryBasis.Pull] = [:], asks: Int = 0
    ) -> SummaryBasis {
        SummaryBasis(commits: commits, head: head, pulls: pulls, asks: asks)
    }

    @Test func nothingHappenedIsNoEvents() {
        #expect(SummaryGate.events(since: basis(), now: basis()).isEmpty)
        #expect(SummaryGate.events(since: nil, now: basis()).isEmpty)
    }

    @Test func eachConcreteThingIsAnEvent() {
        let open = SummaryBasis.Pull(state: "OPEN", review: nil, checks: "pending")
        let was = basis(pulls: ["acme/ingest#1": open])
        func events(_ now: SummaryBasis, idle: Bool = false) -> [String] {
            SummaryGate.events(since: was, now: now, idle: idle).map(\.text)
        }
        #expect(events(basis(commits: 5, head: "def", pulls: was.pulls)) == ["3 new commits"])
        #expect(events(basis(pulls: [
            "acme/ingest#1": open, "acme/ingest#2": .init(state: "OPEN"),
        ])) == ["acme/ingest#2 opened"])
        #expect(events(basis(pulls: ["acme/ingest#1": .init(state: "MERGED", checks: "pending")]))
            == ["acme/ingest#1 merged"])
        #expect(events(basis(pulls: ["acme/ingest#1": .init(state: "CLOSED", checks: "pending")]))
            == ["acme/ingest#1 closed"])
        #expect(events(basis(pulls: ["acme/ingest#1": .init(state: "OPEN", review: "APPROVED", checks: "pending")]))
            == ["acme/ingest#1 review: approved"])
        #expect(events(basis(pulls: ["acme/ingest#1": .init(state: "OPEN", checks: "failing")]))
            == ["acme/ingest#1 checks failing"])
        #expect(events(basis(pulls: was.pulls, asks: 1)) == ["you answered 1 question"])
        #expect(events(basis(pulls: was.pulls), idle: true) == ["no activity for a while"])
        // Checks going pending, or a review that is only required, are not news.
        #expect(events(basis(pulls: ["acme/ingest#1": .init(
            state: "OPEN",
            review: "REVIEW_REQUIRED",
            checks: "pending"
        )]))
        .isEmpty)
    }

    @Test func aTriggerThatIsNewsCountsBeforeGitHubHasCaughtUp() {
        #expect(SummaryGate
            .adding(trigger: .prOpened, pulls: ["acme/ingest#1"], to: []) == [.pullOpened("acme/ingest#1")])
        #expect(SummaryGate
            .adding(trigger: .prMerged, pulls: ["acme/ingest#1"], to: []) == [.pullMerged("acme/ingest#1")])
        // Not twice, and not for triggers that are not news by themselves.
        let seen: [SummaryEvent] = [.pullOpened("acme/ingest#1")]
        #expect(SummaryGate.adding(trigger: .prOpened, pulls: ["acme/ingest#1"], to: seen) == seen)
        #expect(SummaryGate.adding(trigger: .idle, pulls: ["acme/ingest#1"], to: []).isEmpty)
        #expect(SummaryGate.adding(trigger: .prOpened, pulls: [], to: []).isEmpty)
    }

    private final class Deciding: Decider, Sendable {
        let probability: Double?
        let asked = Mutex<[(subject: String, state: String, questions: [String: Question])]>([])
        init(_ probability: Double?) { self.probability = probability }

        func decide(subject: String, state: String, questions: [String: Question]) async throws -> [String: Answer] {
            asked.withLock { $0.append((subject, state, questions)) }
            guard let probability else { throw DeciderError.off }
            return Dictionary(uniqueKeysWithValues: questions.keys.map {
                ($0, Answer(probability: probability, probabilities: [:], confidence: 1))
            })
        }
    }

    private func previous() -> LedgerEntry {
        var entry = entry()
        entry.basis = basis()
        return entry
    }

    @Test func theDeciderIsAskedTheTypedQuestionWithTheSubjectAndBothSides() async throws {
        let decider = Deciding(0.9)
        let verdict = await SummaryGate.verdict(
            previous: previous(), events: [.commits(2)], newCommits: ["def Back off with jitter"], onDemand: false,
            decider: decider
        )
        #expect(verdict == .write)
        let asked = try #require(decider.asked.withLock { $0.first })
        #expect(asked.subject == "s1")
        #expect(asked.questions == [SummaryGate.key: SummaryGate.question])
        #expect(asked.state.contains("what: Retry transient GitHub API failures."))
        #expect(asked.state.contains("- 2 new commits") && asked.state.contains("def Back off with jitter"))
        guard case let .noul(instructions) = SummaryGate.question else {
            Issue.record("not a noul")
            return
        }
        #expect(instructions.contains("what, why or affects"))
    }

    @Test func aFalseOnlyRefreshesAndNoEventsNeverAsk() async {
        let no = Deciding(0.1)
        #expect(await SummaryGate.verdict(
            previous: previous(), events: [.commits(1)], newCommits: [], onDemand: false, decider: no
        ) == .refresh)
        #expect(no.asked.withLock { $0.count } == 1)
        let quiet = Deciding(0.9)
        #expect(await SummaryGate.verdict(
            previous: previous(), events: [], newCommits: [], onDemand: false, decider: quiet
        ) == .refresh)
        #expect(quiet.asked.withLock { $0.isEmpty })
    }

    @Test func withoutADeciderTheGateFiringIsEnough() async {
        #expect(await SummaryGate.verdict(
            previous: previous(), events: [.commits(1)], newCommits: [], onDemand: false, decider: nil
        ) == .write)
        #expect(await SummaryGate.verdict(
            previous: previous(), events: [.commits(1)], newCommits: [], onDemand: false, decider: Deciding(nil)
        ) == .write)
    }

    @Test func firstWritesOldEntriesAndOnDemandWriteWithoutAsking() async {
        let decider = Deciding(0.0)
        #expect(await SummaryGate
            .verdict(previous: nil, events: [], newCommits: [], onDemand: false, decider: decider) == .write)
        let old = LedgerEntry(id: "s1", title: "t", startedAt: now, summary: "Old.")
        #expect(await SummaryGate.verdict(
            previous: old,
            events: [.idle],
            newCommits: [],
            onDemand: false,
            decider: decider
        ) == .write)
        var noBasis = entry()
        noBasis.basis = nil
        #expect(await SummaryGate.verdict(
            previous: noBasis,
            events: [.idle],
            newCommits: [],
            onDemand: false,
            decider: decider
        ) == .write)
        #expect(await SummaryGate.verdict(
            previous: previous(),
            events: [],
            newCommits: [],
            onDemand: true,
            decider: decider
        ) == .write)
        #expect(decider.asked.withLock { $0.isEmpty })
    }

    @Test func basisReadsCommitsPullsAndChecks() {
        let ref = PullRef(repo: repo, number: 7)
        let pull = PullRequest(
            ref: ref, title: "x", url: "", state: .open, isDraft: false, headBranch: "b", review: .approved,
            checks: CheckSummary(passed: 3, failed: 1), unresolvedThreads: 0, updatedAt: now
        )
        let basis = SummaryBasis.of(
            git: "abc one\ndef two\n",
            pulls: [(ref, pull), (PullRef(repo: repo, number: 8), nil)],
            asks: 2
        )
        #expect(basis.commits == 2 && basis.head == "abc" && basis.asks == 2)
        #expect(basis.pulls == ["acme/ingest#7": .init(state: "OPEN", review: "APPROVED", checks: "failing")])
        #expect(SummaryBasis.checks(CheckSummary()) == nil && SummaryBasis
            .checks(CheckSummary(pending: 1)) == "pending")
    }

    // MARK: Titles

    private func session(_ title: String, by: TitleSource = .prompt) -> Session {
        var session = Session(
            id: "s1", title: title, repos: [repo], branch: "b", agent: "claude", state: ObservedState(.working),
            createdAt: now
        )
        session.titleBy = by
        return session
    }

    @Test func theTitleIsAShortFormOfWhat() {
        #expect(SessionNaming
            .title(fromWhat: "Retry transient GitHub API failures.") == "Retry transient GitHub API failures")
        #expect(SessionNaming
            .title(
                fromWhat: "Retry transient GitHub API failures in the preview bundler and the release workflow. More."
            )
            == "Retry transient GitHub API failures in the preview")
        #expect(SessionNaming
            .title(fromWhat: "Make the nav trustworthy by checking every link in the docs and the site")
            == "Make the nav trustworthy by checking every link")
        #expect(SessionNaming.title(fromWhat: "") == nil)
        let long = SessionNaming.title(fromWhat: "One two three four five six seven eight nine ten")
        #expect(long == "One two three four five six seven eight")
        #expect(SessionNaming
            .title(fromWhat: "One two three four five six seven the eight nine") == "One two three four five six seven")
    }

    @Test func aStuckTitleIsALinkOrABareHost() {
        #expect(SessionNaming.isStuck("https://github.com/acme/ingest/issues/88"))
        #expect(SessionNaming.isStuck("github.com/acme/ingest"))
        #expect(SessionNaming.isStuck("www.example.com"))
        #expect(SessionNaming.isStuck("example.org"))
        #expect(!SessionNaming.isStuck("Retry transient failures"))
        #expect(!SessionNaming.isStuck("Fix the parser.rs"))
        #expect(!SessionNaming.isStuck(""))
    }

    @Test func aNewWhatRenamesAndYourTitleNeverMoves() {
        let what = "Retry transient GitHub API failures."
        #expect(SessionNaming
            .title(forWhat: what, previousWhat: nil, session: session("Fix the thing")) ==
            "Retry transient GitHub API failures")
        #expect(SessionNaming.title(forWhat: what, previousWhat: nil, session: session("Mine", by: .you)) == nil)
        // The what did not change: the title stays, even a heed one that differs.
        #expect(SessionNaming
            .title(forWhat: what, previousWhat: what, session: session("Something else", by: .heed)) == nil)
        // Unless it is stuck on a link: any what replaces it.
        #expect(SessionNaming.title(
            forWhat: what,
            previousWhat: what,
            session: session("https://github.com/acme/ingest/issues/88")
        )
            == "Retry transient GitHub API failures")
        // Even one you typed stays yours when it is a link.
        #expect(SessionNaming
            .title(forWhat: what, previousWhat: nil, session: session("https://x.dev/a", by: .you)) == nil)
        #expect(SessionNaming.title(forWhat: nil, previousWhat: nil, session: session("t")) == nil)
        var applied = session("Fix the thing")
        SessionNaming.apply(title: "Retry transient GitHub API failures", to: &applied, now: now)
        #expect(applied.title == "Retry transient GitHub API failures" && applied.titleBy == .heed && !applied
            .titleSeen)
        #expect(applied.namings == 0 && applied.timeline.last?.text.hasPrefix("renamed:") == true)
        var yours = session("Mine", by: .you)
        SessionNaming.apply(title: "Else", to: &yours, now: now)
        #expect(yours.title == "Mine")
    }

    // MARK: The panel, the facet and the config

    @Test func theInspectorPanelShowsWhatFirstAndStepsVersions() {
        let latest = entry()
        let older = entry(what: "Retry GitHub failures.", why: nil, how: "Backoff.", affects: ["GitHub client"])
        var legacy = LedgerEntry(id: "s1", title: "t", startedAt: now, summary: "Old words. Second sentence.")
        legacy.repos = ["acme/ingest", "acme/docs-internal-workflows"]
        let versions = [
            LedgerVersion(session: "s1", writtenAt: now, trigger: "idle", entry: legacy),
            LedgerVersion(session: "s1", writtenAt: now, trigger: "PR opened", entry: older),
            LedgerVersion(session: "s1", writtenAt: now, trigger: "PR merged", entry: latest),
        ]
        let session = session("t")
        let panel = SummaryPanel.of(session: session, entry: latest, versions: versions)
        #expect(panel.isStructured && panel.what == latest.what && panel.why == latest.why)
        #expect(panel.versionLabel == "v3 · PR merged" && panel.showsStepper && panel.hasOlder && !panel.hasNewer)
        let middle = SummaryPanel.of(session: session, entry: latest, versions: versions, shown: 1)
        #expect(middle.what == "Retry GitHub failures." && middle.why == nil && middle.hasOlder && middle.hasNewer)
        // An old version shows its old summary.
        let first = SummaryPanel.of(session: session, entry: latest, versions: versions, shown: 0)
        #expect(!first.isStructured && first.legacy == "Old words. Second sentence.")
        // An entry from before the structured summary keeps showing it.
        let old = SummaryPanel.of(session: session, entry: legacy)
        #expect(!old.isStructured && old.legacy == "Old words. Second sentence." && !old.showsStepper)
        // The repos the components are in.
        var two = latest
        two.repos = ["acme/ingest", "acme/docs-internal-workflows"]
        #expect(SummaryPanel.of(session: session, entry: two).inRepos == "ingest and docs-internal-workflows")
        // No entry: the agent's last words.
        var talking = session
        talking.lastMessage = "Working on it."
        #expect(SummaryPanel.of(session: talking, entry: nil).legacy == "Working on it.")
    }

    @Test func componentIsAFacetInHistoryTheLedgerAndTheMindmap() {
        for scope in [FilterScope.history, .ledger, .mindmap] {
            #expect(scope.facets.contains { $0.key == "component" })
        }
        let query = FilterScope.ledger.query("component:\"GitHub client\"")
        #expect(query.matchesTokens(entry().facetRow()))
        #expect(!query.matchesTokens(entry(affects: ["bundler"]).facetRow()))
        #expect(!query.matchesTokens(entry(affects: nil).facetRow()))
        let closed = HistoryEntry(session: session("t"), closedAt: now, outcome: .merged)
        #expect(FilterScope.history.query("component:bundler")
            .matchesTokens(closed.facetRow(now: now, components: ["bundler"])))
        #expect(!FilterScope.history.query("component:bundler").matchesTokens(closed.facetRow(now: now)))
        // History narrows by the components of the session's entry.
        let narrowing = HistoryFeed.Narrowing(search: "component:bundler", components: ["s1": ["bundler"]])
        #expect(HistoryFeed.keeps(closed, narrowing, now: now))
        #expect(!HistoryFeed.keeps(closed, HistoryFeed.Narrowing(search: "component:bundler"), now: now))
    }

    @Test func theMindmapReadsWhatAndWhyNotHow() {
        let work = entry(what: "Retry failures.", why: "Previews broke.", how: "SECRET-HOW-TEXT")
        #expect(work.gist == "Retry failures. Previews broke.")
        #expect(MindmapPlace.state(for: work, candidates: []).contains("Retry failures. Previews broke."))
        #expect(!MindmapPlace.state(for: work, candidates: []).contains("SECRET-HOW-TEXT"))
        #expect(!MindmapNaming.inputs([work]).known.contains { $0.text.contains("SECRET-HOW-TEXT") })
    }

    @Test func summaryPromptsAreReadFromTheConfig() {
        let text = """
        [summary]
        idle_hours = 12

        [summary.prompts]
        what = "Lead with the user-visible change."
        affects = "  "
        """
        let config = ConfigLoader.decode(text).config
        #expect(config?.ledger.prompts == [.what: "Lead with the user-visible change."])
        #expect(config?.ledger.idleHours == 12)
        #expect(HeedConfig.default.ledger.prompts.isEmpty)
    }
}
