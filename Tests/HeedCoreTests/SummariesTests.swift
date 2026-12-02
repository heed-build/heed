import Foundation
@testable import HeedCore
import Testing

struct SummariesTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let docs = Repo(org: "acme", name: "docs")

    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    private func comment(_ id: String, _ login: String, _ minutes: Double, _ text: String = "") -> ThreadComment {
        ThreadComment(
            id: id, author: ThreadAuthor(login: login), createdAt: ago(minutes),
            bodyHTML: "<p>\(text.isEmpty ? id : text)</p>"
        )
    }

    private func thread(_ comments: [ThreadComment], state: String = "OPEN") -> ThreadConversation {
        ThreadConversation(
            repo: docs, number: 41, kind: .pr, title: "Validate links", url: "https://github.com/acme/docs/pull/41",
            state: state, author: ThreadAuthor(login: "maria"), createdAt: ago(600),
            bodyHTML: "<p>Validates <code>every</code> link &amp; anchor.</p>", comments: comments, fetchedAt: now
        )
    }

    private func summary(
        covers minutes: Double, since: Double? = 60, state: String = "open", written: Double = 1
    ) -> CatchUpSummary {
        CatchUpSummary(
            text: "- Asks one thing.\n- Checks pass.", since: since.map(ago), coversUpTo: ago(minutes), count: 1,
            state: state, writtenAt: ago(written), agent: "claude", model: "haiku"
        )
    }

    // MARK: Your own comments are seen

    @Test func yourOwnCommentIsNotNewAndNeitherIsWhatCameBefore() {
        let comments = [comment("a", "maria", 30), comment("b", "you", 20), comment("c", "maria", 4)]
        // Looked 25 minutes ago, then answered at 20: only Maria's later comment is new.
        let fold = ThreadFold.compute(comments, seenAt: ago(25), viewer: "You")
        #expect(fold == ThreadFold(folded: 2, divider: 2, newCount: 1))
        // Without the viewer, your answer counted as new (the bug).
        #expect(ThreadFold.compute(comments, seenAt: ago(25)).newCount == 2)
        // Never looked in heed, but you answered on GitHub: what came before your answer is read.
        #expect(ThreadFold.compute(comments, seenAt: nil, viewer: "you") == ThreadFold(
            folded: 2,
            divider: 2,
            newCount: 1
        ))
        // Your answer last: nothing is new.
        let answered = [comment("a", "maria", 30), comment("b", "you", 2)]
        #expect(ThreadFold.compute(answered, seenAt: ago(60), viewer: "you").newCount == 0)
    }

    @Test func aFailureWaitsForItsTimeOrANewUpdate() {
        let limited = SummaryFailure(
            kind: .rateLimited, text: "", until: now.addingTimeInterval(60), at: ago(1), forUpdate: ago(30)
        )
        #expect(!limited.mayRetry(updatedAt: ago(30), now: now, backoff: 600))
        // The thread changed since it failed: try again.
        #expect(limited.mayRetry(updatedAt: ago(2), now: now, backoff: 600))
        // No time named: after the back-off (10 minutes here).
        let failed = SummaryFailure(kind: .failed, text: "", at: ago(5), forUpdate: ago(30))
        #expect(!failed.mayRetry(updatedAt: ago(30), now: now, backoff: 600))
        let older = SummaryFailure(kind: .failed, text: "", at: ago(11), forUpdate: ago(30))
        #expect(older.mayRetry(updatedAt: ago(30), now: now, backoff: 600))
    }

    @Test func theBudgetIsWhatTheDayLeavesLessAReserve() {
        var settings = LLMSettings()
        settings.dailyCalls = 100
        settings.dailyDollars = 1
        let spent: [String: (calls: Int, dollars: Double)] = ["claude": (85, 0.2), "codex": (10, 1.5)]
        // claude has 15 left, codex is past its dollars: 15 less the reserve of 10.
        #expect(SummaryQueue.budget(settings: settings, spent: spent, agents: ["claude", "codex"]) == 5)
        // Never more than one run's worth.
        #expect(SummaryQueue.budget(settings: settings, spent: [:], agents: ["claude", "codex"]) == 25)
        settings.agent = "codex"
        #expect(SummaryQueue.budget(settings: settings, spent: spent, agents: ["claude", "codex"]) == 0)
        settings.agent = nil
        settings.enabled = false
        #expect(SummaryQueue.budget(settings: settings, spent: [:], agents: ["claude"]) == 0)
    }

    @Test func progressSaysWhichOfHowMany() {
        #expect(SummaryProgress(total: 5, done: 1).text == "summarizing 2 of 5")
        #expect(SummaryProgress(total: 5, done: 5).text == "summarizing 5 of 5")
    }

    // MARK: The runner's reasons

    @Test func aFailureSaysTheRunnersReason() throws {
        let limited = try #require(SummaryFailure.of(
            LLMError.noAgent(reasons: ["codex: not logged in", "claude: rate limited until 14:10"]), at: now,
            forUpdate: now
        ))
        #expect(limited.kind == .rateLimited)
        #expect(limited.text == "claude rate limited until 14:10")
        #expect(limited.until.map { AgentUsage.clock($0) } == "14:10")

        let out = SummaryFailure.of(LLMError.noAgent(reasons: ["claude: not logged in"]), at: now, forUpdate: now)
        #expect(out?.kind == .loggedOut && out?.text == "claude not logged in")

        let until = now.addingTimeInterval(3600)
        let budget = SummaryFailure.of(
            LLMError.overBudget(until: until, reasons: ["claude: daily cap of 100 calls reached"]), at: now,
            forUpdate: now
        )
        #expect(budget?.kind == .budget && budget?.until == until)
        #expect(budget?.text.hasPrefix("claude daily cap of 100 calls reached, until") == true)

        let timeout = SummaryFailure.of(
            LLMError.failed(reasons: ["claude: timed out after 120.0 seconds"]), at: now, forUpdate: now
        )
        #expect(timeout?.kind == .timeout)
        #expect(SummaryFailure.of(LLMError.failed(reasons: ["claude: exit 1"]), at: now, forUpdate: now)?.kind
            == .failed)
        // Model calls off is the off state, not a failure.
        #expect(SummaryFailure.of(LLMError.disabled, at: now, forUpdate: now) == nil)
        // The thread did not load.
        struct Gone: Error {}
        #expect(SummaryFailure.of(Gone(), at: now, forUpdate: now)?.kind == .thread)
    }

    // MARK: The card

    @Test func theCardIsAlwaysOneState() {
        let written = summary(covers: 10, written: 5)
        func state(
            _ summary: CatchUpSummary? = nil, _ freshness: CatchUpFreshness = .missing, run: SummaryRun? = nil,
            failure: SummaryFailure? = nil, mode: AttentionSummaryMode = .ahead, modelCalls: Bool = true
        ) -> SummaryCardState {
            SummaryCardState.of(
                summary: summary, freshness: freshness, run: run, failure: failure, mode: mode, modelCalls: modelCalls
            )
        }
        #expect(state(written, .upToDate, modelCalls: false) == .off(.modelCalls))
        #expect(state(written, .upToDate, mode: .off) == .off(.summaries))
        #expect(SummaryCardState.Off.modelCalls.command == "settings.open model-calls")
        let run = SummaryRun(startedAt: ago(0.05), agent: "claude", model: "haiku")
        #expect(state(written, .upToDate, run: run) == .summarizing(run, previous: written))
        #expect(state(written, .upToDate, run: run).line(now: now) == "claude haiku, started 3 s ago")
        let failure = SummaryFailure(
            kind: .rateLimited,
            text: "claude rate limited until 14:10",
            at: ago(1),
            forUpdate: ago(5)
        )
        #expect(state(written, .upToDate, failure: failure) == .failed(failure, previous: written))
        #expect(state(written, .upToDate, failure: failure).line(now: now) == "claude rate limited until 14:10")
        #expect(state(written, .upToDate) == .upToDate(written))
        #expect(state(written, .upToDate).line(now: now) == "written for the 1 new comment")
        let stale = state(written, .stale(new: 2, stateChanged: false))
        #expect(stale.chip == "stale · 2 new")
        #expect(state(nil, .missing) == .summarizing(nil, previous: nil))
        #expect(written.lines == ["Asks one thing.", "Checks pass."])
        #expect(written.firstLine == "Asks one thing.")
    }

    // MARK: Text

    @Test func htmlBecomesPlainText() {
        let html = "<p>Hi <code>a&lt;b</code> &amp; more</p><ul><li>one</li><li>two</li></ul><br><p></p><p>end</p>"
        #expect(ThreadText.plain(html) == "Hi a<b & more\n- one\n- two\n\nend")
    }
}
