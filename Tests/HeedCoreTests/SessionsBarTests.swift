import Foundation
@testable import HeedCore
import Testing

/// The words and rules of the Sessions rail's bottom bar.
struct SessionsBarTests {
    @Test func theTitleSaysNOfMWhileAFilterNarrowsTheList() {
        #expect(SessionsBar.titleCount(matches: 4, total: 15, filtered: true) == "4 of 15")
        #expect(SessionsBar.titleCount(matches: 4, total: 15, filtered: false) == "15")
        #expect(SessionsBar.subtitle(filtered: true, waiting: 3, working: 2) == "filtered")
        #expect(SessionsBar.subtitle(filtered: false, waiting: 3, working: 2) == "3 waiting · 2 working")
        #expect(SessionsBar.subtitle(filtered: false, waiting: 0, working: 0) == nil)
    }

    @Test func theFilterBadgeCountsTokensAndTextAndIsAbsentAtNone() {
        #expect(SessionsBar.badge(active: SessionsView.filterCount(tokens: 0, hasText: false)) == nil)
        #expect(SessionsBar.badge(active: SessionsView.filterCount(tokens: 1, hasText: false)) == 1)
        #expect(SessionsBar.badge(active: SessionsView.filterCount(tokens: 2, hasText: true)) == 3)
        #expect(SessionsBar.filterHover(active: 0) == "Filter sessions")
        #expect(SessionsBar.filterHover(active: 2) == "Filter sessions: 2 active")
    }

    @Test func theCountButtonsTooltipsKeepTheNumbersAndTheKeys() {
        #expect(SessionsBar.reposTooltip(count: 122, key: "zb") == "122 repos · open them in Browse (zb)")
        #expect(SessionsBar.reposTooltip(count: 1, key: "") == "1 repo · open it in Browse")
        #expect(SessionsBar
            .worktreesTooltip(count: 580, key: "zW") == "580 worktrees · every worktree, grouped by repo (zW)")
        #expect(SessionsBar.worktreesTooltip(count: 1, key: "") == "1 worktree · every worktree, grouped by repo")
        #expect(SessionsBar.reposLabel(count: 2) == "2 repos")
    }

    @Test func aNarrowRailDropsTheCountsAndKeepsTheGlyphs() {
        #expect(SessionsBar.showsCounts(width: 330))
        #expect(SessionsBar.showsCounts(width: SessionsBar.countsMinWidth))
        #expect(!SessionsBar.showsCounts(width: 260), "the narrow rail")
    }

    @Test func theFilterMenuListsStatesInOneOrderWithNineKeysAtMost() {
        let rows = SessionsBar.stateRows([("done", 7), ("working", 2), ("needs you", 4), ("blocked", 2), ("zzz", 1)])
        #expect(rows.map(\.value) == ["needs you", "blocked", "working", "done", "zzz"])
        let many = (0 ..< 12).map { (value: "s\($0)", count: 1) }
        #expect(SessionsBar.stateRows(many).count == 9)
    }

    @Test func theTwoCountButtonsAreNamedCommandsInTheMenuBarAndBoundInSessions() {
        for name in ["sessions.repos.open", "sessions.worktrees.open"] {
            #expect(Commands.all.contains { $0.name == name })
        }
        let sessions = DefaultKeys.scoped["sessions"] ?? []
        #expect(sessions.contains { $0.0 == "zb" && $0.1 == "sessions.repos.open" })
        #expect(sessions.contains { $0.0 == "zW" && $0.1 == "sessions.worktrees.open" })
    }
}

/// The right cluster's layout (owner: "the icons on the repo pill should always right align"): pure numbers, and a
/// source guard that the icon is the trailing element of each count button.
struct SessionsBarClusterTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theLastGlyphEndsOnTheRailsContentEdge() {
        for width in [260.0, 300, 330, 420] {
            #expect(abs(SessionsBar.Cluster.glyphRightEdge(width: width) - (width - RailGrid.contentEdge)) < 0.001)
        }
    }

    @Test func iconsStayWhereTheyAreWhateverTheCountsOrTheWidthMode() {
        // The slot edges take no count and no counts flag: wide and narrow share them, and the gap is constant.
        for width in [260.0, 330] {
            let edges = SessionsBar.Cluster.iconSlotRightEdges(width: width)
            #expect(edges.count == 2)
            #expect(edges[1] - edges[0] == SessionsBar.Cluster.cellWidth + SessionsBar.Cluster.buttonGap)
            #expect(edges[1] == width - SessionsBar.Cluster.trailingPad)
        }
        // The icons form a row at the same distance from the edge in every rail width.
        let a = SessionsBar.Cluster.iconSlotRightEdges(width: 260),
            b = SessionsBar.Cluster.iconSlotRightEdges(width: 330)
        #expect(zip(a, b).allSatisfy { abs(260 - $0 - (330 - $1)) < 0.001 })
    }

    @Test func theCountSlotHoldsFourTabularCharactersAndTheClusterFitsTheNarrowestRail() {
        // 12 pt tabular digits are about 7.3 pt wide: four of them fit the 30 pt slot.
        #expect(SessionsBar.Cluster.countSlot >= 4 * 7.3)
        #expect(SessionsBar.Cluster.cellWidth == SessionsBar.Cluster.countSlot + SessionsBar.Cluster.iconSlot)
        // The four left buttons (28 each, 2 apart) and the inset stay clear of the cluster even at 260 pt.
        let left = RailGrid.inset + 4 * SessionsBar.Cluster.iconSlot + 3 * SessionsBar.Cluster.buttonGap
        #expect(left + SessionsBar.Cluster.buttonGap <= SessionsBar.Cluster.clusterLeft(width: 260))
        #expect(SessionsBar.Cluster.iconSlot == 28 && SessionsBar.Cluster.glyphSize == 13)
    }

    @Test func aCountIsAtMostFourCharacters() {
        let said = [0, 1, 58, 580, 999, 1000, 1200, 1250, 9999, 10000, 12345, 580_000].map(SessionsBar.countText)
        #expect(said == ["0", "1", "58", "580", "999", "1K", "1.2K", "1.2K", "9.9K", "10K", "12K", "580K"])
        #expect(said.allSatisfy { $0.count <= 4 })
    }

    @Test func theIconIsTheTrailingElementOfEachCountButton() throws {
        let button = try source("Sources/HeedApp/Theme/IconButton.swift")
        let glyph = try #require(button.range(of: "struct IconGlyph: View"))
        let body = String(button[glyph.lowerBound...].prefix(4000))
        let count = try #require(body.range(of: "Text(label).font(Theme.ui(12).monospacedDigit()).lineLimit(1)\n"))
        let icon = try #require(body.range(of: "glyph.frame(width: countSlot == nil ? nil : side)"))
        #expect(count.lowerBound < icon.lowerBound, "the count comes first, the glyph is the last child")
        #expect(body.contains(".frame(width: countSlot, alignment: .trailing)"))
        let afterIcon = String(body[icon.upperBound...].prefix(160))
        #expect(afterIcon.contains("if let label, countSlot == nil"), "after the glyph only the legacy trailing label")
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        #expect(controls.contains("countSlot: counts ? CGFloat(SessionsBar.Cluster.countSlot) : nil"))
        #expect(controls.contains(".padding(.trailing, CGFloat(SessionsBar.Cluster.trailingPad))"))
        #expect(controls.contains("SessionsBar.countText(count)"))
    }
}
