import Foundation

/// The keys of Browse's jump sheet (third width: the rail's content as a sheet over the list). The rows are the saved
/// queries, then the scopes, in the order the sheet draws them; the cursor is one number over them all.
public enum BrowseJumpKeys {
    public enum Action: Equatable, Sendable {
        case none
        /// ⎋ or q: the sheet closes.
        case close
        /// ↩ on the row at this index.
        case choose(Int)
        /// `/` or ⌘K: the sheet closes and the typing jump (⌘K) opens.
        case search
    }

    /// The row the cursor starts on: the one that is on now, else the first.
    public static func start(active: Int?) -> Int { active ?? 0 }

    /// One key on a sheet of `count` rows: j k and the arrows move (no wrapping: the ends stop), gg and G are the first
    /// and the last row's, ↩ chooses, ⎋ and q close.
    public static func handle(_ stroke: KeyStroke, cursor: inout Int, count: Int) -> Action {
        let last = max(count - 1, 0)
        cursor = min(max(cursor, 0), last)
        switch stroke {
        case .escape, KeyStroke("q"): return .close
        case KeyStroke("CR"): return count == 0 ? .none : .choose(cursor)
        case KeyStroke("j"), KeyStroke("Down"), KeyStroke("n", .control): cursor = min(cursor + 1, last)
        case KeyStroke("k"), KeyStroke("Up"), KeyStroke("p", .control): cursor = max(cursor - 1, 0)
        case KeyStroke("G"): cursor = last
        case KeyStroke("/"), KeyStroke("k", .command): return .search
        default: break
        }
        return .none
    }
}
