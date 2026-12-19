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

    @Test func okIsThePrimaryButtonOfBothCards() throws {
        let undoes = try source("UndoesViews.swift")
        let notes = try source("NotesViews.swift")
        #expect(undoes.contains("decide(\"OK\", Self.okTitle, \"undoes.ok\", primary: true)"))
        #expect(notes.contains("action(\"OK\", Self.okTitle, \"notes.card.ok\", primary: true)"))
        // The only primary on each card is OK: Restore, Replace, Edit and Undo are quiet.
        #expect(undoes.components(separatedBy: "primary: true").count == 2)
        #expect(notes.components(separatedBy: "primary: true").count == 2)
        #expect(undoes.contains("decide(\"Restore\", Self.restoreTitle, \"undoes.restore\")"))
        #expect(notes.contains("action(\"Edit\", Self.editTitle, \"notes.card.edit\")"))
        #expect(undoes.contains("static let okTitle = \"OK: accept and hide this card"))
        #expect(notes.contains("static let okTitle = \"OK: accept and hide this card"))
        #expect(undoes.contains("command: \"undoes.dismiss\"") && notes.contains("command: \"notes.card.dismiss\""))
    }

    @Test func okHasNamedCommandsAndKeys() {
        for name in ["undoes.ok", "notes.card.ok"] {
            #expect(Commands.all.contains { $0.name == name })
            #expect(DefaultKeys.sessions.contains { $0.1 == name })
        }
    }

    @Test func theCardCommandsReachTheirHandlers() throws {
        // The handlers match on the command's name: a renamed prefix once left every card button doing nothing.
        let model = try String(
            contentsOf: root.appendingPathComponent("Sources/HeedApp/Model/AppModel+Notes.swift"), encoding: .utf8
        )
        for name in ["notes.card.ok", "notes.card.edit", "notes.card.undo", "notes.card.dismiss"] {
            #expect(model.contains("case \"\(name)\""))
        }
        #expect(model.contains("hasPrefix(\"notes.card.\")"))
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
