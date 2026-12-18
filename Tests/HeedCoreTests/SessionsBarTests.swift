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
