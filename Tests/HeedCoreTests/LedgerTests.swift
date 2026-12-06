import Foundation
@testable import HeedCore
import Synchronization
import Testing

/// A stand-in for heed's model calls: answers with `reply`, records what it was asked. No real model is called.
private final class StubModel: Sendable {
    let reply: String
    let fails: Bool
    let requests = Mutex<[LLMRequest]>([])
    init(_ reply: String, fails: Bool = false) {
        self.reply = reply
        self.fails = fails
    }

    var summarizer: Summarizer {
        Summarizer { request in
            self.requests.withLock { $0.append(request) }
            if self.fails { throw LLMError.failed(reasons: ["claude: daily cap"]) }
            return LLMResponse(text: self.reply, agent: "claude", model: "model-h")
        }
    }
}

struct LedgerTests {
    private let repo = Repo(org: "acme", name: "api")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func session(_ id: String = "s", prs: [PullRef] = []) -> Session {
        var session = Session(
            id: id, title: "Validate redirect anchors", repos: [repo], branch: "fix-anchors", agent: "claude",
            state: ObservedState(.done), trackedPRs: prs, createdAt: now.addingTimeInterval(-7200)
        )
        session.lastMessage = "Added the check and a failing test first. Tests pass."
        session.record("started · claude · 2 panes", at: now.addingTimeInterval(-7200))
        return session
    }

    private static let reply = """
    {"what": "Redirect targets are checked against real headings.", "why": "Broken anchors shipped twice.",
     "how": "A build-time map of headings; a failing test names the redirect.",
     "affects": ["docs nav", "Docs Nav", "redirect checker"], "decisions": ["Build-time map"],
     "follow_ups": ["Moved pages"]}
    """

    @Test func readsTheStructuredAnswer() throws {
        let answer = try #require(SummaryAnswer.parse(text: "Here you go:\n```json\n\(Self.reply)\n```"))
        #expect(answer.what == "Redirect targets are checked against real headings.")
        #expect(answer.why == "Broken anchors shipped twice." && answer.affects.count == 3)
        #expect(answer.decisions == ["Build-time map"] && answer.followUps == ["Moved pages"])
        // A missing list is empty; nothing in what, why or how is no answer.
        #expect(SummaryAnswer.parse(Data(#"{"what": "x"}"#.utf8))?.followUps == [])
        #expect(SummaryAnswer.parse(Data(#"{"affects": ["a"]}"#.utf8)) == nil)
        #expect(SummaryAnswer.parse(text: "Just prose.") == nil)
    }

    @Test func writesTheFourFieldsFromOneCallAndAsksForWhatIsIncluded() async throws {
        let model = StubModel(Self.reply)
        let entry = LedgerEntry(id: "s", title: "t", startedAt: now)
        var include = Set(LedgerPart.allCases)
        include.remove(.followUps)
        var asked = session()
        asked.prompt = "Make redirects check their anchors"
        let context = Ledger.Context(
            reason: Ledger.reason(session: asked, goal: "Links never break"),
            candidates: [ComponentCandidate(name: "docs", files: 2, tests: 0)], vocabulary: ["Docs nav"],
            prompts: [.why: "Name the ticket."]
        )
        let written = await Ledger.write(
            entry, inputs: Ledger.inputs(session: session(), git: "abc fix anchors", pulls: []), include: include,
            trigger: .prOpened, summarizer: model.summarizer, instructions: "Mention the ticket.", context: context,
            now: now
        )
        #expect(written.what == "Redirect targets are checked against real headings.")
        #expect(written.why == "Broken anchors shipped twice.")
        #expect(written.how?.hasPrefix("A build-time map") == true)
        // Names are tidied: repeats dropped, the known spelling reused.
        #expect(written.affects == ["Docs nav", "redirect checker"])
        #expect(written.summary == "Redirect targets are checked against real headings. "
            + "A build-time map of headings; a failing test names the redirect.")
        #expect(written.decisions == ["Build-time map"])
        #expect(written.followUps.isEmpty)
        #expect(written.source == .model && written.trigger == "PR opened" && written.summarizedAt == now)
        let request = try #require(model.requests.withLock { $0.first })
        #expect(model.requests.withLock { $0.count } == 1)
        #expect(request.caller == "ledger.pr_opened")
        #expect(request.call.schema != nil)
        #expect(request.call.system.contains("Mention the ticket."))
        #expect(request.call.system.contains("Also: Name the ticket."))
        #expect(request.call.system.contains("Leave these out (empty lists): Follow-ups."))
        #expect(request.call.prompt.contains("Tests pass."))
        #expect(request.call.prompt.contains("abc fix anchors"))
        #expect(request.call.prompt.contains("Prompt: Make redirects check their anchors"))
        #expect(request.call.prompt.contains("Goal: Links never break"))
        #expect(request.call.prompt.contains("docs: 2 files") && request.call.prompt.contains("Docs nav"))
        // Each part left out is left out of the entry, whatever the model still wrote.
        let none = await Ledger.write(
            entry, inputs: SummaryInputs(title: "t"), include: [.summary], trigger: .onDemand,
            summarizer: model.summarizer, instructions: "", now: now
        )
        #expect(none.decisions.isEmpty && none.followUps.isEmpty && none.what != nil)
        let noSummary = await Ledger.write(
            entry, inputs: SummaryInputs(title: "t"), include: [.decisions], trigger: .onDemand,
            summarizer: model.summarizer, instructions: "", now: now
        )
        #expect(noSummary.what == nil && noSummary.decisions == ["Build-time map"])
    }

    @Test func anOldEntryDecodesAndKeepsItsSummary() throws {
        let old = #"""
        {"id": "s", "title": "t", "repos": [], "branch": "b", "chat": false, "agent": "claude",
         "startedAt": 0, "outcome": "merged", "pulls": [], "files": [], "agentTimeEstimated": false,
         "summary": "Old words.", "decisions": ["d"], "followUps": []}
        """#
        let decoder = JSONDecoder.heed
        let entry = try decoder.decode(LedgerEntry.self, from: Data(old.utf8))
        #expect(entry.summary == "Old words." && entry.what == nil && entry.affects == nil && !entry.isStructured)
        #expect(entry.gist == "Old words.")
        // And a new one round-trips with its fields.
        var fresh = entry
        fresh.what = "W"
        fresh.why = "Y"
        fresh.how = "H"
        fresh.affects = ["a", "b"]
        let back = try decoder.decode(LedgerEntry.self, from: JSONEncoder.heed.encode(fresh))
        #expect(back == fresh && back.gist == "W Y")
    }

    @Test func groupsChangedFilesIntoComponents() {
        let found = Components.candidates(files: [
            "Sources/HeedCore/Ledger.swift", "Sources/HeedCore/Gate.swift", "Tests/HeedCoreTests/GateTests.swift",
            "docs/insights/ledger.md", "Sources/HeedApp/View.swift", ".github/workflows/ci.yml", "README.md",
            "packages/api/src/route.ts", "packages/api/test/route.test.ts",
        ])
        #expect(found.map(\.line) == [
            "HeedCore: 3 files, 1 test", "api: 2 files, 1 test", ".github: 1 file", "HeedApp: 1 file", "docs: 1 file",
            "root: 1 file",
        ])
        #expect(Components.vocabulary(entries: [], repo: nil).isEmpty)
        var one = LedgerEntry(id: "1", title: "t", repos: ["acme/api"], startedAt: now)
        one.affects = ["Docs nav", "Parser"]
        var two = LedgerEntry(id: "2", title: "t", repos: ["acme/api"], startedAt: now)
        two.affects = ["docs nav"]
        var other = LedgerEntry(id: "3", title: "t", repos: ["acme/web"], startedAt: now)
        other.affects = ["Elsewhere"]
        #expect(Components.vocabulary(entries: [one, two, other], repo: "acme/api") == ["Docs nav", "Parser"])
        #expect(Components.normalize(["a", " ", "A", "b", "c", "d", "e", "f", "g"], known: []).count == 6)
    }

    @Test func aFailedWriteKeepsTheOldSummaryAndSaysWhy() async {
        var entry = LedgerEntry(id: "s", title: "t", startedAt: now)
        entry.summary = "Earlier summary."
        entry.what = "Earlier what."
        let written = await Ledger.write(
            entry, inputs: SummaryInputs(title: "t"), include: Set(LedgerPart.allCases), trigger: .onDemand,
            summarizer: StubModel("", fails: true).summarizer, instructions: "", now: now
        )
        #expect(written.summary == "Earlier summary." && written.what == "Earlier what.")
        #expect(written.failure?.contains("daily cap") == true)
    }

    @Test func factsComeFromTheSessionAndItsPRs() {
        let pr = PullRef(repo: repo, number: 12)
        var github = GitHubState()
        github.pulls = [PullRequest(
            ref: pr, title: "x", url: "", state: .open, isDraft: false, headBranch: "fix-anchors", review: nil,
            checks: CheckSummary(), unresolvedThreads: 0, updatedAt: now
        )]
        let facts = Ledger.facts(session: session(prs: [pr]), closed: nil, pulls: github, previous: nil)
        #expect(facts.outcome == "PR open" && facts.repos == ["acme/api"] && facts.pulls == [pr])
        let closed = HistoryEntry(session: session(), closedAt: now, outcome: .abandoned)
        var previous = facts
        previous.summary = "kept"
        let after = Ledger.facts(session: session(), closed: closed, pulls: github, previous: previous)
        #expect(after.outcome == "abandoned" && after.endedAt == now && after.summary == "kept")
    }

    @Test func diffStatsParse() {
        #expect(DiffStat.parse(" 9 files changed, 212 insertions(+), 38 deletions(-)")
            == DiffStat(files: 9, added: 212, removed: 38))
        #expect(DiffStat.parse(" 1 file changed, 1 insertion(+)") == DiffStat(files: 1, added: 1, removed: 0))
        #expect(DiffStat.parse("") == nil)
        #expect(DiffStat(files: 9, added: 212, removed: 38).text == "+212 −38 · 9 files")
    }

    @Test func domainChangesAskForSummaries() {
        let pr = PullRef(repo: repo, number: 12)
        let before = Domain(sessions: [session()])
        var after = Domain(sessions: [session(prs: [pr])])
        var settings = LedgerSettings()
        #expect(Ledger.triggers(before: before, after: after, settings: settings).map(\.1) == [.prOpened])
        settings.when.remove(.prOpened)
        #expect(Ledger.triggers(before: before, after: after, settings: settings).isEmpty)
        var merged = after
        merged.github.pulls = [PullRequest(
            ref: pr, title: "x", url: "", state: .merged, isDraft: false, headBranch: "fix-anchors", review: nil,
            checks: CheckSummary(), unresolvedThreads: 0, updatedAt: now
        )]
        #expect(Ledger.triggers(before: after, after: merged, settings: LedgerSettings()).map(\.1) == [.prMerged])
        // A chat closing is off by default.
        var chat = session("c")
        chat.workspace = .chat(ChatFolder(.scratch, path: "/chats/x"))
        let open = Domain(sessions: [chat])
        after = open.applying([.sessionClosed(HistoryEntry(session: chat, closedAt: now, outcome: .closed))])
        #expect(Ledger.triggers(before: open, after: after, settings: LedgerSettings()).isEmpty)
        settings = LedgerSettings()
        settings.when.insert(.chatClosed)
        #expect(Ledger.triggers(before: open, after: after, settings: settings).map(\.1) == [.chatClosed])
    }

    @Test func idleSessionsWithoutAFreshSummary() {
        var quiet = session("quiet")
        quiet.lastActivity = now.addingTimeInterval(-25 * 3600)
        var busy = session("busy")
        busy.lastActivity = now.addingTimeInterval(-3600)
        var written = session("written")
        written.lastActivity = now.addingTimeInterval(-30 * 3600)
        var entry = LedgerEntry(id: "written", title: "t", startedAt: now)
        entry.summarizedAt = now.addingTimeInterval(-26 * 3600)
        let due = Ledger.idle(
            sessions: [quiet, busy, written], entries: ["written": entry], settings: LedgerSettings(), now: now
        )
        #expect(due == ["quiet"])
        var off = LedgerSettings()
        off.idleHours = 0
        #expect(Ledger.idle(sessions: [quiet], entries: [:], settings: off, now: now).isEmpty)
    }

    /// The timeout sits on a manual clock that never moves, so the only thing that can end the wait is the summary
    /// landing. The summary lands when the test lets it (after checking removal has not gone ahead), not after a
    /// real-time sleep a loaded machine could stretch past the timeout.
    @Test func removalWaitsForTheSummary() async throws {
        let order = Mutex<[String]>([])
        let clock = ManualClock()
        let (gate, open) = AsyncStream<Void>.makeStream()
        let removal = Task {
            await Ledger.summarizeThenRemove(timeout: .seconds(30), clock: clock) {
                for await _ in gate {
                    break
                }
                order.withLock { $0.append("summary") }
            } remove: {
                order.withLock { $0.append("remove") }
            }
        }
        // The wait is armed: removal is now blocked on the summary alone.
        try await waitUntil { clock.sleeping == 1 }
        #expect(order.withLock { $0 }.isEmpty, "removal went ahead before the summary landed")
        open.yield()
        await removal.value
        #expect(order.withLock { $0 } == ["summary", "remove"])
    }

    /// The wait giving up is time the test moves on a manual clock, not a duration it measures: a real clock here would
    /// be asserting on how quickly a loaded machine schedules a task, which is not what removal promises.
    @Test func removalDoesNotWaitForeverOnASummaryThatNeverComes() async throws {
        let order = Mutex<[String]>([])
        let clock = ManualClock()
        let removal = Task {
            await Ledger.summarizeThenRemove(timeout: .seconds(30), clock: clock) {
                // Stands in for a model that never answers; if removal waited on it, "summary" would land first (after
                // ten real seconds, so a removal that ignores its timeout fails rather than hangs).
                try? await Task.sleep(for: .seconds(10))
                order.withLock { $0.append("summary") }
            } remove: {
                order.withLock { $0.append("remove") }
            }
        }
        try await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(29))
        #expect(order.withLock { $0 }.isEmpty, "removal went ahead before the wait gave up")
        clock.advance(by: .seconds(1))
        await removal.value
        #expect(order.withLock { $0 } == ["remove"])
    }

    @Test func theRealTimerGivesUpTheWait() async {
        // Only that the default timer fires and ends the wait; how soon is the machine's business.
        let order = Mutex<[String]>([])
        await Ledger.summarizeThenRemove(timeout: .milliseconds(20)) {
            try? await Task.sleep(for: .seconds(60))
            order.withLock { $0.append("summary") }
        } remove: {
            order.withLock { $0.append("remove") }
        }
        #expect(order.withLock { $0 } == ["remove"])
    }

    @Test func settingsDecode() {
        let (config, problems) = ConfigLoader.decode("""
        [summary]
        when = ["pr_merged", "chat_closed"]
        idle_hours = 12
        include = ["summary", "files"]
        """)
        #expect(problems.isEmpty)
        #expect(config?.ledger.when == [.prMerged, .chatClosed])
        #expect(config?.ledger.idleHours == 12)
        #expect(config?.ledger.include == [.summary, .files])
        #expect(ConfigLoader.decode("[summary]\nwhen = [\"never\"]\n").problems.count == 1)
        #expect(LedgerSettings().when == [.prOpened, .prMerged, .worktreeRemoved, .idle])
    }

    @Test func entriesRoundTripThroughTheEventLog() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("heed-ledger-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = try #require(await EventLog.open(at: file))
        var entry = LedgerEntry(id: "s", title: "t", startedAt: now)
        entry.summary = "one"
        await log.write([.ledger(entry)])
        entry.summary = "two"
        await log.write([.ledger(entry)])
        let read = try await log.ledger()
        #expect(read.map(\.summary) == ["two"])
    }
}

struct LedgerGitTests {
    @Test func readsAWorktreeAndItsArchiveAgainstTheBase() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("heed-ledger-git-\(UUID())").path
        defer { try? FileManager.default.removeItem(atPath: base) }
        func git(_ args: [String]) async throws {
            _ = try await ProcessRunner.output("git", ["-C", base] + args, caller: "test")
        }
        try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        try "a\n".write(toFile: base + "/a.txt", atomically: true, encoding: .utf8)
        for args in [
            ["init", "-q", "-b", "main"],
            ["config", "user.email", "t@t"],
            ["config", "user.name", "t"],
            ["add", "."],
            ["commit", "-qm", "base"],
            ["checkout", "-qb", "spike"],
        ] {
            try await git(args)
        }
        try "a\nb\nc\n".write(toFile: base + "/a.txt", atomically: true, encoding: .utf8)
        try "new\n".write(toFile: base + "/b.txt", atomically: true, encoding: .utf8)
        try await git(["add", "."])
        try await git(["commit", "-qm", "Validate anchors"])
        let read = try #require(await LedgerGit.read(path: base, tip: "spike", base: "main"))
        #expect(read.log.hasSuffix("Validate anchors"))
        #expect(read.diff == DiffStat(files: 2, added: 3, removed: 0))
        #expect(read.files == ["a.txt", "b.txt"])
        #expect(read.text.contains("Diff: +3 −0 · 2 files"))
        #expect(await LedgerGit.read(path: base, tip: "gone", base: "main") == nil)
    }

    @Test func filesAreMostChangedFirst() {
        #expect(LedgerGit.files("1\t1\tsmall.txt\n10\t2\tbig.swift\n-\t-\timage.png") == [
            "big.swift", "small.txt", "image.png",
        ])
    }
}

struct LedgerFixtureTests {
    @Test func theFakeWorldsLedgerIsItsSessions() {
        let domain = Fixtures.main
        let known = Set(domain.sessions.map(\.id) + domain.history.map(\.id))
        for entry in Fixtures.ledger {
            #expect(known.contains(entry.id), "\(entry.id) is not in the fake world")
        }
    }

    @Test func anEntryHasAMenu() {
        let names = ContextMenus.ledger(id: "s", title: "t", reopenable: true, onGitHub: true).compactMap {
            if case let .item(item) = $0 { item.command.name } else { nil }
        }
        #expect(names == ["ledger.summarize", "ledger.edit", "history.reopen", "open.repo", "history.ledger"])
    }
}

struct LedgerFixtureConsistencyTests {
    @Test func listedFilesMatchTheDiff() {
        for entry in Fixtures.ledger where !entry.files.isEmpty {
            #expect(entry.files.count == min(entry.diff?.files ?? 0, Ledger.fileLimit), "\(entry.id)")
        }
    }
}
