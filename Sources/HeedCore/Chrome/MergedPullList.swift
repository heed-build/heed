import Foundation

/// The rail's list of finished pull requests (`96 merged`): a calm compact list, one line per PR, not a card each.
/// Pure,
/// so the line's words and the list's height are tested apart from the view.
public enum MergedPullList {
    public static let rowHeight = 30.0
    /// The most rows the list shows before it scrolls; the rest are virtualised (only what is on screen is built).
    public static let visibleRows = 9
    public static let peek = 14.0

    /// The list's height for `count` rows: all of them while they fit, else `visibleRows` and a peek at the next.
    public static func height(count: Int) -> Double {
        guard count > 0 else { return 0 }
        return count <= visibleRows ? Double(count) * rowHeight : Double(visibleRows) * rowHeight + peek
    }

    /// `docs-builder #5466`, the row's lead; `#5466` alone for the session's own repo (as an issue row does), so the
    /// title keeps the room.
    public static func lead(repo: String, number: Int, own: Bool = false) -> String {
        own ? "#\(number)" : "\(repo) #\(number)"
    }

    /// What the glyph says by its colour and the row's tooltip says in words.
    public enum Outcome: Equatable, Sendable {
        case merged, closed

        public var word: String { self == .merged ? "merged" : "closed" }
        public var symbol: String { self == .merged ? "arrow.triangle.merge" : "xmark.circle" }

        /// The outcome of a PR that is over, nil while it is open. A finished PR's card keeps its surface and
        /// outline; only its text steps back to the second ink and its status slot says this outcome. No whole-card
        /// opacity: over glass a dimmed card reads as a flat slab.
        public static func of(_ state: PullRequest.State) -> Outcome? {
            switch state {
            case .open: nil
            case .merged: .merged
            case .closed: .closed
            }
        }
    }
}
