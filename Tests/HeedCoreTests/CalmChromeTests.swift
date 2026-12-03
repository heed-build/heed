@testable import HeedCore
import Testing

struct StatusCardTests {
    @Test func theOrdinaryCardNamesTheRevealKeyAndHelp() {
        let hints = StatusCard.hints(mode: .normal)
        #expect(hints.map { StatusCard.text($0) } == ["F keys", "? help"])
        #expect(hints.map(\.command) == ["mode.hint", "overlay.help"])
    }

    @Test func aReboundKeyShowsAsBound() {
        let hints = StatusCard.hints(mode: .normal, keys: .init(reveal: "gf", help: "<D-/>"))
        #expect(hints.map { StatusCard.text($0) } == ["gf keys", "<D-/> help"])
    }

    @Test(arguments: Mode.allCases)
    func noModeShowsMoreThanTwoHints(_ mode: Mode) {
        #expect(StatusCard.hints(mode: mode).count <= StatusCard.maxHints)
        #expect(StatusCard.hints(mode: mode, filtering: true).count <= StatusCard.maxHints)
    }

    @Test func insertSaysHowToLeave() {
        let hints = StatusCard.hints(mode: .insert, keys: .init(insertEscape: "⇧⎋"))
        #expect(hints.map { StatusCard.text($0) } == ["⇧⎋ to leave"])
    }

    @Test func hintModeSaysLabelsOrKeysAndHowToLeave() {
        let hints = StatusCard.hints(mode: .hint)
        #expect(hints.map { StatusCard.text($0) } == ["type a label or a key", "⎋ cancel"])
    }

    @Test func theFilterLineHasItsOwnPillAndHints() {
        #expect(StatusCard.pill(mode: .normal, filtering: true) == "FILTER")
        #expect(StatusCard.pill(mode: .normal, filtering: false) == "NORMAL")
        #expect(StatusCard.pill(mode: .insert, filtering: true) == "INSERT")
        #expect(StatusCard.hints(mode: .normal, filtering: true).map { StatusCard.text($0) } == ["↩ keep", "⎋ clear"])
    }
}

struct NeedsYouPillTests {
    @Test func nothingWaitingIsNoPill() {
        #expect(NeedsYouPill(blocked: 0, asking: 0, approvals: 0, approvalSessions: 0).isEmpty)
    }

    @Test func blockedAndAskingReadInOneLine() {
        let pill = NeedsYouPill(blocked: 1, asking: 1, approvals: 0, approvalSessions: 0)
        #expect(pill.text() == "1 blocked · 1 asking")
        #expect(pill.text(compact: true) == "1 · 1")
        #expect(pill.command == "session.attention")
    }

    @Test func sessionsWaitingOnAnApprovalAreNotCountedTwice() {
        let pill = NeedsYouPill(blocked: 3, asking: 0, approvals: 2, approvalSessions: 2)
        #expect(pill.text() == "1 blocked · 2 approvals")
    }

    @Test func onlyApprovalsOpensTheApprovals() {
        let pill = NeedsYouPill(blocked: 1, asking: 0, approvals: 1, approvalSessions: 1)
        #expect(pill.text() == "1 approval")
        #expect(pill.command == "approvals.open")
    }
}

struct HintTypingTests {
    private let labels = HintLabels.generate(count: 5) // a s d f g

    @Test func aLabelJumpsWhateverItsCase() {
        #expect(HintTyping.type("d", typed: "", thenInsert: false, labels: labels) == .jump(
            label: "d",
            thenInsert: false
        ))
    }

    @Test func anUppercaseLabelJumpsAndTypes() {
        #expect(HintTyping.type("D", typed: "", thenInsert: false, labels: labels) == .jump(
            label: "d",
            thenInsert: true
        ))
    }

    @Test func aKeyNoLabelUsesIsHandedBackToNormal() {
        #expect(HintTyping.type("j", typed: "", thenInsert: false, labels: labels) == .passThrough)
        #expect(HintTyping.type("G", typed: "", thenInsert: false, labels: Array(labels.prefix(2))) == .passThrough)
    }

    @Test func twoLetterLabelsWaitThenJumpAndRememberTheUppercase() {
        let many = HintLabels.generate(count: 40)
        #expect(HintTyping.type("A", typed: "", thenInsert: false, labels: many) == .wait(typed: "a", thenInsert: true))
        #expect(HintTyping.type("s", typed: "a", thenInsert: true, labels: many) == .jump(
            label: "as",
            thenInsert: true
        ))
    }

    @Test func aWrongSecondLetterLeavesWithoutRunningIt() {
        let many = HintLabels.generate(count: 40)
        #expect(HintTyping.type("!", typed: "a", thenInsert: false, labels: many) == .leave)
    }
}
