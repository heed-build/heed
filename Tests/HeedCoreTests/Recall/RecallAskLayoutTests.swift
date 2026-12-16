@testable import HeedCore
import Testing

@Suite("Recall's Ask layout and motion")
struct RecallAskLayoutTests {
    @Test("empty, then sent, then answered")
    func phases() {
        #expect(RecallAskPhase(turns: 0, answered: false) == .empty)
        #expect(RecallAskPhase(turns: 1, answered: false) == .sent)
        #expect(RecallAskPhase(turns: 2, answered: true) == .answered)
    }

    @Test("empty: centred, no Evidence column, heading and chips shown")
    func emptyLayout() {
        let phase = RecallAskPhase.empty
        #expect(!phase.composerDocked)
        #expect(!phase.evidenceOpen)
        #expect(phase.headingShown)
        #expect(phase.chipsShown)
    }

    @Test("the first send docks the composer, opens Evidence and drops the heading and chips", arguments: [
        RecallAskPhase.sent, .answered,
    ])
    func sentLayout(phase: RecallAskPhase) {
        #expect(phase.composerDocked)
        #expect(phase.evidenceOpen)
        #expect(!phase.headingShown)
        #expect(!phase.chipsShown)
    }

    @Test("the chips fade to 35% on the first key and are back when the box is empty")
    func chipsFade() {
        #expect(RecallAskPhase.empty.chipsOpacity(typed: nil) == 1)
        #expect(RecallAskPhase.empty.chipsOpacity(typed: "") == 1)
        #expect(RecallAskPhase.empty.chipsOpacity(typed: "W") == 0.35)
    }

    @Test("the motion constants are the design's")
    func constants() {
        #expect(RecallMotion.composerSpringDuration == 0.35)
        #expect(RecallMotion.composerSpringBounce == 0.1)
        #expect(RecallMotion.headingFade == 0.15)
        #expect(RecallMotion.headingRise == 14)
        #expect(RecallMotion.evidenceWidth == 340)
        #expect(RecallMotion.evidenceDuration == 0.3)
        #expect(RecallMotion.evidenceDelay == 0.08)
        #expect(RecallMotion.bubbleDuration == 0.2)
        #expect(RecallMotion.cardFade == 0.2)
        #expect(RecallMotion.reducedCrossfade == 0.15)
        #expect(RecallMotion.cardDelay(index: 0) == 0)
        #expect(abs(RecallMotion.cardDelay(index: 3) - 0.12) < 1e-9)
    }

    @Test("up to three example prompts, from the components")
    func examples() {
        let three = RecallExamples.questions(components: ["docs-builder", "ecs-dotnet", "nullable", "more"])
        #expect(three == [
            "Why does docs-builder work this way?", "What changed since last week?",
            "What is still open on ecs-dotnet?",
        ])
        #expect(RecallExamples.questions(components: []) == ["What changed since last week?"])
        #expect(RecallExamples.questions(components: ["a", "b", "c"]).count <= RecallExamples.limit)
    }
}
