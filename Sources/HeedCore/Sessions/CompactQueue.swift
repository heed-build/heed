import Foundation

/// The compact session list that Side and Slim draw over the focus (`QueueStrip`): a short scrollable list of rows,
/// each `[state glyph] title ... [repo pill] [id capsule]` with the agent's few words under the title. Pure, so what a
/// row says and what gives way when the window is narrow are tested apart from the view.
public enum CompactQueue {
    /// Every row is one height, with or without its second line, so the viewport and the scroll position are plain
    /// arithmetic and 15 rows or 500 cost the same.
    public static let rowHeight = 38.0
    /// How much of the next row shows under the last full one when the list scrolls: it says "there is more".
    public static let peek = 16.0

    /// The list's height for `count` sessions with `rows` visible at once.
    public static func viewportHeight(rows: Int, count: Int) -> Double {
        let visible = min(max(rows, 1), count)
        return Double(visible) * rowHeight + (count > visible ? peek : 0)
    }

    /// `2 of 15`; nil for an empty list.
    public static func position(cursor: Int, count: Int) -> String? {
        guard count > 0 else { return nil }
        return "\(min(max(cursor, 0), count - 1) + 1) of \(count)"
    }

    // MARK: A row

    /// What a row says, from its session.
    public struct Row: Equatable, Sendable {
        public var id: String
        public var title: String
        public var state: AgentState
        /// The agent's few words under the title (`asked a question`, `Bash`); nil for none.
        public var note: String?
        public var repo: Repo?
        public var shortID: String?

        public init(
            id: String, title: String, state: AgentState, note: String? = nil, repo: Repo? = nil,
            shortID: String? = nil
        ) {
            self.id = id
            self.title = title
            self.state = state
            self.note = note
            self.repo = repo
            self.shortID = shortID
        }

        public static func of(_ session: Session) -> Row {
            let reason = session.state.reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            return Row(
                id: session.id, title: session.title, state: session.state.state,
                note: (reason?.isEmpty ?? true) ? nil : reason, repo: session.placeRepo, shortID: session.shortID
            )
        }
    }

    // MARK: What gives way

    /// A title character at the row's 13 pt, and a repo name character at its 11.5 pt.
    public static let titleCharacter = 7.6
    public static let repoCharacter = 6.4
    /// The title keeps at least this many characters before the repo pill gives way for it.
    public static let minTitleCharacters = 14
    /// The longest repo name the pill spells out; a longer one is cut with an ellipsis.
    public static let maxRepoCharacters = 16
    /// The least of a name worth spelling: under this the pill is the tile alone.
    public static let minRepoCharacters = 5
    public static let tileSize = 14.0
    /// Gap between a row's parts.
    public static let gap = 6.0
    /// The id capsule's column, as the rail's (`SessionIDChip.columnWidth`).
    public static let idColumn = 28.0

    public enum RepoForm: Equatable, Sendable {
        /// The tile and the name, cut to `characters`.
        case named(characters: Int)
        /// The tile alone: the repo's colour and letter say it, the tooltip spells it.
        case tile
        case none
    }

    /// How much of the repo the row shows in a list `width` pt wide. The title wins: the repo pill gives up its name
    /// first (shortening, then the tile alone, then nothing) so the title never falls under `minTitleCharacters`; the
    /// id capsule and the state glyph never go.
    public static func repoForm(width: Double, hasRepo: Bool = true, hasID: Bool = true) -> RepoForm {
        guard hasRepo else { return .none }
        let content = width - 2 * RailGrid.contentEdge
        let fixed = SessionListLayout.glyphColumn + SessionListLayout.glyphGap + (hasID ? gap + idColumn : 0)
        let titleMin = Double(minTitleCharacters) * titleCharacter
        let room = content - fixed - titleMin - gap
        let named = room - tileSize - 5
        let characters = Int(named / repoCharacter)
        if characters >= minRepoCharacters { return .named(characters: min(characters, maxRepoCharacters)) }
        if room >= tileSize { return .tile }
        return .none
    }

    /// The repo name cut to `characters` with an ellipsis; a name that fits is whole.
    public static func cut(_ name: String, to characters: Int) -> String {
        guard characters > 1, name.count > characters else { return name }
        return String(name.prefix(characters - 1)) + "…"
    }
}
