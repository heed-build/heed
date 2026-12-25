import Foundation
@testable import HeedCore
import Testing

struct CompactQueueTests {
    @Test func theViewportHoldsTheRowsAndPeeksAtTheNextOnlyWhenThereIsMore() {
        #expect(CompactQueue.viewportHeight(rows: 4, count: 15) == 4 * CompactQueue.rowHeight + CompactQueue.peek)
        #expect(CompactQueue.viewportHeight(rows: 4, count: 4) == 4 * CompactQueue.rowHeight)
        #expect(CompactQueue.viewportHeight(rows: 4, count: 2) == 2 * CompactQueue.rowHeight)
        #expect(CompactQueue.viewportHeight(rows: 1, count: 15) == CompactQueue.rowHeight + CompactQueue.peek)
        #expect(CompactQueue.viewportHeight(rows: 4, count: 0) == 0)
    }

    @Test func thePositionReadsFromOneAndStaysInRange() {
        #expect(CompactQueue.position(cursor: 1, count: 15) == "2 of 15")
        #expect(CompactQueue.position(cursor: 99, count: 15) == "15 of 15")
        #expect(CompactQueue.position(cursor: -3, count: 15) == "1 of 15")
        #expect(CompactQueue.position(cursor: 0, count: 0) == nil)
    }

    @Test func theRepoGivesWayBeforeTheTitleDoes() {
        func form(_ width: Double) -> CompactQueue.RepoForm { CompactQueue.repoForm(width: width) }
        #expect(form(520) == .named(characters: CompactQueue.maxRepoCharacters))
        // Narrower: the name is cut, never below the least worth spelling, then the tile alone, then nothing.
        var last = CompactQueue.maxRepoCharacters
        var sawTile = false
        var sawNone = false
        for width in stride(from: 520.0, through: 100.0, by: -10) {
            switch form(width) {
            case let .named(characters):
                #expect(!sawTile && !sawNone)
                #expect(characters <= last && characters >= CompactQueue.minRepoCharacters)
                last = characters
            case .tile:
                #expect(!sawNone)
                sawTile = true
            case .none:
                sawNone = true
            }
        }
        #expect(sawTile && sawNone)
        // 480 (Side) shows a name; the rail-narrow 300 keeps at least the tile.
        if case .named = form(480) {} else { Issue.record("Side width should spell the repo") }
        #expect(form(300) != .none)
    }

    @Test func theTitleNeverFallsUnderItsLeastWhileARepoShows() {
        for width in stride(from: 520.0, through: 100.0, by: -5) {
            let form = CompactQueue.repoForm(width: width)
            guard form != .none else { continue }
            let content = width - 2 * RailGrid.contentEdge
            let fixed = SessionListLayout.glyphColumn + SessionListLayout.glyphGap + CompactQueue.gap
                + CompactQueue.idColumn
            let repo: Double = switch form {
            case let .named(characters): CompactQueue.tileSize + 5 + Double(characters) * CompactQueue.repoCharacter
            case .tile: CompactQueue.tileSize
            case .none: 0
            }
            let title = content - fixed - CompactQueue.gap - repo
            #expect(title >= Double(CompactQueue.minTitleCharacters) * CompactQueue.titleCharacter - 0.001)
        }
    }

    @Test func aRowWithoutARepoOrIDAsksForNoRoomForThem() {
        #expect(CompactQueue.repoForm(width: 480, hasRepo: false) == .none)
        #expect(CompactQueue.repoForm(width: 480, hasID: false) != .none)
    }

    @Test func aLongNameIsCutWithAnEllipsisAndAShortOneIsWhole() {
        #expect(CompactQueue.cut("docs-builder", to: 16) == "docs-builder")
        #expect(CompactQueue.cut("a-very-long-repository-name", to: 10) == "a-very-lo…")
        #expect(CompactQueue.cut("abc", to: 1) == "abc")
    }

    @Test func aRowReadsItsSessionsTitleStateNoteRepoAndID() {
        let repo = Repo(org: "elastic", name: "docs-builder")
        var session = Session(
            title: "Plan agent backend fix", repos: [repo], branch: "plan", agent: "claude",
            state: ObservedState(.asking, reason: "asked a question")
        )
        session.shortID = "ur"
        let row = CompactQueue.Row.of(session)
        #expect(row.title == "Plan agent backend fix")
        #expect(row.state == .asking)
        #expect(row.note == "asked a question")
        #expect(row.repo == repo)
        #expect(row.shortID == "ur")
        session.state.reason = "  "
        #expect(CompactQueue.Row.of(session).note == nil)
    }
}
