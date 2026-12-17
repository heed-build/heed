import Foundation
@testable import HeedCore
import Testing

/// What stops an agent on a limit, said in its own words (`LimitSignals`), when heed offers a handover for it, and
/// which agents the picker lists as able to start.
struct HandoverDetectionTests {
    // MARK: The table

    @Test func everyRulesOwnExampleIsRecognisedAsItsKind() {
        for rule in LimitSignals.table {
            let agent = rule.agent == "*" ? "someone" : rule.agent
            let found = LimitSignals.detect(agent: agent, in: rule.example)
            #expect(found != nil, "\(rule.agent): “\(rule.example)” is not recognised")
            #expect(
                found.map { $0.kind >= rule.kind } == true,
                "\(rule.agent): “\(rule.example)” reads weaker than \(rule.kind)"
            )
        }
    }

    @Test(arguments: [
        ("claude", "You've hit your session limit · resets 6:20pm (Europe/Amsterdam)", LimitSignal.Kind.usage),
        ("claude", "5-hour limit reached ∙ resets 3pm", .usage),
        ("claude", "Claude AI usage limit reached|1760000000", .usage),
        ("claude", "Credit balance is too low", .quota),
        ("claude", "API Error: 429 rate_limit_error", .rate),
        ("codex", "You've hit your usage limit. Upgrade to Pro, or try again at 3:42 PM.", .usage),
        ("codex", "stream error: exceeded retry limit, last status: 429 Too Many Requests", .rate),
        ("codex", "You exceeded your current quota, please check your plan and billing details.", .quota),
        ("gemini", "Quota exceeded for quota metric 'Gemini 2.5 Pro Requests'", .quota),
        ("opencode", "insufficient_quota", .quota),
        ("cursor", "You've hit your usage limit", .usage),
        ("pi", "429 rate limit", .rate),
    ])
    func eachAgentsWordsAreClassified(agent: String, line: String, kind: LimitSignal.Kind) {
        #expect(LimitSignals.detect(agent: agent, in: line)?.kind == kind)
    }

    @Test func ordinaryOutputIsNotALimit() {
        for text in ["Running 429 tests", "all green", "", "the rate of change is limited by IO", "limit = 10"] {
            #expect(LimitSignals.detect(agent: "claude", in: text)?.kind.worthOffering != true, "“\(text)”")
        }
        // Another agent's wording is not this agent's.
        #expect(LimitSignals.detect(agent: "codex", in: "You've hit your session limit")?.kind != .usage)
    }

    @Test func theResetIsReadAndTheLineIsTrimmedOfTerminalNoise() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let found = try #require(LimitSignals.detect(
            agent: "claude", in: "\u{1B}[31mYou've hit your session limit · resets 6:20pm (UTC)\u{1B}[0m\nmore",
            now: now
        ))
        #expect(found.line == "You've hit your session limit · resets 6:20pm (UTC)")
        #expect(found.resetsAt != nil)
    }

    @Test func theStrongestKindWinsAndOnlyTheTailIsRead() {
        let text = "429 rate limit\nYou've hit your session limit\nok"
        #expect(LimitSignals.detect(agent: "claude", in: text)?.kind == .usage)
        let old = "You've hit your session limit\n" + String(repeating: "fine\n", count: 60)
        #expect(LimitSignals.detect(agent: "claude", in: old) == nil)
    }

    // MARK: The offer

    private func session(
        agent: String = "claude",
        state: ObservedState = ObservedState(.limited, reason: "rate limited")
    ) -> Session {
        Session(title: "t", repos: [Repo(org: "o", name: "r")], branch: "b", agent: agent, state: state)
    }

    private let codex = [HandoverChoice(agent: "codex", available: true)]

    @Test func aReportedLimitOffersTheFirstAgentThatCanStart() throws {
        let offer = try #require(HandoverOffer.offer(
            session: session(), enabled: true, evidence: .init(), choices: codex
        ))
        #expect(offer.suggested == "codex")
        #expect(offer.headline == "claude is rate limited")
        let usage = try #require(HandoverOffer.offer(
            session: session(state: ObservedState(.done)), enabled: true,
            evidence: .init(screen: "You've hit your session limit · resets 6:20pm"), choices: codex
        ))
        #expect(usage.headline == "claude ran out")
        #expect(usage.detail?.hasPrefix("resets ") == true)
    }

    @Test func nothingIsOfferedWhenItIsOffWorkingHandedOverParkedAShellOrNoAgentCanStart() {
        let limited = session()
        #expect(HandoverOffer.offer(session: limited, enabled: false, evidence: .init(), choices: codex) == nil)
        #expect(HandoverOffer.offer(
            session: session(state: ObservedState(.working)),
            enabled: true,
            evidence: .init(screen: "usage limit reached"),
            choices: codex
        ) == nil)
        var done = limited
        done.handover = HandoverLink(to: .init(sessionID: "n", agent: "codex", title: "t", at: Date()))
        #expect(HandoverOffer.offer(session: done, enabled: true, evidence: .init(), choices: codex) == nil)
        var parked = limited
        parked.parked = true
        #expect(HandoverOffer.offer(session: parked, enabled: true, evidence: .init(), choices: codex) == nil)
        #expect(HandoverOffer
            .offer(session: session(agent: "shell"), enabled: true, evidence: .init(), choices: codex) == nil)
        #expect(HandoverOffer.offer(
            session: limited,
            enabled: true,
            evidence: .init(),
            choices: [HandoverChoice(agent: "codex", available: false, note: "not installed")]
        ) == nil)
    }

    @Test func aPassingRateLimitOnTheScreenOrALongMessageAboutOneIsNotAStop() {
        let idle = session(state: ObservedState(.idle))
        #expect(HandoverOffer.signal(for: idle, evidence: .init(screen: "API Error: 429 rate_limit_error")) == nil)
        var talking = session(state: ObservedState(.done))
        talking.lastMessage = String(repeating: "I added a usage limit reached banner. ", count: 20)
        #expect(HandoverOffer.signal(for: talking, evidence: .init()) == nil)
        talking.lastMessage = "Claude AI usage limit reached|1760000000"
        #expect(HandoverOffer.signal(for: talking, evidence: .init())?.kind == .usage)
    }

    // MARK: The picker's agents

    private func agents() -> [AgentProfile] { AgentProfile.builtIn }

    private func status(_ name: String, _ login: LLMAgentStatus.Login) -> LLMAgentStatus {
        LLMAgentStatus(name: name, command: name, path: nil, login: login, detectedModel: nil, checkedAt: Date())
    }

    @Test func availabilityFollowsDetectionAndUnavailableAgentsSayWhy() {
        let choices = HandoverChoices.choices(
            current: "claude", agents: agents() + [AgentProfile(name: "shell", command: "zsh")],
            statuses: [
                status("codex", .loggedIn),
                status("gemini", .loggedOut),
                status("cursor", .notInstalled),
                status("pi", .unknown),
            ],
            limited: ["codex": Date?.none]
        )
        #expect(!choices.map(\.agent).contains("claude") && !choices.map(\.agent).contains("shell"))
        let byName = Dictionary(uniqueKeysWithValues: choices.map { ($0.agent, $0) })
        #expect(byName["codex"]?.available == true && byName["codex"]?.note == "rate limited")
        #expect(byName["gemini"]?.available == false && byName["gemini"]?.note == "logged out")
        #expect(byName["cursor"]?.available == false && byName["cursor"]?.note == "not installed")
        #expect(byName["pi"]?.available == true)
        // opencode was never checked: it can be picked.
        #expect(byName["opencode"]?.available == true)
        // Agents that can start come first.
        let firstUnavailable = choices.firstIndex { !$0.available } ?? choices.count
        #expect(choices[firstUnavailable...].allSatisfy { !$0.available })
        #expect(byName["codex"]?.readsHistory == true && byName["pi"]?.readsHistory == false)
        // A limited agent is not the one suggested while another can start.
        #expect(HandoverChoices.suggested(choices) != "codex")
    }

    @Test func theFormMovesPicksAndRefusesWhatCannotStart() {
        let choices = [
            HandoverChoice(agent: "codex", available: true), HandoverChoice(
                agent: "gemini",
                available: false,
                note: "logged out"
            ),
        ]
        var form = HandoverForm(sessionID: "s", from: "claude", title: "t", choices: choices)
        #expect(form.handle(KeyStroke("CR")) == .start(agent: "codex", note: ""))
        #expect(form.handle(KeyStroke("j")) == .handled)
        #expect(form.handle(KeyStroke("CR")) == .refused("gemini: logged out"))
        // Reading or copying the brief needs no agent that can start.
        #expect(form.handle(KeyStroke("p")) == .preview(agent: "gemini", note: ""))
        #expect(form.handle(KeyStroke("y")) == .copy(agent: "gemini", note: ""))
        #expect(form.handle(KeyStroke("k")) == .handled)
        #expect(form.handle(KeyStroke("Tab")) == .handled)
        #expect(form.focus == .note)
        for key in "go slow" {
            _ = form.handle(KeyStroke(String(key)))
        }
        #expect(form.handle(KeyStroke("CR")) == .start(agent: "codex", note: "go slow"))
        #expect(form.handle(.escape) == .handled && form.focus == .agents)
        #expect(form.handle(.escape) == .cancel)
        #expect(HandoverForm(sessionID: "s", from: "c", title: "t", choices: choices, preferred: "gemini").current?
            .agent == "codex")
    }
}
