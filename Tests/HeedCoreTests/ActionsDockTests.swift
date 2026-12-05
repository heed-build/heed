import Foundation
@testable import HeedCore
import Testing

/// The actions dock: how its buttons lay out by count, where the destructive ones go, how tall it is, what its tab
/// says, and the Sessions dock's actions, which are named commands on their real keys.
struct ActionsDockTests {
    private func actions(_ count: Int) -> [DockAction] {
        (0 ..< count).map { DockAction("A\($0)", glyph: "circle", command: "row.next", arguments: ["\($0)"]) }
    }

    // MARK: Layout by count

    @Test func upToThreeButtonsAreOneRowFourAreTwoByTwoFiveAndSixAreThreeByTwo() {
        #expect((0 ... 8).map(ActionsDockLayout.columns(for:)) == [0, 1, 2, 3, 2, 3, 3, 3, 3])
        func shape(_ count: Int) -> [Int] { ActionsDockLayout.plan(actions(count)).rows.map(\.count) }
        #expect(shape(0) == [])
        #expect(shape(1) == [1])
        #expect(shape(2) == [2])
        #expect(shape(3) == [3])
        #expect(shape(4) == [2, 2])
        #expect(shape(5) == [3, 2])
        #expect(shape(6) == [3, 3])
    }

    @Test func aDestructiveActionIsItsOwnRowUnderAHairlineAndNeverFirst() {
        let remove = DockAction("Remove", glyph: "trash", command: "session.close", destructive: true)
        // Put first by the caller, it still lands below.
        let plan = ActionsDockLayout.plan([remove] + actions(4))
        #expect(plan.rows.map(\.count) == [2, 2])
        #expect(plan.destructive == [remove])
        #expect(plan.hairline)
        #expect(plan.count == 5)
        // The normal buttons are laid out by their own count: the destructive one does not make it five.
        #expect(ActionsDockLayout.plan(actions(3) + [remove]).rows.map(\.count) == [3])
    }

    @Test func withNothingElseADestructiveActionIsAnOrdinaryRowWithNoHairline() {
        let remove = DockAction("Remove", glyph: "trash", command: "session.close", destructive: true)
        let plan = ActionsDockLayout.plan([remove])
        #expect(plan.rows == [[remove]])
        #expect(plan.destructive.isEmpty && !plan.hairline)
    }

    @Test func aLockedActionKeepsItsPlaceAndSaysWhy() {
        let locked = DockAction("Fix", glyph: "bolt", command: "work.fix", locked: "Agent edits are off")
        #expect(locked.isLocked && locked.locked == "Agent edits are off")
        #expect(ActionsDockLayout.plan([locked] + actions(2)).rows.map(\.count) == [3])
        #expect(!actions(1)[0].isLocked)
    }

    // MARK: Height

    @Test func theBodyIsClampedToItsMaximumAndAListGrowsItToTheLarger() {
        let four = ActionsDockLayout.plan(actions(4))
        // Padding 12 twice, two 30 rows and an 8 gap.
        #expect(ActionsDockLayout.height(plan: four, input: false) == 92)
        #expect(ActionsDockLayout.height(plan: four, input: true) == 132)
        // A chip row and the input and the buttons still fit under 168.
        #expect(ActionsDockLayout.height(plan: four, input: false, extra: 24) == 124)
        let many = ActionsDockLayout.plan(actions(6) + [DockAction(
            "x",
            glyph: "trash",
            command: "c",
            destructive: true
        )])
        #expect(ActionsDockLayout.height(plan: many, input: true, extra: 24) == ActionsDockLayout.maxHeight)
        #expect(ActionsDockLayout.maxHeight == 168 && ActionsDockLayout.maxGrownHeight == 260)
        // What a list has is what is left of 260 under the rest.
        #expect(ActionsDockLayout.listRoom(plan: four, input: false, chips: true) == 260 - 124)
        #expect(ActionsDockLayout.listRoom(plan: many, input: true, chips: true) == 260 - 168)
    }

    // MARK: The tab

    @Test func theTabSaysTheIdAndTheStateWithItsMark() {
        #expect(DockTab.of(id: "pa", state: .working) == DockTab(text: "pa · working", mark: .working))
        #expect(DockTab.of(id: "pa", state: .blocked).text == "pa · needs you")
        #expect(DockTab.of(id: "pa", state: .blocked).mark == .lit(.block))
        #expect(DockTab.of(id: "pa", state: .asking).mark == .lit(.ask))
        #expect(DockTab.of(id: "pa", state: .idle) == DockTab(text: "pa · idle", mark: .none))
        #expect(DockTab.of(id: nil, state: .done).text == "done")
    }

    // MARK: The Sessions dock

    @Test func theSessionsDockIsFourActionsOnTheKeymapsRealKeys() throws {
        let four = SessionDock.actions(parked: false, looseEnds: 2)
        #expect(four.map(\.label) == ["Open diff", "Second opinion", "Tackle loose ends", "Park"])
        #expect(ActionsDockLayout.plan(four).rows.map(\.count) == [2, 2])
        let keymap = Dictionary(DefaultKeys.normal.map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let keys = four.map { keymap[$0.command] }
        #expect(keys == ["gd", "gL", "ge", "zz"])
        for action in four {
            #expect(Commands.spec(action.command) != nil, "\(action.command) is not a named command")
        }
        #expect(SessionDock.actions(parked: true, looseEnds: 2).last?.label == "Unpark")
        #expect(SessionDock.actions(parked: true, looseEnds: 2).last?.command == "session.park")
    }

    @Test func tackleLooseEndsIsLockedExactlyWhenTheChipHasNothingToCount() {
        func tackle(_ ends: Int) -> DockAction { SessionDock.actions(parked: false, looseEnds: ends)[2] }
        #expect(tackle(0).locked != nil)
        #expect(tackle(1).locked == nil && tackle(7).locked == nil)
        #expect(SessionDock.chips(ports: 0, looseEnds: 0).isEmpty == tackle(0).isLocked)
    }

    @Test func chipsAreDrawnOnlyForWhatThereIsAndCountWithTheRightWords() {
        #expect(SessionDock.chips(ports: 0, looseEnds: 0).isEmpty)
        #expect(SessionDock.chips(ports: 2, looseEnds: 0).map(\.title) == ["2 ports"])
        #expect(SessionDock.chips(ports: 1, looseEnds: 1).map(\.title) == ["1 port", "1 loose end"])
        #expect(SessionDock.chips(ports: 2, looseEnds: 3).map(\.title) == ["2 ports", "3 loose ends"])
        #expect(SessionDock.chips(ports: 2, looseEnds: 3).map(\.kind) == [.ports, .looseEnds])
    }

    @Test func anOpenListFoldsWhenItsChipGoes() {
        let both = SessionDock.chips(ports: 1, looseEnds: 1)
        #expect(SessionDock.open(.ports, among: both) == .ports)
        #expect(SessionDock.open(.ports, among: SessionDock.chips(ports: 0, looseEnds: 1)) == nil)
        #expect(SessionDock.open(nil, among: both) == nil)
    }

    @Test func aLooseEndIsAmberOnceOverAWeekOld() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func end(daysAgo: Double?) -> SideLooseEnd {
            SideLooseEnd(
                id: "e", kind: .followUp, text: "t", raisedAt: daysAgo.map { now.addingTimeInterval(-$0 * 86400) },
                sources: [.ledger(text: "t")]
            )
        }
        #expect(SessionDock.isOld(end(daysAgo: 8), now: now))
        #expect(!SessionDock.isOld(end(daysAgo: 2), now: now))
        #expect(!SessionDock.isOld(end(daysAgo: nil), now: now))
    }
}
