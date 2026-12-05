import Foundation
@testable import HeedCore
import Testing

/// The row card's content and the policy that opens and closes it.
struct RowCardTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }
    private let repo = Repo(org: "acme", name: "docs-toolkit")

    private func session(activity: String = "Running the test suite · 2m", prompt: String = "Fix it") -> Session {
        var s = Session(
            title: "Modernise", prompt: prompt, repos: [repo, Repo(org: "acme", name: "ingest")], branch: "b",
            agent: "claude", state: ObservedState(.working), activity: activity,
            lastActivity: Date(timeIntervalSince1970: 1_000_000 - 130)
        )
        s.shortID = "wu"
        return s
    }

    // MARK: Content

    @Test func theCardNamesWhatTheAgentIsDoingAndHowLong() {
        let card = RowCard.of(session(), summary: " Moves the transport ", pips: [], now: t0)
        #expect(card.doing == "Running the test suite")
        #expect(card.doingAge == "2m")
        #expect(card.summary == "Moves the transport")
        #expect(card.repo == "docs-toolkit")
        #expect(card.moreRepos == 1)
        #expect(card.shortID == "wu")
    }

    @Test func noActivityMeansNoDoingLine() {
        let card = RowCard.of(session(activity: "  "), summary: "  ", pips: [], now: t0)
        #expect(card.doing == nil)
        #expect(card.doingAge == nil)
        #expect(card.summary == nil)
    }

    private func asking(_ state: AgentState, reason: String?, last: String? = nil) -> Session {
        var s = session(activity: "\(state.rawValue) · \(reason ?? "")")
        s.state = ObservedState(state, reason: reason)
        s.lastMessage = last
        return s
    }

    @Test func aPermissionRequestLeadsWithItsCommand() {
        let s = asking(.blocked, reason: "Bash(dotnet publish -c Release)")
        let card = RowCard.of(s, summary: nil, pips: [], now: t0, command: "dotnet publish -c Release")
        #expect(card.ask == RowCard.Ask(kind: .permission, text: "dotnet publish -c Release"))
        #expect(card.ask?.label == "Wants to run")
        #expect(card.doing == "Waiting for you")
        // Without the queue's command, the tool call the hook reported.
        #expect(RowCard.of(s, summary: nil, pips: [], now: t0).ask?.text == "Bash(dotnet publish -c Release)")
    }

    @Test func aQuestionLeadsWithTheAgentsWordsCutToTheirEnd() {
        let short = asking(.asking, reason: TurnEnd.question, last: "Keep the old snapshots, or replace them?")
        #expect(RowCard.of(short, summary: nil, pips: [], now: t0).ask
            == RowCard.Ask(kind: .question, text: "Keep the old snapshots, or replace them?"))
        let long = asking(
            .asking,
            reason: TurnEnd.question,
            last: String(repeating: "word ", count: 200) + "Which one?"
        )
        let ask = RowCard.of(long, summary: nil, pips: [], now: t0).ask
        #expect(ask?.label == "Asked a question")
        #expect(ask?.text.hasPrefix("…") == true && ask?.text.hasSuffix("Which one?") == true)
        #expect((ask?.text.count ?? 0) <= RowCard.questionBudget + 1)
        // A dialog's own message is the question when there is no turn end.
        let dialog = asking(.asking, reason: "Which database?", last: "old words")
        #expect(RowCard.of(dialog, summary: nil, pips: [], now: t0).ask?.text == "Which database?")
    }

    @Test func noAskWhenNothingIsAskedOrNothingIsKnown() {
        #expect(RowCard.of(session(), summary: nil, pips: [], now: t0).ask == nil)
        #expect(RowCard.of(session(), summary: nil, pips: [], now: t0).doing == "Running the test suite")
        #expect(RowCard.of(asking(.asking, reason: TurnEnd.question), summary: nil, pips: [], now: t0).ask == nil)
        var deaf = asking(.blocked, reason: "Bash(ls)")
        deaf.unheard = Unheard(pane: "p1", reason: .noToken, firstSeen: t0)
        #expect(RowCard.of(deaf, summary: nil, pips: [], now: t0).ask == nil)
    }

    @Test func agesAreShort() {
        #expect(RowCard.age(since: at(-20), now: t0) == "now")
        #expect(RowCard.age(since: at(-120), now: t0) == "2m")
        #expect(RowCard.age(since: at(-3 * 3600), now: t0) == "3h")
        #expect(RowCard.age(since: at(-2 * 86400), now: t0) == "2d")
    }

    @Test func aPromptKeepsItsChipsAndCutsItsWords() {
        let long = String(repeating: "word ", count: 80)
        let tokens = RowCard.excerpt("https://github.com/acme/docs-toolkit/issues/254 \(long)")
        guard case .issue = tokens.first else {
            Issue.record("the link leads as a chip")
            return
        }
        guard case let .text(text)? = tokens.last else {
            Issue.record("words follow")
            return
        }
        #expect(text.hasSuffix("…"))
        #expect(text.count <= RowCard.promptBudget + 1)
        #expect(RowCard.excerpt("Fix it") == [.text("Fix it")])
        #expect(RowCard.excerpt("   ").isEmpty)
    }

    // MARK: Policy

    @Test func aHoverShowsOnlyAfterItRests() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        #expect(p.tick(at: at(RowCardPolicy.delay - 0.01), blocked: false) == nil)
        #expect(p.tick(at: at(RowCardPolicy.delay), blocked: false) == "a")
        #expect(p.wait(at: at(1)) == nil)
    }

    @Test func movingToAnotherRowBeforeItRestsRestartsTheClock() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        p.hover("b", at: at(0.5))
        #expect(p.tick(at: at(0.7), blocked: false) == nil)
        #expect(p.tick(at: at(0.5 + RowCardPolicy.delay), blocked: false) == "b")
    }

    @Test func movingWhileOneShowsSwapsAtOnce() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        p.tick(at: at(1), blocked: false)
        p.hover("b", at: at(1.1))
        #expect(p.shown == "b")
    }

    @Test func leavingDismissesAndCancels() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        p.tick(at: at(1), blocked: false)
        p.hover(nil, at: at(1.1))
        #expect(p.shown == nil)
        #expect(p.tick(at: at(5), blocked: false) == nil)
    }

    @Test func anyKeyDismissesAndCancelsAPendingHover() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        p.key()
        #expect(p.tick(at: at(5), blocked: false) == nil)
        p.hover("a", at: at(6))
        p.tick(at: at(7), blocked: false)
        #expect(p.shown == "a")
        p.key()
        #expect(p.shown == nil)
    }

    @Test func aModalOrHintBlocksIt() {
        var p = RowCardPolicy()
        p.hover("a", at: at(0))
        #expect(p.tick(at: at(1), blocked: true) == nil)
        #expect(p.tick(at: at(2), blocked: false) == nil)
        p.toggle("a")
        #expect(p.tick(at: at(3), blocked: true) == nil)
        #expect(p.shown == nil)
    }

    @Test func theKeyboardOpensAtOnceAndTogglesOff() {
        var p = RowCardPolicy()
        p.toggle("a")
        #expect(p.tick(at: at(0), blocked: false) == "a")
        p.toggle("a")
        #expect(p.shown == nil)
        p.toggle("a")
        p.toggle("b")
        #expect(p.shown == "b")
    }

    @Test func theTimerKnowsHowLongToWait() {
        var p = RowCardPolicy()
        #expect(p.wait(at: at(0)) == nil)
        p.hover("a", at: at(0))
        #expect(abs((p.wait(at: at(0.2)) ?? 0) - (RowCardPolicy.delay - 0.2)) < 0.0001)
    }

    /// The footer names commands, so each hint reads the key the command is bound to in Sessions.
    @Test func footerHintsAreBoundCommandsWithTheirRealKeys() {
        let built = Keymaps.build()
        let label = { (command: String) in
            KeyLabels.label(for: command, keymaps: built.keymaps, scoped: built.scoped, scope: "sessions")?.text
        }
        for entry in RowCard.keys {
            #expect(label(entry.command) != nil, "\(entry.command) has no key")
        }
        let shown = Dictionary(uniqueKeysWithValues: RowCard.keys.map { ($0.word, label($0.command)) })
        #expect(shown["pin"] == "m")
        #expect(shown["select"] == "v")
        #expect(shown["open"] == "↩")
        #expect(shown["PRs"] == "zP")
        #expect(shown["repos"] == "zB")
    }
}
