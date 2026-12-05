import Foundation
@testable import HeedCore
import Testing

/// The Sessions list's select mode: what is picked, and that it follows sessions, not rows.
struct SessionSelectionTests {
    private let rows = ["a", "b", "c", "d", "e"]

    private func session(_ id: String, pinned: Bool = false) -> Session {
        Session(
            id: id, title: id, repos: [], branch: id, agent: "claude", state: ObservedState(.working), pinned: pinned,
            lastActivity: Date(timeIntervalSince1970: 0), createdAt: Date(timeIntervalSince1970: 0)
        )
    }

    @Test func startingPicksTheFocusedRow() {
        var selection = SessionSelection()
        #expect(selection.ids(in: rows, cursor: "b").isEmpty)
        selection.begin(on: "b")
        #expect(selection.ids(in: rows, cursor: "b") == ["b"])
    }

    @Test func movingExtendsFromTheStartInBothDirections() {
        var selection = SessionSelection()
        selection.begin(on: "c")
        #expect(selection.ids(in: rows, cursor: "e") == ["c", "d", "e"])
        #expect(selection.ids(in: rows, cursor: "a") == ["a", "b", "c"])
        #expect(selection.ids(in: rows, cursor: "c") == ["c"])
    }

    @Test func toggleDropsARowInsideTheRangeAndKeepsTheRest() {
        var selection = SessionSelection()
        selection.begin(on: "a")
        selection.toggle("b", in: rows, cursor: "b") // b is in the range: dropped
        #expect(selection.ids(in: rows, cursor: "b") == ["a"])
        // Moving on does not extend: the range was folded away.
        #expect(selection.ids(in: rows, cursor: "d") == ["a"])
    }

    @Test func toggleAddsARowAndStartsANewRangeFromIt() {
        var selection = SessionSelection()
        selection.begin(on: "a")
        selection.toggle("c", in: rows, cursor: "c") // c is inside the range a...c, so it is dropped and a, b stay
        #expect(selection.ids(in: rows, cursor: "c") == ["a", "b"])
        selection.toggle("e", in: rows, cursor: "e")
        #expect(selection.ids(in: rows, cursor: "e") == ["a", "b", "e"])
        #expect(selection.ids(in: rows, cursor: "d") == ["a", "b", "d", "e"])
    }

    @Test func aClickFarAwayAddsThatRowAloneNotTheRowsBetween() {
        var selection = SessionSelection()
        selection.begin(on: "a")
        selection.toggle("d", in: rows, cursor: "a") // the cursor was on a when the click came
        #expect(selection.ids(in: rows, cursor: "d") == ["a", "d"])
    }

    @Test func picksComeBackInListOrderWhateverOrderTheyWereMadeIn() {
        var selection = SessionSelection()
        selection.begin(on: "d")
        selection.toggle("a", in: rows, cursor: "d")
        #expect(selection.ids(in: rows, cursor: "a").sorted() == ["a", "d"])
        #expect(selection.ids(in: rows, cursor: "a") == ["a", "d"])
    }

    @Test func picksSurviveARebuildThatMovesRows() {
        var selection = SessionSelection()
        selection.begin(on: "b")
        selection.toggle("d", in: rows, cursor: "b")
        let moved = ["e", "d", "x", "b", "a", "c"]
        selection.reconcile(with: moved)
        #expect(selection.ids(in: moved, cursor: "d") == ["d", "b"])
    }

    @Test func aSessionThatVanishesIsDroppedAndStaysDroppedWhenItReturns() {
        var selection = SessionSelection()
        selection.begin(on: "b")
        selection.toggle("d", in: rows, cursor: "b")
        let without = ["a", "c", "d", "e"]
        selection.reconcile(with: without)
        #expect(selection.ids(in: without, cursor: "d") == ["d"])
        selection.reconcile(with: rows)
        #expect(selection.ids(in: rows, cursor: "d") == ["d"])
    }

    @Test func aRangeWhoseStartVanishedExtendsNoMore() {
        var selection = SessionSelection()
        selection.begin(on: "a")
        let without = ["b", "c", "d"]
        selection.reconcile(with: without)
        #expect(selection.ids(in: without, cursor: "d").isEmpty)
    }

    @Test func aPickThatIsNotOnScreenIsNotActedOn() {
        var selection = SessionSelection()
        selection.begin(on: "b")
        selection.toggle("d", in: rows, cursor: "b")
        // Without a reconcile (a fold between rebuilds): it still is not returned.
        #expect(selection.ids(in: ["a", "c", "d"], cursor: "d") == ["d"])
    }

    @Test func endingForgetsEverything() {
        var selection = SessionSelection()
        selection.begin(on: "b")
        selection.end()
        #expect(!selection.isOn)
        #expect(selection.ids(in: rows, cursor: "b").isEmpty)
        selection.toggle("c", in: rows, cursor: "c")
        #expect(selection.ids(in: rows, cursor: "c").isEmpty)
    }

    @Test func pinPinsTheUnpinnedAndUnpinsWhenAllArePinned() {
        let mixed = [session("a", pinned: true), session("b")]
        #expect(SessionSelection.pinChange(for: mixed, pinnedCount: 1) == .pin(["b"]))
        let all = [session("a", pinned: true), session("b", pinned: true)]
        #expect(SessionSelection.pinChange(for: all, pinnedCount: 2) == .unpin(["a", "b"]))
        #expect(SessionSelection.pinChange(for: [], pinnedCount: 0) == .nothing)
    }

    @Test func pinRefusesPastTheLimitAndSaysWhatIsLeft() {
        let two = [session("a"), session("b")]
        #expect(SessionSelection.pinChange(for: two, pinnedCount: 8) == .noRoom(1))
        #expect(SessionSelection.pinChange(for: two, pinnedCount: 7) == .pin(["a", "b"]))
        #expect(SessionSelection.pinChange(for: two, pinnedCount: 12) == .noRoom(0))
    }

    @Test func theBarIsPinDeleteThenADoneThatActsOnNothing() {
        #expect(SessionSelection.BarButton.allCases == [.pin, .delete, .done])
        #expect(SessionSelection.BarButton.delete.command == "session.delete")
        #expect(SessionSelection.BarButton.delete.symbol == "trash")
        #expect(SessionSelection.BarButton.done.command == "mode.normal")
        #expect(SessionSelection.BarButton.done.symbol == "xmark")
        #expect(SessionSelection.BarButton.allCases.filter { !$0.acts } == [.done])
    }

    @Test func bulkDeleteActsOnlyOnPickedSessionsThatAreOnScreen() {
        var selection = SessionSelection()
        selection.begin(on: "b")
        selection.toggle("d", in: rows, cursor: "b")
        let all = rows.map { session($0) }
        #expect(selection.sessions(in: all, cursor: "d").map(\.id) == ["b", "d"])
        // "d" is folded away: only what is on screen is acted on.
        let shown = all.filter { $0.id != "d" }
        #expect(selection.sessions(in: shown, cursor: "c").map(\.id) == ["b"])
        // Nothing picked, or select mode off: nothing to delete.
        #expect(SessionSelection().sessions(in: all, cursor: "a").isEmpty)
        selection.end()
        #expect(selection.sessions(in: all, cursor: "b").isEmpty)
    }
}
