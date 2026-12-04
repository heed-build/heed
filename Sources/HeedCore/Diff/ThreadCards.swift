import Foundation

/// A pull request's review thread as the diff modal draws it under its line: who wrote it, what it says in plain
/// text, and where it stands for the agent.
public struct ThreadCard: Identifiable, Hashable, Sendable {
    public enum State: Hashable, Sendable {
        /// Open, and not picked: nothing sends it.
        case open
        /// Picked for the next message to the agent (in the batch).
        case picked
        /// Sent to the agent.
        case sent
        /// Skipped: open on GitHub, left out for the agent.
        case skipped
        /// Resolved on GitHub.
        case resolved
    }

    public var id: String
    public var author: String
    public var trust: ExternalText.Trust
    public var path: String
    /// The new-side line GitHub anchors it to; nil when the thread is outdated.
    public var line: Int?
    public var blocks: [ReadableComment.Block]
    public var state: State
    /// `not sent automatically: @x is a bot`, while it waits for you.
    public var outsideNote: String?
    public var replies: Int
    public var url: String?

    public var isBot: Bool { trust == .bot }

    /// Unresolved on GitHub: what the header counts and the PR card's glyph shows.
    public var isOpen: Bool { state != .resolved }

    /// A button can pick it: it is not sent, not resolved.
    public var canPick: Bool { [.open, .picked, .skipped].contains(state) }

    /// `open`, `in the batch`, `sent`, `skipped`, `resolved`.
    public var stateText: String {
        switch state {
        case .open: "open"
        case .picked: "in the batch"
        case .sent: "sent"
        case .skipped: "skipped"
        case .resolved: "resolved"
        }
    }
}

/// Where each thread of a pull request sits in its diff, and what the header says about them.
public enum ThreadCards {
    /// A file's threads: under the row of the line they comment on, and under the file when that line is not in the
    /// diff (the thread is outdated, or the line is outside the hunks).
    public struct Layout: Equatable, Sendable {
        public var byRow: [Int: [ThreadCard]] = [:]
        public var onFile: [ThreadCard] = []

        public init() {}

        public var all: [ThreadCard] { byRow.keys.sorted().flatMap { byRow[$0] ?? [] } + onFile }
    }

    /// A thread's place in the modal: its file, and the row under which it is drawn (nil: under the file).
    public struct Location: Hashable, Sendable {
        public var file: Int
        public var row: Int?
        public var id: String
    }

    /// The card for one thread, from the pipeline's item for it (which knows if it was picked or sent).
    public static func card(_ thread: ReviewThread, pipeline: PullFeedback?) -> ThreadCard {
        let item = pipeline?.items.first { $0.id == thread.id }
        let state: ThreadCard.State = if thread.isResolved || item?.status == .resolved {
            .resolved
        } else if item?.status == .sent || item?.status == .addressed {
            .sent
        } else if item?.status == .queued {
            .picked
        } else if pipeline?.skipped.contains(thread.id) == true {
            .skipped
        } else {
            .open
        }
        // The item holds who wrote it as heed trusts them now (a member who can write counts as a collaborator).
        let text = item?.text ?? thread.body
        let waiting = FeedbackItem(
            id: thread.id, kind: .review(location: thread.location, author: thread.author), text: text, status: .new
        )
        return ThreadCard(
            id: thread.id, author: thread.author, trust: text.author.trust, path: thread.path, line: thread.line,
            blocks: ReadableComment.blocks(text.display), state: state,
            outsideNote: state == .open || state == .skipped ? waiting.outsideNote : nil, replies: thread.replies,
            url: thread.url
        )
    }

    /// The threads of `file`, placed under its rows. `threads` are those of the pull request the file is from.
    public static func layout(
        for file: FileDiff, threads: [ReviewThread], pipeline: PullFeedback?
    ) -> Layout {
        var layout = Layout()
        let mine = threads.filter { $0.path == file.path }
        guard !mine.isEmpty else { return layout }
        for thread in mine {
            let card = card(thread, pipeline: pipeline)
            if let line = thread.line, let row = file.row(forNewLine: line) {
                layout.byRow[row, default: []].append(card)
            } else {
                layout.onFile.append(card)
            }
        }
        return layout
    }

    /// What the header counts: the threads still open on GitHub, and how many of them are picked for the agent.
    public static func counts(threads: [ReviewThread], pipeline: PullFeedback?) -> (open: Int, picked: Int) {
        let cards = threads.map { card($0, pipeline: pipeline) }
        return (cards.count { $0.isOpen }, cards.count { $0.state == .picked })
    }

    /// Every thread that has a place in these files, in reading order: file by file, a file's own threads first, then
    /// by row. `unresolvedOnly` leaves out resolved ones (what `]t` walks and what opening the modal lands on).
    public static func locations(
        files: [FileDiff], threads: [ReviewThread], pipeline: PullFeedback?, unresolvedOnly: Bool = true
    ) -> [Location] {
        var found: [Location] = []
        for (index, file) in files.enumerated() {
            let layout = layout(for: file, threads: threads, pipeline: pipeline)
            found += layout.onFile.map { Location(file: index, row: nil, id: $0.id) }
            for row in layout.byRow.keys.sorted() {
                found += (layout.byRow[row] ?? []).map { Location(file: index, row: row, id: $0.id) }
            }
        }
        guard unresolvedOnly else { return found }
        let open = Set(threads.map { card($0, pipeline: pipeline) }.filter(\.isOpen).map(\.id))
        return found.filter { open.contains($0.id) }
    }

    /// The thread `]t` (delta 1) or `[t` (delta -1) goes to from the cursor, wrapping round the ends.
    public static func step(from cursor: (file: Int, row: Int), by delta: Int, in locations: [Location]) -> Location? {
        guard !locations.isEmpty else { return nil }
        func before(_ place: Location) -> Bool {
            place.file != cursor.file ? place.file < cursor.file : (place.row ?? -1) < cursor.row
        }
        func after(_ place: Location) -> Bool {
            place.file != cursor.file ? place.file > cursor.file : (place.row ?? -1) > cursor.row
        }
        if delta >= 0 { return locations.first(where: after) ?? locations.first }
        return locations.last(where: before) ?? locations.last
    }

    /// What Space and `x` act on: the first thread under the cursor's row; else, when the cursor is on no thread, the
    /// one `]t` last went to if it hangs under the file.
    public static func target(in layout: Layout, row: Int, focus: String?) -> ThreadCard? {
        if let card = layout.byRow[row]?.first(where: { $0.id == focus }) ?? layout.byRow[row]?.first { return card }
        return layout.onFile.first { $0.id == focus }
    }
}
