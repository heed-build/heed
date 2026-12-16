/// How Settings' rail draws the page that is shown. The sunken well on a bare canvas does not reach 3:1 as a shape, so
/// a selected item is never carried by the well alone: its text is full strength and heavier, and with Increase
/// Contrast on the well gives way to an outline (or, while the keyboard is on the tree, the accent fill the selection
/// language already has).
public struct SettingsNavLook: Equatable, Sendable {
    /// The item's text is semibold.
    public let bold: Bool
    /// The item's text is the full-strength ink, not the quiet one.
    public let fullInk: Bool
    /// The accent outline, drawn when Increase Contrast is on and the item is not the accent-filled one.
    public let outlined: Bool

    public static func of(selected: Bool, keyboard: Bool, increaseContrast: Bool) -> SettingsNavLook {
        guard selected else { return SettingsNavLook(bold: false, fullInk: false, outlined: false) }
        return SettingsNavLook(bold: true, fullInk: true, outlined: increaseContrast && !keyboard)
    }
}

/// How many columns of groups a page's content flows in: one at narrow widths, two where each column keeps
/// `minimum` points.
public enum SettingsColumnPlan {
    public static let minimumColumn = 440.0
    public static let gap = 44.0
    public static let maximum = 2

    public static func columns(width: Double) -> Int {
        guard width.isFinite, width > 0 else { return 1 }
        let fit = Int((width + gap) / (minimumColumn + gap))
        return max(1, min(maximum, fit))
    }

    /// Which column each block (by height, top to bottom) goes in, keeping their order and filling the columns to
    /// about the same height: a block stays in the column while it is at least half inside the column's share.
    public static func assign(heights: [Double], columns: Int) -> [Int] {
        guard columns > 1 else { return heights.map { _ in 0 } }
        let target = heights.reduce(0, +) / Double(columns)
        var column = 0, filled = 0.0
        var result: [Int] = []
        for height in heights {
            if column < columns - 1, filled > 0, filled + height / 2 > target {
                column += 1
                filled = 0
            }
            result.append(column)
            filled += height
        }
        return result
    }
}
