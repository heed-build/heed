import Foundation

/// The collapsed Sessions rail (64 pt): a column of tiles, each an org avatar with the session's two-letter id under
/// it and its state as a badge on the tile, in recency order (`SessionRecency`). Pure, so how many fit and what the
/// overflow says are tested apart from the view.
public enum CollapsedSessionRail {
    public static let tileSize = 30.0
    /// The state badge on a tile's corner.
    public static let badgeSize = 12.0
    /// A tile, the id under it and the padding around them.
    public static let entryHeight = 54.0
    public static let entryGap = 2.0
    /// What the toggle glyph at the top and the overflow chip at the foot take.
    public static let headerHeight = 48.0
    public static let footerHeight = 30.0

    public static var pitch: Double { entryHeight + entryGap }

    /// How many entries fit in a rail `height` tall; the overflow chip's room is kept when some would be left out.
    public static func capacity(height: Double, count: Int) -> Int {
        let room = height - headerHeight
        let all = Int(max(room, 0) / pitch)
        if count <= all { return count }
        return max(Int(max(room - footerHeight, 0) / pitch), 1)
    }

    /// The entries shown, and how many are left out (`+N`).
    public static func visible<T>(_ ordered: [T], height: Double) -> (shown: [T], more: Int) {
        let fit = capacity(height: height, count: ordered.count)
        return (Array(ordered.prefix(fit)), max(ordered.count - fit, 0))
    }

    /// The tile's tooltip: the title and the repo.
    public static func tooltip(title: String, repo: Repo?, id: String?) -> String {
        [title, repo?.slug, id.map { "(\($0))" }].compactMap(\.self).joined(separator: "\n")
    }
}
