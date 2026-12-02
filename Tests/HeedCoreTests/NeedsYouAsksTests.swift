import Foundation
import Testing

@testable import HeedCore

struct NeedsYouAsksTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ask(_ id: String, _ reason: AskReason, at seconds: Double = 0) -> NeedsYouAsk {
        NeedsYouAsk(id: id, title: id, reason: reason, updatedAt: now.addingTimeInterval(seconds))
    }

    @Test func asksAreListedNewestFirstAndTiesByID() {
        let asks = NeedsYouAsk.ordered([
            ask("b", .goalDone, at: -60), ask("c", .swarmAsk, at: 0), ask("a", .goalBudget, at: 0),
        ])
        #expect(asks.map(\.id) == ["a", "c", "b"])
    }

    @Test func aGoalWithProposalsIsOneAskHoweverManyThereAre() {
        let notice = GoalNotice(goal: "docs", title: "Docs", proposals: 2, at: now)
        let asks = GoalAttention.proposals([notice, GoalNotice(goal: "api", title: "API", proposals: 1, at: now)])
        #expect(asks.map(\.id) == ["goal:docs", "goal:api"])
        #expect(asks[0].title == "Docs: 2 proposals" && asks[1].title == "API: 1 proposal")
        #expect(asks.allSatisfy { $0.reason == .goalProposals })
        #expect(GoalAttention.goal(of: asks[0]) == "docs")
    }

    @Test func aSwarmQuestionAndItsAnswersKeysAreRecognisedByID() {
        let question = ask("goal:g:ask:7", .swarmAsk)
        #expect(GoalAttention.question(of: question)?.goal == "g" && GoalAttention.question(of: question)?
            .question == 7)
        #expect(GoalAttention.question(of: ask("goal:g:swarm", .swarmAsk)) == nil)
        #expect(GoalAttention.isRetarget(ask("goal:g:retarget", .swarmAsk)))
        #expect(!GoalAttention.isRetarget(ask("goal:g:retarget", .goalDone)))
    }

    @Test func everyReasonHasWordsAndACard() {
        for reason in AskReason.allCases {
            #expect(!reason.text.isEmpty)
            #expect(!ask("goal:g", reason).summary.isEmpty)
        }
        #expect(ask("goal:g:ask:1", .swarmAsk).summary.contains("1…9"))
        #expect(ask("goal:g:retarget", .swarmAsk).summary.contains("stacked PR"))
        #expect(ask("goal:g:swarm", .swarmAsk).summary.contains("reached a limit"))
    }

    @Test func onlyASwarmQuestionNotifiesAndItsTimeIsInItsID() throws {
        #expect(Notices.swarmQuestion(ask("goal:g:done", .goalDone)) == nil)
        #expect(Notices.swarmQuestion(ask("goal:g:swarm", .swarmAsk)) == nil)
        let entry = try #require(Notices.swarmQuestion(ask("goal:g:ask:3", .swarmAsk, at: 5)))
        #expect(entry.kind == .ask && entry.state == .asking && entry.session == "ask:goal:g:ask:3")
        #expect(entry.id.hasSuffix("@\(Int(now.timeIntervalSince1970) + 5)"))
        // A reminder moves its time: the same question notifies again, once.
        let later = try #require(Notices.swarmQuestion(ask("goal:g:ask:3", .swarmAsk, at: 600)))
        #expect(later.id != entry.id)
    }

    @Test func swarmQuestionsGatherIntoOneNotificationInNeedsYou() throws {
        var notices = Notices()
        let entries = ["goal:g:ask:1", "goal:g:ask:2"].compactMap { Notices.swarmQuestion(ask($0, .swarmAsk)) }
        notices.sync(.ask, entries, timing: Notices.askTiming, at: now)
        let drained = notices.drain(at: now.addingTimeInterval(Notices.window + 1))
        let notice = try #require(drained)
        guard case .summary = notice else {
            Issue.record("expected a summary, got \(notice)")
            return
        }
        #expect(notice.title == "2 things want you in Needs you")
        #expect(notice.session == "ask:goal:g:ask:1")
    }
}
