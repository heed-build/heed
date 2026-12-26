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
}
