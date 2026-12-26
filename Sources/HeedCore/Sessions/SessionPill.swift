import Foundation

/// The top of a narrow window: below the width where the view tabs yield, one glass pill in the title bar says which
/// session you are in, and a popover under it lists the others. The pill and the popover are views; what they say,
/// which form shows at which width, how the list is ordered, capped and filtered, and what the keyboard does in the
/// popover are here, pure, so they are tested apart from the app.
///
/// The pill takes the place of the `Sessions ▾` view switcher and of the tall session list: the view switcher is the
/// first row of the popover. ⌃Tab (`session.mru.next`), `ga` (`session.attention`), `''` (`session.back`), `j` `k` and
/// the hint jumps move between sessions without it; `/` opens it for typing.
public enum SessionPill {
    // MARK: Which form shows

    public enum Form: Equatable, Sendable {
        /// The row of view tabs, as before (and the needs-you pill beside the controls).
        case tabs
        /// The one pill that replaces them.
        case pill
    }

    /// The pill shows where the row of view tabs yields: Side and Slim, or a bar too narrow for the row.
    public static func form(size: SizeClass, width: Double) -> Form {
        size <= .side || width < BrowseLayout.halfMinimum ? .pill : .tabs
    }

    /// From this window width the pill has a second line, the note (what the agent did or asked).
    public static let noteFrom = 560.0
    /// From this window width the pill shows the repo's tile beside the id; under it the id alone (the title needs the
    /// room).
    public static let tileFrom = 560.0

    public static func showsNote(width: Double) -> Bool { width >= noteFrom }
    public static func showsTile(width: Double) -> Bool { width >= tileFrom }

    // MARK: The pill

    /// What the pill says about the session you are in.
    public struct Content: Equatable, Sendable {
        public var title: String
        public var state: AgentState
        public var guessed: Bool
        /// The second line (from `noteFrom` up): `asked a question`, the tool; nil when there is nothing to say.
        public var note: String?
        public var repo: Repo?
        public var shortID: String?
        public var showsTile: Bool
        /// The other sessions that need you (asking or blocked): the purple count on the pill. The session in the pill
        /// asking is the pill's own state, never this count.
        public var badge: Int
        /// There are other sessions to list: the chevron and the popover list. One session alone has neither.
        public var hasOthers: Bool
        /// The session in the pill asks or is blocked: its title and note take the state's colour.
        public var needsYou: Bool

        public var isEmpty: Bool { shortID == nil && title.isEmpty }
    }

    public static func needsYou(_ state: AgentState) -> Bool { state == .asking || state == .blocked }

    /// What a session says under its title: the agent's few words, or the state's own word.
    public static func note(of session: Session) -> String? {
        let phrase = SessionRowText.phrase(.init(
            state: session.state.state, activity: session.activity, reason: session.state.reason
        ))
        if let text = phrase?.text.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return text }
        switch session.state.state {
        case .idle: return "resume"
        case .done: return "done"
        case .working: return "working"
        case .exited: return "exited"
        default: return nil
        }
    }

    public static func content(current: Session?, sessions: [Session], width: Double) -> Content {
        let others = sessions.filter { $0.id != current?.id }
        let badge = others.count { needsYou($0.state.state) }
        guard let current else {
            return Content(
                title: "", state: .idle, guessed: false, note: nil, repo: nil, shortID: nil,
                showsTile: false, badge: badge, hasOthers: !others.isEmpty, needsYou: false
            )
        }
        let state = current.state.state
        return Content(
            title: current.title, state: state, guessed: current.state.source == .guessed,
            note: showsNote(width: width) ? note(of: current) : nil, repo: current.placeRepo,
            shortID: current.shortID, showsTile: showsTile(width: width) && current.placeRepo != nil,
            badge: badge, hasOthers: !others.isEmpty, needsYou: needsYou(state)
        )
    }

    // MARK: The pill's width

    public static let minWidth = 150.0
    /// The toolbar slot keeps its room only while the pill still gets this much: under it the slot folds into the `⋯`.
    public static let minWidthWithSlot = 190.0
    public static let maxWidth = 380.0
    /// What the title bar's width is short of the window's: the islands' gutter (10) and the bar's padding (6) on each
    /// side. The note and the tile are decided on the window's width, the design's.
    public static let chromeInset = 32.0
    /// The bar's own side padding (the title bar is padded by 6 on each side).
    public static let barPadding = 12.0

    /// The pill's width in a bar `bar` wide: what is left between the traffic lights (`leading`) and the right
    /// controls (`right`), less the room the toolbar slot keeps for its glyph (`slotGlyph`, nil when the view has no
    /// slot). The pill never yields: when the slot's room would take it under `minWidth`, the room goes first (the
    /// slot folds into the `⋯`), which `slotKept` says.
    public static func width(
        bar: Double, leading: Double, right: Double, slotGlyph: Double?, margin: Double = ToolbarSlot.margin
    ) -> (width: Double, slotKept: Bool) {
        let free = bar - barPadding - leading - right
        if let slotGlyph {
            let room = slotGlyph + 2 * margin
            if free - room >= minWidthWithSlot { return (min(free - room, maxWidth), true) }
        }
        return (min(max(free, minWidth), maxWidth), false)
    }

    // MARK: The popover's list

    /// The rows the popover lists at most; the rest are `+N more · type to filter`.
    public static let maxRows = 7

    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var state: AgentState
        public var guessed: Bool
        public var note: String?
        public var repo: Repo?
        public var shortID: String?
        /// The session in the pill: its row is sunken.
        public var current: Bool
        public var needsYou: Bool
    }

    public struct Listing: Equatable, Sendable {
        public var rows: [Row]
        /// Matching sessions the cap left out.
        public var more: Int
        /// The sessions there are, before any filter.
        public var total: Int

        /// `+8 more · type to filter`, or `+8 more` while a filter is typed; nil when nothing is left out.
        public func moreText(filtering: Bool) -> String? {
            guard more > 0 else { return nil }
            return filtering ? "+\(more) more" : "+\(more) more · type to filter"
        }

        public var ids: [String] { rows.map(\.id) }
    }

    /// `sessions` in recency order (`SessionRecency.sorted`), those that need you first (in the same order), the one in
    /// the pill among them, capped at `cap`. `query` keeps the sessions every word of it names: a word is part of the
    /// title, the two-letter id, the repo, or what the row says.
    public static func listing(
        sessions: [Session], current: String?, query: String = "", cap: Int = maxRows
    ) -> Listing {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let rows = sessions.map { session in
            Row(
                id: session.id, title: session.title, state: session.state.state,
                guessed: session.state.source == .guessed, note: note(of: session), repo: session.placeRepo,
                shortID: session.shortID, current: session.id == current, needsYou: needsYou(session.state.state)
            )
        }
        let matching = rows.filter { row in
            let haystack = [row.title, row.shortID ?? "", row.repo?.slug ?? "", row.note ?? ""].joined(separator: " ")
                .lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
        let ordered = matching.filter(\.needsYou) + matching.filter { !$0.needsYou }
        let shown = Array(ordered.prefix(max(cap, 0)))
        return Listing(rows: shown, more: ordered.count - shown.count, total: rows.count)
    }

    /// The row the keyboard starts on: the first one that is not the session you are in (the likeliest target), or the
    /// only one.
    public static func startCursor(_ listing: Listing) -> Int? {
        if let other = listing.rows.firstIndex(where: { !$0.current }) { return other }
        return listing.rows.isEmpty ? nil : 0
    }
}

/// The popover's keyboard: `j` `k` and the arrows (`⌃n` `⌃p`) move, `↩` goes to the row, `⎋` closes. Typing filters: a
/// `/` or any other letter starts the filter, after which every letter is text (so a title can contain `j`) and the
/// arrows still move; `⌫` takes a letter back and, at the last one, leaves the filter.
public struct SessionPillPicker: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Used; the list may have changed (the query).
        case handled
        case close
        /// Go to this session and close.
        case select(String)
    }

    public private(set) var query = ""
    public private(set) var filtering = false
    /// Where the keyboard is in the list; nil until it moved (the sunken row is then the session you are in).
    public private(set) var cursor: Int?

    public init() {}

    /// Opened to type (`/`): the filter is on from the start.
    public init(filtering: Bool) { self.filtering = filtering }

    /// `ids` are the rows listed now, in order.
    public mutating func handle(_ stroke: KeyStroke, ids: [String], start: Int?) -> Outcome {
        let plain = stroke.modifiers.isEmpty
        switch stroke {
        case .escape:
            return .close
        case KeyStroke("CR"):
            guard let index = cursor ?? start, ids.indices.contains(index) else { return .close }
            return .select(ids[index])
        case KeyStroke("Down"), KeyStroke("n", .control):
            move(1, count: ids.count, start: start)
        case KeyStroke("Up"), KeyStroke("p", .control):
            move(-1, count: ids.count, start: start)
        case KeyStroke("BS"):
            guard filtering else { break }
            if query.isEmpty { filtering = false } else { query.removeLast() }
            cursor = nil
        case KeyStroke("j") where plain && !filtering:
            move(1, count: ids.count, start: start)
        case KeyStroke("k") where plain && !filtering:
            move(-1, count: ids.count, start: start)
        case KeyStroke("/") where plain && !filtering:
            filtering = true
        default:
            let text = stroke.key == "Space" ? " " : stroke.key
            let printable = !stroke.isNamed || stroke.key == "Space"
            guard printable, stroke.modifiers.subtracting(.shift).isEmpty, text.count == 1 else { break }
            // A leading space is no word.
            guard !(text == " " && query.isEmpty) else { break }
            filtering = true
            query += text
            cursor = nil
        }
        return .handled
    }

    private mutating func move(_ step: Int, count: Int, start: Int?) {
        guard count > 0 else { return }
        let from = cursor ?? start ?? (step > 0 ? -1 : count)
        cursor = min(max(from + step, 0), count - 1)
    }
}
