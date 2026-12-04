import Foundation

/// The comment box `a` opens under a hunk in the diff overlay. While it is open every key types into it, as in the
/// filter or Start work's prompt: ↩ queues the note, ⌘↩ queues and sends it, ⇧↩ breaks the line, ⎋ cancels.
public struct HunkNoteDraft: Hashable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case handled
        case cancel
        /// Add the note to the batch; `send` is ⌘↩, which sends it right away (a PR comment posts it).
        case queue(send: Bool)
    }

    /// The file it is on (`FileDiff.id`), the hunk and the row of the overlay it opened under.
    public var fileID: String
    public var hunk: Int
    public var row: Int
    public var path: String
    /// The new side's line under the cursor, else the hunk's start.
    public var line: Int
    public var repo: Repo?
    /// The last line of a range the note is over (`line` is the first); nil for one line.
    public var lineEnd: Int?
    /// Where it goes: the agent, or (in a pull request's diff) a review comment on GitHub.
    public var target: NoteTarget = .agent
    /// The pull request the file is from, when the diff is a PR's: the only place a PR comment can go.
    public var pull: PullRef?
    /// The unified rows the note is over, so its card and the composer sit under the last.
    public var rows: ClosedRange<Int>?
    /// The queued note this one replaces (Edit): removed when this is added.
    public var replacing: String?
    /// What is typed, with its cursor; several lines.
    public private(set) var input = EditableText(multiline: true)
    public var text: String { input.text }

    public init(
        fileID: String, hunk: Int, row: Int, path: String, line: Int, repo: Repo?, lineEnd: Int? = nil,
        pull: PullRef? = nil, rows: ClosedRange<Int>? = nil, text: String = "", replacing: String? = nil
    ) {
        self.lineEnd = lineEnd.flatMap { $0 > line ? $0 : nil }
        self.pull = pull
        self.rows = rows
        self.replacing = replacing
        input = EditableText(text, multiline: true)
        self.fileID = fileID
        self.hunk = hunk
        self.row = row
        self.path = path
        self.line = line
        self.repo = repo
    }

    /// Whether the PR comment choice is offered: only in a pull request's diff.
    public var canPostToPR: Bool { pull != nil }

    /// `Line 11 · RedirectFile.cs`, `Lines 11 to 12 · RedirectFile.cs`.
    public var title: String { NoteTitle.composer(path: path, start: line, end: lineEnd) }

    public var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public mutating func handle(_ stroke: KeyStroke) -> Outcome {
        switch stroke {
        case .escape:
            return .cancel
        case KeyStroke("CR"):
            return isEmpty ? .handled : .queue(send: false)
        case KeyStroke("CR", .command):
            return isEmpty ? .handled : .queue(send: true)
        case KeyStroke("Tab") where canPostToPR:
            target = target == .agent ? .prComment : .agent
        case KeyStroke("CR", .shift), KeyStroke("CR", .option):
            input.insert("\n")
        default:
            input.handle(stroke)
        }
        return .handled
    }

    public mutating func paste(_ pasted: String) { input.paste(pasted) }
}

public extension Hunk {
    /// Whether a new-side line falls in this hunk (a hunk that only deletes covers its start).
    func contains(newLine line: Int) -> Bool {
        let last = lines.compactMap(\.newNumber).max() ?? newStart
        return line >= newStart && line <= max(last, newStart)
    }
}

public extension FileDiff {
    /// How many of `notes` (not yet sent) sit on each of its hunks, by hunk index.
    func noteCounts(_ notes: [FeedbackItem]) -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for note in notes where note.status == .new || note.status == .queued {
            guard case let .note(notePath, line, noteRepo) = note.kind, notePath == path,
                  noteRepo == nil || repo == nil || noteRepo == repo,
                  let index = hunks.firstIndex(where: { $0.contains(newLine: line) })
            else { continue }
            counts[index, default: 0] += 1
        }
        return counts
    }
}

/// A note as the modal draws it under its line: yours for the agent (queued, or sent and grey), or a review comment
/// you posted to GitHub.
public struct NoteCard: Hashable, Sendable, Identifiable {
    public enum State: Hashable, Sendable {
        /// In the batch, not sent: Edit and Remove act on it.
        case queued
        /// Sent to the agent: grey.
        case sent
        /// Posted to the pull request: grey.
        case posted
    }

    public var id: String
    public var state: State
    public var text: String
    public var path: String
    public var line: Int
    public var lineEnd: Int?
    /// The review comment's page, once posted.
    public var url: String?

    public var isQueued: Bool { state == .queued }

    /// `queued`, `sent`, `posted to #12`.
    public func stateText(pull: Int?) -> String {
        switch state {
        case .queued: "queued"
        case .sent: "sent"
        case .posted: pull.map { "posted to #\($0)" } ?? "posted"
        }
    }
}

/// A review comment you posted from the modal, kept to draw as a card until the pull request's own threads come back.
public struct PostedComment: Hashable, Sendable, Identifiable {
    public var id: String
    public var pull: PullRef
    public var path: String
    public var line: Int
    public var lineEnd: Int?
    public var text: String
    public var url: String?

    public init(
        id: String = UUID().uuidString, pull: PullRef, path: String, line: Int, lineEnd: Int?, text: String,
        url: String?
    ) {
        self.id = id
        self.pull = pull
        self.path = path
        self.line = line
        self.lineEnd = lineEnd
        self.text = text
        self.url = url
    }
}

public extension FileDiff {
    /// The cards drawn under their lines: for each unified row, those of this file that end on it, notes first, in the
    /// order given. Sent notes are in, as grey cards; a resolved one is not. A note whose line this diff does not show
    /// (it moved on) has no card.
    func noteCards(_ notes: [FeedbackItem], posted: [PostedComment] = []) -> [Int: [NoteCard]] {
        var cards: [Int: [NoteCard]] = [:]
        func place(_ card: NoteCard) {
            let last = max(card.lineEnd ?? card.line, card.line)
            guard let row = row(forNewLine: last) ?? row(forNewLine: card.line) else { return }
            cards[row, default: []].append(card)
        }
        for note in notes where note.status != .resolved {
            guard case let .note(notePath, line, noteRepo) = note.kind, notePath == path,
                  noteRepo == nil || repo == nil || noteRepo == repo
            else { continue }
            place(NoteCard(
                id: note.id, state: note.isQueuedNote ? .queued : .sent, text: note.text.display, path: notePath,
                line: line, lineEnd: note.lineEnd
            ))
        }
        for comment in posted where comment.path == path && comment.pull.repo == repo
            && (pull == nil || pull == comment.pull.number)
        {
            place(NoteCard(
                id: comment.id, state: .posted, text: comment.text, path: comment.path, line: comment.line,
                lineEnd: comment.lineEnd, url: comment.url
            ))
        }
        return cards
    }

    /// How many of `notes` are in the batch, on this file: the count its row in the file list carries.
    func queuedNotes(_ notes: [FeedbackItem]) -> Int {
        noteCards(notes).values.reduce(0) { $0 + $1.count { $0.isQueued } }
    }

    /// The hunk a card sits under in the split view.
    func hunkOfCard(_ card: NoteCard) -> Int? {
        hunks.firstIndex { $0.contains(newLine: max(card.lineEnd ?? card.line, card.line)) }
    }
}

public extension FeedbackItem {
    /// In the modal's batch: a queued note, or a review thread picked for the agent. The header counts these and
    /// "Send N to the agent" delivers them.
    var isInBatch: Bool {
        if case .review = kind { return status == .queued }
        return isQueuedNote
    }

    /// A queued note, which Edit and Remove act on and the header counts; a sent one is only shown.
    var isQueuedNote: Bool {
        if case .note = kind { return status == .queued || status == .new }
        return false
    }
}
