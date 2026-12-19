import Foundation

/// The right cluster of a session row's title line, left to right:
/// `[extra repos] [external] [PR glyph] [pill or age] [key capsule]`. This is the one place that says how wide each
/// slot is and which items give way, in what order, when the rail narrows (design round 2: "when 248 wide we should
/// only
/// show high value icons to leave room for the title"). Pure, so the priority is tested apart from the view.
public enum RowCluster {
    public enum Item: Int, CaseIterable, Sendable {
        case extraRepos, external, pullMark, pill, key
    }

    /// A rail this wide or narrower (the island's width in pt) is narrow.
    public static let narrowWidth = 260.0
    /// The title keeps at least this many characters before a quiet item is dropped for it.
    public static let minTitleCharacters = 14
    /// A title character's width at the row's 13.5 pt.
    public static let characterWidth = 8.1

    /// Fixed slot widths, so the columns line up on the grid whatever the row holds: the PR glyph, the pill or age, and
    /// the key capsule always have their slot (the title never moves under them); the extra repos mark and the
    /// external glyph take theirs only on a row that has them.
    public static let slot: [Item: Double] = [
        .extraRepos: 38, .external: 18, .pullMark: 20, .pill: 48, .key: 28,
    ]
    /// A pill at a narrow width: an icon-only disc.
    public static let discWidth = 20.0
    public static let gap = 6.0

    public enum PillForm: Equatable, Sendable {
        /// Icon and time, or the plain age.
        case full
        /// Icon only, 20 pt.
        case disc
        case none
    }

    /// What a row holds.
    public struct Presence: Equatable, Sendable {
        public var extraRepos: Int
        public var hasExternal: Bool
        public var pull: PullMark
        /// The pill's kind; nil when the row has none (it may still show a plain age).
        public var pill: RowPill.Kind?
        /// A plain age shows in the pill's slot (no pill).
        public var hasAge: Bool
        /// What else sits on the title line before the cluster (a pin, its key, a host chip), in pt with their gaps.
        public var beside: Double

        public init(
            extraRepos: Int = 0, hasExternal: Bool = false, pull: PullMark = .none, pill: RowPill.Kind? = nil,
            hasAge: Bool = false, beside: Double = 0
        ) {
            self.beside = beside
            self.extraRepos = extraRepos
            self.hasExternal = hasExternal
            self.pull = pull
            self.pill = pill
            self.hasAge = hasAge
        }
    }

    public struct Layout: Equatable, Sendable {
        public var items: [Item]
        public var pill: PillForm
        /// The room the cluster takes, gaps included.
        public var width: Double

        public func shows(_ item: Item) -> Bool { items.contains(item) }
    }

    /// The items drawn, in an island `width` pt wide with the row's glyph column and (`keysAlways`) number slot before
    /// the title.
    ///
    /// Drop order, first to go: the extra repos mark (always in condensed and on a narrow rail; else when the title
    /// would fall short), the pills that are not high value
    /// (narrow), then the plain age, then the quiet PR glyph (a plain or merged PR, or none: its empty slot), then the
    /// external glyph, and
    /// then, when the title still has fewer than `minTitleCharacters`, a high-value pill shrinks to its disc. A PR
    /// glyph that says something (ready, changes, failing), the high-value pill and the key capsule never go.
    public static func layout(width: Double, dense: Bool, keysAlways: Bool, _ row: Presence) -> Layout {
        let narrow = width <= narrowWidth
        // The PR glyph's slot and the pill's are always there, so the title ends at one x on every row and the columns
        // line up; an empty slot is a blank of the same width.
        var items = Set<Item>([.key, .pill, .pullMark])
        if row.extraRepos > 0, !dense, !narrow { items.insert(.extraRepos) }
        if row.hasExternal { items.insert(.external) }
        var pill: PillForm = .full
        if narrow {
            // Never a pill for a state that is not high value; a plain age stays until the title needs its room.
            if let kind = row.pill { pill = kind.highValue ? .disc : .none } else if !row.hasAge { pill = .none }
        }
        // The title's room: the row's content, less the glyph column, its gap and the number slot.
        let content = width - 2 * RailGrid.contentEdge
        let before = SessionListLayout.glyphColumn + SessionListLayout.glyphGap + (keysAlways ? RailGrid.numberSlot : 0)
            + row.beside
        func total() -> Double { cluster(items, pill: pill) }
        func titleCharacters() -> Int { Int(max(0, content - before - total() - gap) / characterWidth) }
        // Quiet items give way for the title, in this order.
        if titleCharacters() < minTitleCharacters, items.contains(.extraRepos) { items.remove(.extraRepos) }
        if titleCharacters() < minTitleCharacters, row.pill == nil { pill = .none }
        let quiet: [Item] = [.extraRepos, .pullMark, .external].filter { item in
            switch item {
            case .pullMark: row.pull == .quiet || row.pull == .merged || row.pull == .none
            default: true
            }
        }
        for item in quiet where titleCharacters() < minTitleCharacters && items.contains(item) {
            items.remove(item)
        }
        if titleCharacters() < minTitleCharacters, pill == .full, row.pill?.highValue == true { pill = .disc }
        let ordered = Item.allCases.filter { items.contains($0) && ($0 != .pill || pill != .none) }
        return Layout(items: ordered, pill: pill, width: cluster(Set(ordered), pill: pill))
    }

    private static func cluster(_ items: Set<Item>, pill: PillForm) -> Double {
        var width = 0.0
        var count = 0
        for item in Item.allCases where items.contains(item) {
            if item == .pill {
                switch pill {
                case .full: width += slot[.pill]!
                case .disc: width += discWidth
                case .none: continue
                }
            } else {
                width += slot[item]!
            }
            count += 1
        }
        return width + gap * Double(max(0, count - 1))
    }
}

/// The mark that says a session touches more repos than the one it sits under (design round 2, 3b): only the other
/// repos' tiles, up to three overlapped, and a `+` when there are more. No text and no count.
public struct ExtraReposMark: Equatable, Sendable {
    public static let maxTiles = 3
    /// Each tile covers the one before by this much.
    public static let overlap = 6.0
    public static let tileSize = 14.0

    public var shown: [Repo]
    public var more: Bool
    public var tooltip: String

    /// Nil for a session in one repo.
    public static func of(extra: [Repo], rows: [RepoGlance.Row] = []) -> ExtraReposMark? {
        guard !extra.isEmpty else { return nil }
        var lines = ["Also touches: " + RepoGlance.names(extra)]
        for row in rows where row.status != .clean {
            lines.append("\(row.repo.name): \(row.word)")
        }
        return ExtraReposMark(
            shown: Array(extra.prefix(maxTiles)), more: extra.count > maxTiles, tooltip: lines.joined(separator: "\n")
        )
    }

    /// The drawn width: the tiles overlapped, and the plus after them.
    public var width: Double {
        let tiles = Double(shown.count)
        return ExtraReposMark.tileSize + (tiles - 1) * (ExtraReposMark.tileSize - ExtraReposMark.overlap)
            + (more ? 8 : 0)
    }
}
