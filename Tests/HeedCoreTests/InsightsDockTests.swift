import Foundation
@testable import HeedCore
import Testing

/// The docks of Insights and Recall (boards review3 sections 4, 6 and 7): each page's actions are named commands on
/// the keymap's real keys, laid out by count, locked rather than dropped when they cannot run; and the views are built
/// from the shared stack and dock, with no page title over the filter row.
struct InsightsDockTests {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The key a command has in `scope`'s own map, else in NORMAL's: what the button's key cap reads.
    private func key(_ command: String, scope: String) -> String? {
        if let own = DefaultKeys.scoped[scope]?.first(where: { $0.1 == command }) { return own.0 }
        return DefaultKeys.normal.first(where: { $0.1 == command })?.0
    }

    private func keys(_ actions: [DockAction], scope: String) -> [String?] {
        actions.map { key($0.command, scope: scope) }
    }

    private func shape(_ actions: [DockAction]) -> [Int] { ActionsDockLayout.plan(actions).rows.map(\.count) }

    // MARK: The actions

    @Test func historyIsReopenNewFromPromptPRAndEveryEventAsATwoByTwoOnRealKeys() {
        let actions = InsightsDock.history(isChat: false, hasPR: true, everyEvent: false)
        #expect(actions.map(\.label) == ["Reopen", "New from prompt", "PR", "Every event"])
        #expect(shape(actions) == [2, 2])
        #expect(keys(actions, scope: "history") == ["R", "O", "gB", "e"])
        #expect(InsightsDock.history(isChat: true, hasPR: true, everyEvent: false)[1].label == "New chat")
        #expect(InsightsDock.history(isChat: false, hasPR: true, everyEvent: true)[3].label == "Fold into work")
        // PR is locked exactly when the work has none; the other three never are.
        #expect(InsightsDock.history(isChat: false, hasPR: false, everyEvent: false).map(\.isLocked) == [
            false, false, true, false,
        ])
        #expect(actions.allSatisfy { !$0.isLocked })
        #expect(InsightsDock.event(everyEvent: false).map(\.command) == ["history.events"])
    }

    @Test func theLedgerIsWriteAgainEditReopenAndListAndReopenLocksWhenTheSessionIsGone() {
        let actions = InsightsDock.ledger(writing: false, reopenable: true)
        #expect(actions.map(\.label) == ["Write again", "Edit", "Reopen", "Dashboard"])
        #expect(shape(actions) == [2, 2])
        #expect(keys(actions, scope: "ledger") == ["S", "E", "R", "L"])
        #expect(InsightsDock.ledger(writing: true, reopenable: true)[0].label == "Writing…")
        #expect(InsightsDock.ledger(writing: false, reopenable: false).map(\.isLocked) == [false, false, true, false])
    }

    @Test func recallIsOpenSessionAndOutdatedOrWrongWithEachLockedWhenItCannotRun() {
        let actions = InsightsDock.recall(hasSession: true, correctable: true)
        #expect(actions.map(\.label) == ["Open session", "Outdated or wrong?"])
        #expect(shape(actions) == [2])
        #expect(keys(actions, scope: "recall") == ["s", "X"])
        #expect(InsightsDock.recall(hasSession: false, correctable: true).map(\.isLocked) == [true, false])
        #expect(InsightsDock.recall(hasSession: true, correctable: false).map(\.isLocked) == [false, true])
        #expect(InsightsDock.recall(hasSession: false, correctable: false).allSatisfy { $0.locked?.isEmpty == false })
    }

    @Test func theOtherPagesUseTheirOwnRealCommandsAndNoKeyIsInvented() {
        let mindmap = InsightsDock.mindmap(hasEntry: true, isWork: false)
        #expect(mindmap.map(\.label) == ["Open", "Start work here", "Make a goal"])
        #expect(shape(mindmap) == [3])
        #expect(keys(mindmap, scope: "mindmap") == ["<CR>", "s", "n"])
        #expect(InsightsDock.mindmap(hasEntry: false, isWork: true).map(\.isLocked) == [true, false, true])

        let standup = InsightsDock.standup()
        #expect(shape(standup) == [2, 2])
        #expect(keys(standup, scope: "standup") == ["y", "Y", "t", "S"])

        let audit = InsightsDock.audit(hasSession: true, hasURL: true)
        #expect(shape(audit) == [3])
        #expect(keys(audit, scope: "audit") == ["<CR>", "gB", "<Tab>"])
        #expect(InsightsDock.audit(hasSession: false, hasURL: false).map(\.isLocked) == [true, true, false])

        let call = InsightsDock.call()
        #expect(shape(call) == [2])
        #expect(keys(call, scope: "log") == ["y", "c"])
    }

    @Test func aGrantsRevokeIsItsOwnRedRowUnderAHairlineAndOnlyWhenItCanBeTakenBack() {
        let plan = ActionsDockLayout.plan(InsightsDock.grant(canRevoke: true, failedBefore: false))
        #expect(plan.rows.map(\.count) == [1] && plan.destructive.map(\.command) == ["audit.revoke"] && plan.hairline)
        #expect(InsightsDock.grant(canRevoke: true, failedBefore: true).last?.label == "Try again")
        #expect(InsightsDock.grant(canRevoke: false, failedBefore: false).map(\.command) == ["audit.grants"])
    }

    @Test func everyActionIsANamedCommandAndEveryKeyIsInTheKeymapNotTypedByTheDock() {
        let all: [(String, [DockAction])] = [
            ("history", InsightsDock.history(isChat: false, hasPR: true, everyEvent: false)),
            ("ledger", InsightsDock.ledger(writing: false, reopenable: true)),
            ("recall", InsightsDock.recall(hasSession: true, correctable: true)),
            ("mindmap", InsightsDock.mindmap(hasEntry: true, isWork: false)),
            ("standup", InsightsDock.standup()),
            ("audit", InsightsDock.audit(hasSession: true, hasURL: true)),
            ("audit", InsightsDock.grant(canRevoke: true, failedBefore: false)),
            ("log", InsightsDock.call()),
        ]
        for (scope, actions) in all {
            for action in actions {
                #expect(Commands.spec(action.command) != nil, "\(action.command) is not a named command")
                #expect(key(action.command, scope: scope) != nil, "\(action.command) has no key in \(scope)")
            }
        }
    }

    @Test func aTabNamesTheObjectThenItsStateAndNothingElse() {
        #expect(InsightsDock.tab(id: "pa", word: "merged").text == "pa · merged")
        #expect(InsightsDock.tab(id: nil, word: "decision · settled").text == "decision · settled")
        #expect(InsightsDock.tab(id: "", word: "merged").text == "merged")
        #expect(InsightsDock.tab(id: "pa", word: "merged").mark == .none)
    }

    @Test func aRowOfThreeLosesItsGlyphsAndSmallerRowsKeepThem() {
        #expect(ActionsDockLayout.glyphs(inRow: 1) && ActionsDockLayout.glyphs(inRow: 2))
        #expect(!ActionsDockLayout.glyphs(inRow: 3))
    }

    // MARK: The views

    @Test func historyAndTheLedgerHaveNoTitleTheFilterRowFirstAndTheCountInIt() throws {
        for (path, noun) in [("HistoryView", "\"ended\""), ("LedgerView", "\"entr")] {
            let view = try source("Sources/HeedApp/Views/\(path).swift")
            #expect(view.contains("noun: ") && view.contains(noun), "\(path): the count says what it counts")
            #expect(!view.contains(".padding(.top, 14)"), "\(path): the filter row is flush with the rail")
            #expect(!view.contains("pageTitle: ") && !view.contains("PageTitle("), "\(path) has no page title")
        }
        let bar = try source("Sources/HeedApp/Views/FacetFilterBar.swift")
        #expect(bar.contains("widest: \"\\(total) of \\(total)\" + said"))
    }

    @Test func eachPageDrawsItsDockFromTheSharedStackAndHasNoHintRowOfItsOwnForWhatTheDockHolds() throws {
        let history = try source("Sources/HeedApp/Views/HistoryView.swift")
        #expect(history.contains("InsightsDock.history(") && history.contains("InsightsStack("))
        #expect(!history.contains("hint(\"history.reopen\"") && !history.contains("hint(\"history.again\""))
        let ledger = try source("Sources/HeedApp/Views/LedgerView.swift")
        #expect(ledger.contains("InsightsDock.ledger(") && ledger.contains("InsightsStack("))
        #expect(!ledger.contains("keyHint(\"ledger.summarize\"") && !ledger.contains("FlowLayout(spacing: 18"))
        let pages = try source("Sources/HeedApp/Views/RecallPages.swift")
        // Recall draws the same actions inside its content island's Evidence column.
        #expect(pages.contains("InsightsDock.recall(") && pages.contains("func dock(_ actions: [DockAction])"))
        // The evidence's actions are the dock's: the card keeps none of its own once docked.
        #expect(pages.contains("RecallCardView(card: card, org: ui.org, docked: true)"))
        #expect(pages.contains("if !docked {"))
        for (file, call) in [
            ("MindmapView", "InsightsDock.mindmap("), ("StandupView", "InsightsDock.standup()"),
            ("AuditView", "InsightsDock.audit("), ("AuditView", "InsightsDock.grant("),
            ("CallLogView", "InsightsDock.call()"),
        ] {
            let view = try source("Sources/HeedApp/Views/\(file).swift")
            #expect(view.contains(call) && view.contains("DockedIsland("), "\(file) draws its dock")
        }
        // What the dock holds is not also a hint under the content.
        #expect(try !source("Sources/HeedApp/Views/StandupView.swift").contains("KeyHint(\"standup.copy\""))
        #expect(try !source("Sources/HeedApp/Views/CallLogView.swift").contains("KeyHint(\"log.copy\""))
        #expect(try !source("Sources/HeedApp/Views/MindmapView.swift").contains("hint(\"mindmap.session\""))
    }

    @Test func recallsComposerRingsWhileYouTypeAndTheChatIsNotItsOwnSection() throws {
        let pages = try source("Sources/HeedApp/Views/RecallPages.swift")
        let view = try source("Sources/HeedApp/Views/RecallView.swift")
        #expect(view.contains("ring: ui.typing != nil ? Theme.paneActive : nil"))
        #expect(!pages.contains(".section(") && !view.contains(".section("))
    }

    @Test func theStackClampsItsSecondIslandAbovetheDockAndFadesWhereItIsCut() throws {
        let stack = try source("Sources/HeedApp/Views/InsightsStack.swift")
        #expect(stack.contains(".padding(.bottom, InsightsStackLayout.reserve(for: actions))"))
        #expect(stack.contains(".overlay(alignment: .bottom) { dock }"))
        #expect(stack.contains("if overflowing"))
        #expect(InsightsDock.history(isChat: false, hasPR: true, everyEvent: false).count == 4)
        // The room kept for the dock: its tab, its 2 by 2 body (92) and the gap above them.
        #expect(
            ActionsDockLayout.tabHeight + ActionsDockLayout.height(
                plan: ActionsDockLayout.plan(InsightsDock.ledger(writing: false, reopenable: true)), input: false
            ) == 24 + 92
        )
    }
}
