import Foundation
@testable import HeedCore
import Testing

struct RailCardCopyTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ name: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent("Sources/HeedApp/Views/\(name)"), encoding: .utf8)
    }

    @Test func theTitlesAreSummariesWithTheCount() {
        #expect(RailCardCopy.noteTitle(sessions: 3) == "Heed added a note from 3 sessions")
        #expect(RailCardCopy.noteTitle(sessions: 1) == "Heed added a note from 1 session")
        #expect(RailCardCopy.noteTitle(sessions: 0) == "Heed added a note for you")
        #expect(RailCardCopy.undoesTitle == "This change undoes a decision")
        for text in [RailCardCopy.undoesTitle, RailCardCopy.noteTitle(sessions: 3), RailCardCopy.dismissNoteTitle] {
            #expect(!text.contains("\u{2014}") && !text.contains("\u{2013}"))
        }
    }

    @Test func bothCardsHaveTheCrossInTheTitleRow() throws {
        let undoes = try source("UndoesViews.swift")
        let notes = try source("NotesViews.swift")
        #expect(undoes.contains("\"xmark\", RailCardCopy.dismissUndoesTitle, command: \"undoes.dismiss\""))
        #expect(notes.contains("\"xmark\", RailCardCopy.dismissNoteTitle, command: \"notes.card.dismiss\""))
    }

    @Test func theUndoesAnswersAreLabelledNotGlyphs() throws {
        let undoes = try source("UndoesViews.swift")
        #expect(undoes.contains("decide(\"Restore\"") && undoes.contains("decide(\"Replace\""))
        #expect(!undoes.contains("arrow.uturn.backward") && !undoes.contains("arrow.left.arrow.right"))
        #expect(undoes.contains("Replace the decision: this change is on purpose"))
        #expect(undoes.contains("primary: true"))
        #expect(!undoes.contains("Summary"))
    }
}
