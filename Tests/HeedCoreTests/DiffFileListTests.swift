@testable import HeedCore
import Testing

@Suite struct DiffFileListTests {
    private func file(
        _ path: String, _ status: FileDiff.Status = .modified, added: Int = 0, deleted: Int = 0,
        binary: Bool = false
    ) -> FileDiff {
        let lines = (0 ..< added).map { DiffLine(kind: .added, oldNumber: nil, newNumber: $0 + 1, text: "a") }
            + (0 ..< deleted).map { DiffLine(kind: .deleted, oldNumber: $0 + 1, newNumber: nil, text: "d") }
        return FileDiff(
            repo: nil, pull: nil, path: path, oldPath: nil, status: status,
            hunks: lines.isEmpty ? [] : [Hunk(header: "@@", oldStart: 1, newStart: 1, lines: lines)],
            binary: binary, staged: false
        )
    }

    @Test func theSidebarStartsAt900() {
        #expect(!DiffFileList.hasSidebar(cardWidth: 899))
        #expect(DiffFileList.hasSidebar(cardWidth: 900))
        // The card is the window less its margins: a 948 window has an 900 card, a 947 one has not.
        #expect(DiffFileList.hasSidebar(cardWidth: DiffFileList.cardWidth(windowWidth: 948)))
        #expect(!DiffFileList.hasSidebar(cardWidth: DiffFileList.cardWidth(windowWidth: 947)))
        #expect(DiffFileList.cardWidth(windowWidth: 360) == 360)
    }

    @Test func theListShowsOnlyBelowTheSidebarAndBeforeAFileIsOpened() {
        #expect(DiffFileList.showsList(.list, cardWidth: 400))
        #expect(!DiffFileList.showsList(.file, cardWidth: 400))
        #expect(!DiffFileList.showsList(.list, cardWidth: 1000))
        #expect(!DiffFileList.showsList(.file, cardWidth: 1000))
    }

    @Test func escapeGoesBackFromAFileAndClosesFromTheListAndWide() {
        #expect(DiffFileList.escape(.file, cardWidth: 400) == .backToList)
        #expect(DiffFileList.escape(.list, cardWidth: 400) == .close)
        #expect(DiffFileList.escape(.file, cardWidth: 1000) == .close)
        #expect(DiffFileList.escape(.list, cardWidth: 1000) == .close)
    }

    @Test func aPathSplitsIntoItsDimmedDirectoryAndItsName() {
        #expect(DiffFileList.split(path: "Sources/App/Main.swift") == ("Sources/App/", "Main.swift"))
        #expect(DiffFileList.split(path: "README.md") == ("", "README.md"))
        #expect(DiffFileList.split(path: "a/b/").name == "")
    }

    @Test func rowsCarryStatusStatsAndBarsScaledToTheLargestFile() {
        let rows = DiffFileList.rows([
            file("a/big.swift", added: 30, deleted: 10), file("b/new.swift", .added, added: 4),
            file("c/gone.swift", .deleted, deleted: 2), file("d/pic.png", binary: true),
        ])
        #expect(rows.map(\.name) == ["big.swift", "new.swift", "gone.swift", "pic.png"])
        #expect(rows.map(\.directory) == ["a/", "b/", "c/", "d/"])
        #expect(rows.map(\.status) == [.modified, .added, .deleted, .modified])
        #expect(rows.map(\.statsText) == ["+30 −10", "+4", "+0 −2", "binary"])
        #expect(rows[0].bar.added + rows[0].bar.deleted == 1)
        #expect(rows[0].bar.added == 0.75)
        #expect(rows[1].bar.deleted == 0)
        #expect(rows[2].bar.added == 0)
        #expect(rows[3].bar == DiffFileList.ChangeBar(added: 0, deleted: 0))
    }

    @Test func aTinyChangeStillShowsAndABarNeverPassesItsWidth() {
        let tiny = DiffFileList.bar(additions: 1, deletions: 0, largest: 1000)
        #expect(tiny.added == 0.18)
        for (a, d, largest) in [(5, 5, 10), (1, 99, 100), (7, 0, 3), (0, 0, 0), (3, 4, 0)] {
            let bar = DiffFileList.bar(additions: a, deletions: d, largest: largest)
            #expect(bar.added >= 0 && bar.deleted >= 0 && bar.added + bar.deleted <= 1.0000001)
        }
    }

    @Test func aRowNeverAsksForMoreThanTheNarrowestCardLeavesTheItsPath() {
        // 360 is the card's floor; the row's fixed parts leave the path at least 100 points.
        #expect(360 - DiffFileList.rowFixedWidth >= 100)
    }
}
