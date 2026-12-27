import Foundation

/// How a tab's panes are drawn in the room they get. The layout tree is the user's and is never rewritten: this is a
/// pure function of the area, the tree and what was shown a moment ago, so a window dragged narrow shows the focused
/// pane with a peek strip for each hidden one, and the split comes back by itself when the area widens
/// (`[panes] auto_tab`, `min_columns`, `min_rows`; docs/sessions/panes-and-tabs.md).
///
/// Four steps, from most to least shown: the whole tree; the tree without its plan pane (the plan folds first: its
/// minimum is a third of a terminal's, but it is the one pane a narrow window can do without); the panes stacked, each
/// split that does not fit side by side turned into one above the other (every pane still shown, when the area is tall
/// enough for `min_rows` rows in each); the focused pane alone.
/// Each step is left when the area is `hysteresis` smaller than what it needs and entered again when it is
/// `hysteresis` larger, in width and in height, so 24 points of play keep a drag across the line from flipping the
/// layout (and, with it, every hidden pty's size) back and forth.
public struct PanePresentation: Equatable, Sendable {
    public enum Mode: Int, Comparable, Sendable {
        /// Every pane in its place.
        case split
        /// The plan is a peek strip; the rest is still split.
        case planFolded
        /// Every pane is shown, the splits that do not fit side by side stacked one above the other (`shown`).
        case stacked
        /// The focused pane fills the area; every other is a peek strip.
        case zoomedWithPeek
        /// The user's own zoom (`PaneTab.zoomed`): one pane, no strips, and it wins over everything here.
        case userZoomed

        public static func < (lhs: Mode, rhs: Mode) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public var mode: Mode
    /// The tree to draw: the whole one, the one without its plan, or the focused pane alone.
    public var shown: PaneTree
    /// The panes held back as a strip each, in reading order. Empty in `split`, `stacked` and `userZoomed`.
    public var peeked: [PaneSpec]
    /// The least height a pane is given while `stacked` (`min_rows` rows, its header and padding); 0 otherwise.
    public var paneHeight = 0.0

    /// A peek strip's height.
    public static let stripHeight = 30.0
    /// How far either side of a threshold the area must go before the layout changes.
    public static let hysteresis = 12.0
    /// What a pane keeps around its terminal (the ring's margin and the terminal's own padding), in points.
    public static let padding = 16.0
    /// The plan pane's own minimum: it is text, not a terminal.
    public static let planMinimum = 220.0
    public static let divider = 1.0
    /// The setting's default and bounds.
    public static let defaultMinColumns = 60
    public static let columnBounds = 20 ... 200
    public static let defaultMinRows = 8
    public static let rowBounds = 3 ... 100
    /// A pane header's height when the input does not say (a tab with no bar: the headers hold the tab's controls).
    public static let defaultHeaderHeight = PaneChrome.headerHeightWithTools

    /// What the panes of a tab ask of the presentation.
    public struct Input: Equatable, Sendable {
        public var tree: PaneTree
        public var focused: String
        public var userZoomed: Bool
        public var autoTab: Bool
        /// The width of the room the panes get: measured at the panes, after the plan and the rails took theirs.
        public var area: Double
        /// A terminal cell's width in points, as the terminal measures it.
        public var cellWidth: Double
        public var minColumns: Int
        /// The height of the same room, and a terminal cell's height: what stacking needs. 0 means unknown, and then
        /// nothing is stacked (a narrow tab folds to the focused pane as it did before stacking).
        public var height: Double
        public var cellHeight: Double
        public var minRows: Int
        public var headerHeight: Double

        public init(
            tree: PaneTree, focused: String, userZoomed: Bool = false, autoTab: Bool = true, area: Double,
            cellWidth: Double, minColumns: Int = PanePresentation.defaultMinColumns, height: Double = 0,
            cellHeight: Double = 0, minRows: Int = PanePresentation.defaultMinRows,
            headerHeight: Double = PanePresentation.defaultHeaderHeight
        ) {
            self.height = height
            self.cellHeight = cellHeight
            self.minRows = minRows
            self.headerHeight = headerHeight
            self.tree = tree
            self.focused = focused
            self.userZoomed = userZoomed
            self.autoTab = autoTab
            self.area = area
            self.cellWidth = cellWidth
            self.minColumns = minColumns
        }
    }

    /// The smallest width `tree` can be drawn at with every pane at its minimum: the sum along horizontal splits (and
    /// their dividers), the widest along vertical ones.
    public static func minimumWidth(of tree: PaneTree, cellWidth: Double, columns: Int) -> Double {
        switch tree {
        case let .leaf(pane):
            return pane.role == .plan ? planMinimum : Double(columns) * cellWidth + padding
        case let .split(axis, first, second, _):
            let lhs = minimumWidth(of: first, cellWidth: cellWidth, columns: columns)
            let rhs = minimumWidth(of: second, cellWidth: cellWidth, columns: columns)
            return axis == .horizontal ? lhs + divider + rhs : max(lhs, rhs)
        }
    }

    /// The smallest height `tree` can be drawn at with every pane at `rows` rows: the sum down vertical splits (and
    /// their dividers), the tallest along horizontal ones.
    public static func minimumHeight(of tree: PaneTree, cellHeight: Double, rows: Int, header: Double) -> Double {
        switch tree {
        case .leaf:
            return Double(rows) * cellHeight + padding + header
        case let .split(axis, first, second, _):
            let lhs = minimumHeight(of: first, cellHeight: cellHeight, rows: rows, header: header)
            let rhs = minimumHeight(of: second, cellHeight: cellHeight, rows: rows, header: header)
            return axis == .vertical ? lhs + divider + rhs : max(lhs, rhs)
        }
    }

    /// `tree` with every horizontal split that does not fit in `width` turned into a vertical one: the first side
    /// above the second, the same ratio, so left to right becomes top to bottom and the pane numbers keep their order.
    /// What fits side by side stays so, and the vertical splits are left as they are. The shape is the tree's own
    /// (the same panes, the same nesting), so a split's path names the same split in both.
    public static func stacking(_ tree: PaneTree, fitting width: Double, cellWidth: Double, columns: Int) -> PaneTree {
        guard minimumWidth(of: tree, cellWidth: cellWidth, columns: columns) > width,
              case let .split(_, first, second, ratio) = tree else { return tree }
        return .split(
            .vertical, stacking(first, fitting: width, cellWidth: cellWidth, columns: columns),
            stacking(second, fitting: width, cellWidth: cellWidth, columns: columns), ratio: ratio
        )
    }

    /// `columns` read from the config: out-of-range values are clamped, so no setting can ask for a layout that never
    /// fits or always does.
    public static func clampedColumns(_ columns: Int) -> Int {
        min(max(columns, columnBounds.lowerBound), columnBounds.upperBound)
    }

    public static func clampedRows(_ rows: Int) -> Int {
        min(max(rows, rowBounds.lowerBound), rowBounds.upperBound)
    }

    /// What to draw. `previous` is the mode drawn last (nil at first): it is what makes the thresholds sticky.
    public static func resolve(_ input: Input, previous: Mode? = nil) -> PanePresentation {
        let whole = PanePresentation(mode: .split, shown: input.tree, peeked: [])
        let panes = input.tree.panes
        guard panes.count > 1 else { return whole }
        if input.userZoomed {
            guard let focused = panes.first(where: { $0.id == input.focused }) else { return whole }
            return PanePresentation(mode: .userZoomed, shown: .leaf(focused), peeked: [])
        }
        guard input.autoTab, input.cellWidth > 0, input.area > 0 else { return whole }
        let columns = clampedColumns(input.minColumns)
        let width = { (tree: PaneTree) in minimumWidth(of: tree, cellWidth: input.cellWidth, columns: columns) }
        let was = previous.flatMap { $0 == .userZoomed ? nil : $0 } ?? .split

        func holds(_ mode: Mode, need: Double, along room: Double? = nil) -> Bool {
            // Staying: the area may sag by the hysteresis. Coming back from a more folded step: it must clear it.
            let room = room ?? input.area
            return was <= mode ? room >= need - hysteresis : room > need + hysteresis
        }

        if holds(.split, need: width(input.tree)) { return whole }
        let focused = panes.first { $0.id == input.focused } ?? panes[0]
        let plans = panes.filter { $0.role == .plan && $0.id != focused.id }
        if !plans.isEmpty {
            var rest: PaneTree? = input.tree
            for plan in plans {
                rest = rest?.removing(plan.id)
            }
            if let rest, rest.panes.count > 1, holds(.planFolded, need: width(rest)) {
                return PanePresentation(mode: .planFolded, shown: rest, peeked: plans)
            }
        }
        if input.height > 0, input.cellHeight > 0 {
            let rows = clampedRows(input.minRows)
            // The splits that do not fit are turned at the width with the play on the side of the step already drawn.
            let room = input.area + (was == .stacked ? -hysteresis : hysteresis)
            let stack = stacking(input.tree, fitting: room, cellWidth: input.cellWidth, columns: columns)
            let tall = minimumHeight(of: stack, cellHeight: input.cellHeight, rows: rows, header: input.headerHeight)
            if stack != input.tree, holds(.stacked, need: width(stack)),
               holds(.stacked, need: tall, along: input.height)
            {
                return PanePresentation(
                    mode: .stacked, shown: stack, peeked: [],
                    paneHeight: Double(rows) * input.cellHeight + padding + input.headerHeight
                )
            }
        }
        return PanePresentation(
            mode: .zoomedWithPeek,
            shown: .leaf(focused),
            peeked: panes.filter { $0.id != focused.id }
        )
    }

    /// Whether the panes are drawn differently from the tree.
    public var folds: Bool { mode == .planFolded || mode == .zoomedWithPeek }

    /// Whether the tab is drawn from `shown` with every pane in it (the plan folded away, or the splits stacked).
    public var redrawn: Bool { mode == .planFolded || mode == .stacked }

    /// The pane focus moves to from `id` in `direction` while the panes are stacked: a stack is read top to bottom, so
    /// `h` and `k` go to the pane before and `l` and `j` to the one after (the numbers stay in order), and a split
    /// still side by side in `shown` keeps its own left and right. Nil at either end, and when not stacked.
    public func neighbor(of id: String, _ direction: PaneTree.Direction) -> String? {
        guard mode == .stacked else { return nil }
        return Self.stackedNeighbor(of: id, direction, in: shown)
    }

    public static func stackedNeighbor(of id: String, _ direction: PaneTree.Direction, in shown: PaneTree) -> String? {
        if let next = shown.neighbor(of: id, direction) { return next }
        let order = shown.panes.map(\.id)
        guard let index = order.firstIndex(of: id) else { return nil }
        let step = (direction == .left || direction == .up) ? -1 : 1
        return order.indices.contains(index + step) ? order[index + step] : nil
    }

    /// The height the strips take.
    public var stripsHeight: Double { Double(peeked.count) * Self.stripHeight }
}

/// What a peek strip says: the pane's number and name, its last line of output, and a dot when something happened
/// there while it was out of sight.
public struct PeekStrip: Equatable, Sendable {
    public enum Signal: Equatable, Sendable {
        case none
        /// New output since the pane was last shown.
        case output
        /// The agent asks: purple, with the question where there is one.
        case asks
    }

    public var number: Int
    public var name: String
    public var line: String
    public var signal: Signal

    public init(number: Int, name: String, line: String, signal: Signal) {
        self.number = number
        self.name = name
        self.line = line
        self.signal = signal
    }

    /// The whole sentence a screen reader says: `Pane 2, zsh: new output. Press to show it. codex-environments on
    /// main`.
    public var spoken: String {
        let what = switch signal {
        case .none: ""
        case .output: ", new output"
        case .asks: ", asks"
        }
        let tail = line.isEmpty ? "" : ": \(line)"
        return "Pane \(number), \(name)\(what)\(tail). Press to show it."
    }

    /// What a pane's screen says of it in one line: the last line with a letter or digit on it, without the colour
    /// tags a fixture's transcript carries.
    public static func lastLine(of screen: String) -> String {
        let plain = screen.replacingOccurrences(of: #"\{[a-z/]*\}"#, with: "", options: .regularExpression)
        let line = plain.split(whereSeparator: \.isNewline).reversed().lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains) }
        return line ?? ""
    }
}

public extension PaneTree {
    /// The direction from pane `from` to pane `id` when they are neighbours (what a peek strip's key hint says).
    func direction(from: String, to id: String) -> Direction? {
        [Direction.left, .right, .up, .down].first { neighbor(of: from, $0) == id }
    }
}

public extension PaneTree {
    /// How many terminal panes sit next to each other in the widest row of the tree: a horizontal split adds, a
    /// vertical stack is as wide as its widest side, a plan pane (text, not a terminal) counts none. At least 1.
    /// Zen sizes its centred column by it (`ZenColumns.at(width:cell:panes:)`); it reads the user's tree, not the
    /// presented one, so a drag across a fold threshold never moves the composition.
    var sideBySide: Int { max(1, Self.row(self)) }

    private static func row(_ tree: PaneTree) -> Int {
        switch tree {
        case let .leaf(pane): pane.role == .plan ? 0 : 1
        case let .split(axis, first, second, _):
            axis == .horizontal ? row(first) + row(second) : max(row(first), row(second))
        }
    }
}
