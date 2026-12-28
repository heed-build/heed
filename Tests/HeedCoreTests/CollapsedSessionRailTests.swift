import Foundation
@testable import HeedCore
import Testing

/// The collapsed Sessions rail: how many tiles fit, and what the overflow chip says.
struct CollapsedSessionRailTests {
    @Test func everythingShowsWhenItFitsWithNoChip() {
        let height = CollapsedSessionRail.headerHeight + 13 * CollapsedSessionRail.pitch
        let (shown, more) = CollapsedSessionRail.visible(Array(0 ..< 13), height: height)
        #expect(shown.count == 13 && more == 0)
    }

    @Test func whenSomeAreLeftOutTheChipKeepsItsRoom() {
        let height = CollapsedSessionRail.headerHeight + 5 * CollapsedSessionRail.pitch
        let (shown, more) = CollapsedSessionRail.visible(Array(0 ..< 13), height: height)
        #expect(shown.count == 4, "one entry's room goes to the +N chip")
        #expect(more == 9)
        #expect(Array(shown) == [0, 1, 2, 3], "the front of the order is what stays")
    }

    @Test func aTinyRailStillShowsTheCurrentSession() {
        let (shown, more) = CollapsedSessionRail.visible(["a", "b"], height: 10)
        #expect(shown == ["a"] && more == 1)
    }

    @Test func theTooltipNamesTheTitleTheRepoAndTheId() {
        let tip = CollapsedSessionRail.tooltip(title: "Fix the flake", repo: Repo(org: "o", name: "r"), id: "ka")
        #expect(tip == "Fix the flake\no/r\n(ka)")
        #expect(CollapsedSessionRail.tooltip(title: "Chat", repo: nil, id: nil) == "Chat")
    }

    private func session(_ id: String, created: TimeInterval, touched: TimeInterval? = nil) -> Session {
        var made = Session(
            id: id, title: id, repos: [Fixtures.docsToolkit], branch: id, agent: "claude",
            state: ObservedState(.working), activity: ""
        )
        made.createdAt = Date(timeIntervalSince1970: created)
        made.lastTouched = touched.map { Date(timeIntervalSince1970: $0) }
        return made
    }

    @Test func aNewSessionIsOnTopAndUsingOneNeverReordersTheRail() {
        var sessions = [session("a", created: 10), session("b", created: 20), session("c", created: 30)]
        #expect(CollapsedSessionRail.ordered(sessions).map(\.id) == ["c", "b", "a"])
        sessions[0].lastTouched = Date(timeIntervalSince1970: 999) // selecting "a"
        #expect(CollapsedSessionRail.ordered(sessions).map(\.id) == ["c", "b", "a"])
        sessions.append(session("d", created: 40))
        #expect(CollapsedSessionRail.ordered(sessions).map(\.id) == ["d", "c", "b", "a"])
    }

    @Test func tiesKeepTheirOrderAndReverseTurnsTheRailRound() {
        let sessions = [session("a", created: 5), session("b", created: 5), session("c", created: 9)]
        #expect(CollapsedSessionRail.ordered(sessions).map(\.id) == ["c", "a", "b"])
        #expect(CollapsedSessionRail.ordered(sessions, reverse: true).map(\.id) == ["b", "a", "c"])
    }

    @Test func theStripDrawsEveryGlyphFromOneSizeWidenedOnlyForThinDrawings() {
        let items = RailStrip.items(RailFacts(), parked: false).map(\.glyph) + ["sidebar.right"]
        for glyph in items {
            let scale = RailStrip.drawnSize(glyph) / RailStrip.glyphSize
            #expect((1.0 ... 1.25).contains(scale), "\(glyph)")
        }
        #expect(RailStrip.drawnSize("text.alignleft") == RailStrip.glyphSize)
        #expect(RailStrip.drawnSize("arrow.triangle.pull") > RailStrip.glyphSize)
    }
}
