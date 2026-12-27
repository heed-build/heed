import Foundation

/// The diff overlay below 900 pt: there is no room for the sidebar, so the overlay opens on a list of the changed
/// files, and a file's diff is a screen of its own that ⎋ leaves for the list. All of it is pure: the rows, the
/// bar, and the state of which screen is up.
public enum DiffScreen: Equatable, Sendable {
    /// The list of changed files (narrow windows only).
    case list
    /// One file's diff.
    case file
}

public enum DiffFileList {
    /// The card width from which the files are a sidebar beside the diff; under it they are a screen of their own.
    public static let sidebarFrom = 900.0

    /// Whether a card `cardWidth` points wide has the sidebar (the whole layout's one switch).
    public static func hasSidebar(cardWidth: Double) -> Bool { cardWidth >= sidebarFrom }

    /// The card's width in a window `windowWidth` wide (`ModalSize.wide`), as the overlay draws it.
    public static func cardWidth(windowWidth: Double) -> Double {
        Double(ModalSize.wide.width(in: CGFloat(windowWidth)))
    }

    /// What is on screen: the list only when there is no sidebar and no file has been opened.
    public static func showsList(_ screen: DiffScreen, cardWidth: Double) -> Bool {
        !hasSidebar(cardWidth: cardWidth) && screen == .list
    }

    /// What ⎋ does in the overlay: from a file on a narrow card it goes back to the list; everywhere else it closes.
    public enum Escape: Equatable, Sendable {
        case backToList, close
    }

    public static func escape(_ screen: DiffScreen, cardWidth: Double) -> Escape {
        !hasSidebar(cardWidth: cardWidth) && screen == .file ? .backToList : .close
    }

    /// One row of the list.
    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String
        /// The directory with its trailing slash (empty at the root), drawn dimmed, and the file's name.
        public var directory: String
        public var name: String
        public var status: FileDiff.Status
        public var additions: Int
        public var deletions: Int
        public var binary: Bool
        public var staged: Bool
        /// The thin bar: how much of it is filled, and how much of the filled part is additions.
        public var bar: ChangeBar

        public var statsText: String {
            if binary { return "binary" }
            return deletions > 0 ? "+\(additions) −\(deletions)" : "+\(additions)"
        }
    }

    /// The bar's two segments as fractions of its width (green then red); they never sum past 1.
    public struct ChangeBar: Equatable, Sendable {
        public var added: Double
        public var deleted: Double
    }

    /// A file's bar: its size against the largest file's, with a floor so a one-line change still shows, split in
    /// proportion to what was added and deleted. A file with no change has an empty bar.
    public static func bar(additions: Int, deletions: Int, largest: Int) -> ChangeBar {
        let total = additions + deletions
        guard total > 0, largest > 0 else { return ChangeBar(added: 0, deleted: 0) }
        let filled = min(1, max(0.18, Double(total) / Double(largest)))
        let added = filled * Double(additions) / Double(total)
        return ChangeBar(added: added, deleted: filled - added)
    }

    /// `src/Views/DiffView.swift` as ("src/Views/", "DiffView.swift").
    public static func split(path: String) -> (directory: String, name: String) {
        guard let slash = path.lastIndex(of: "/") else { return ("", path) }
        let end = path.index(after: slash)
        return (String(path[..<end]), String(path[end...]))
    }

    public static func rows(_ files: [FileDiff]) -> [Row] {
        let largest = files.map { $0.additions + $0.deletions }.max() ?? 0
        return files.map { file in
            let parts = split(path: file.path)
            return Row(
                id: file.id, directory: parts.directory, name: parts.name, status: file.status,
                additions: file.additions, deletions: file.deletions, binary: file.binary, staged: file.staged,
                bar: bar(additions: file.additions, deletions: file.deletions, largest: largest)
            )
        }
    }

    /// The glyph that says what happened to a file, by its status.
    public static func glyph(_ status: FileDiff.Status) -> String {
        switch status {
        case .added: "plus"
        case .deleted: "minus"
        case .modified: "pencil"
        case .renamed: "arrow.right"
        }
    }

    /// The most the list's status cell and bar ask of a row, so the path gets the rest: used by the width invariant.
    public static let rowFixedWidth = 18.0 + 8 + 64 + 8 + 30 + 2 * 14.0
}
