import Foundation

/// The status bar's three columns and what yields when the window narrows.
///
/// The bar is `[left] [centre cluster] [right]`. The left and right columns share the free space equally (`1fr auto
/// 1fr`, each at least its own content), so the cluster sits on the bar's centre; when the left column needs more
/// than its half the cluster shifts right by the missing amount and never overlaps it. `place` is that arithmetic and
/// `resolve` the ladder: the list of things that give way, in order, until the bar fits. The numbers come from the
/// design's measured sweep (`design-r2/statusbar4`: sweep4.json, bars-info.json); the order is the one it measured.
///
/// Pure: the view measures (or estimates, `StatusBarMetrics`) the three widths for a set of dropped steps and draws
/// what comes back.
public enum StatusBarLadder {
    /// One thing that gives way. Declared in the order the ladder applies them.
    public enum Step: Int, CaseIterable, Hashable, Sendable {
        /// The PR number goes; its glyph stays.
        case prNumber
        /// The diff's file count.
        case diffFiles
        /// The stepper's "of 14" becomes "/14".
        case stepperWords
        /// The folder name is cut to 128 pt.
        case folderTo128
        /// The diff's proportion bar.
        case diffBar
        /// The repo's name; its tile stays.
        case repoName
        /// The notice's text, down to its glyph.
        case noticeText
        /// The hints' words; their keycaps stay.
        case hintWords
        /// The Run word; its glyph stays.
        case runWord
        /// The stepper's j and k keycaps.
        case stepperKeys
        /// The sync's dirty dot.
        case dirtyDot
        /// The folder name is cut to 70 pt.
        case folderTo70
        /// The whole PR segment.
        case prSegment
        /// The hints altogether.
        case hintKeys
        /// The commands button.
        case commands
        /// The diff block.
        case diff
        /// The sync block.
        case sync
        /// The right rail's summary gives up its review glyph, then its ports (the PR and the loose ends never go).
        case railReview
        case railPorts
        /// What the narrow windows give up last, so the mode, the Run split and the rail's summary stay: the stepper,
        /// the
        /// history glyph and then the whole crumb (a session's folder, branch and PR).
        case stepper
        case historyGlyph
        case crumb

        /// A soft step is kept for the cluster's centring: it is taken when the bar overflows or when the cluster is
        /// off the window's centre. A hard one is taken only when the bar would overflow. The soft ones are all on
        /// the left, where they buy the centre; the right yields only when it must.
        public var isSoft: Bool { rawValue <= Step.repoName.rawValue }
    }

    /// The width of each column for a set of dropped steps.
    public struct Widths: Equatable, Sendable {
        public var left: Double
        public var centre: Double
        public var right: Double
        public init(left: Double, centre: Double, right: Double) {
            (self.left, self.centre, self.right) = (left, centre, right)
        }
    }

    /// Where the centre cluster lands.
    public struct Placement: Equatable, Sendable {
        /// The cluster's left edge, from the bar's left edge.
        public var centreMinX: Double
        /// How far the cluster's middle is right of the bar's middle (never negative: it only shifts right).
        public var shift: Double
        /// The columns need more than the bar has.
        public var overflow: Bool
        public var isCentred: Bool { abs(shift) <= tolerance }
        /// The width each column is given.
        public var leftColumn: Double
        public var rightColumn: Double
    }

    /// The bar's padding either side, and the gap between the columns.
    public static let padding = 8.0
    public static let gap = 24.0
    /// How far from the centre counts as centred.
    public static let tolerance = 0.75

    /// The `1fr auto 1fr` arithmetic.
    public static func place(barWidth: Double, widths: Widths) -> Placement {
        let inner = barWidth - 2 * padding
        let free = inner - widths.centre - 2 * gap
        let half = free / 2
        var leftColumn = widths.left
        var rightColumn = widths.right
        if widths.left <= half, widths.right <= half {
            (leftColumn, rightColumn) = (half, half)
        } else if widths.left > half {
            rightColumn = max(widths.right, free - widths.left)
        } else {
            leftColumn = max(widths.left, free - widths.right)
        }
        let minX = padding + leftColumn + gap
        let shift = minX + widths.centre / 2 - barWidth / 2
        let overflow = widths.left + widths.centre + widths.right + 2 * gap > inner + 0.5
        return Placement(
            centreMinX: minX, shift: shift, overflow: overflow, leftColumn: leftColumn, rightColumn: rightColumn
        )
    }

    public struct Resolution: Equatable, Sendable {
        public var dropped: Set<Step>
        public var placement: Placement
        public var widths: Widths
    }

    /// Takes the steps in order, each while its condition holds: a soft step while the bar overflows or the cluster is
    /// off the centre, a hard one while it overflows. `measure` gives the columns' widths for the steps taken so far.
    public static func resolve(barWidth: Double, measure: (Set<Step>) -> Widths) -> Resolution {
        var dropped = Set<Step>()
        var widths = measure(dropped)
        var placement = place(barWidth: barWidth, widths: widths)
        for step in Step.allCases {
            let needed = step.isSoft ? placement.overflow || !placement.isCentred : placement.overflow
            guard needed else { continue }
            dropped.insert(step)
            widths = measure(dropped)
            placement = place(barWidth: barWidth, widths: widths)
        }
        return Resolution(dropped: dropped, placement: placement, widths: widths)
    }
}
