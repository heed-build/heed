import Foundation

/// What the status bar has to say, as plain values, so the ladder can be decided without drawing anything.
public struct StatusBarContent: Equatable, Sendable {
    public struct Hint: Equatable, Sendable {
        public var key: String
        public var label: String
        public init(key: String, label: String) { (self.key, self.label) = (key, label) }
    }

    /// The mode pill's text.
    public var mode: String
    /// The session's id capsule (`ul`).
    public var sessionKey: String?
    /// The stepper, when the view has one: `3 of 14`.
    public var stepper: StatusStepper?
    /// Whether the stepper draws j and k keycaps (NORMAL) or chevron buttons.
    public var stepperKeycaps = true
    /// The crumb, or the words that stand where it is (a view's path, the typed `:` line).
    public var crumb: StatusCrumb?
    public var crumbText: String?
    public var sync: StatusSync?
    /// Whether the centre cluster has the Run split (a session with a worktree); the history glyph and the commands
    /// button are always there.
    public var hasRun = false
    /// The right column: a notice's text length (nil: none), the old diff block, the hints, a trailing position.
    public var noticeCharacters: Int?
    public var diff: StatusElements.Diff?
    /// The right rail's summary where the bar keeps one (`NarrowRail.barKeeps`).
    public var rail: RailBarSummary?
    public var hints: [Hint] = []
    public var position = ""
    /// A state that owns its keys draws one line of them in place of the hints: its length in characters.
    public var stripCharacters: Int?

    public init(mode: String) { self.mode = mode }
}

/// Estimated widths of the status bar's blocks, in points, from the characters in them. The view lays out with real
/// sizes (`CentredBarLayout`); these only decide what to drop, so they err a little wide.
public enum StatusBarMetrics {
    /// The advance of one character at the bar's sizes: the UI face at 11, 12.5 and 13, the mono face at 10.5, 11, 12.
    static let ui11 = 5.9, ui12 = 6.3, ui125 = 6.6, ui13 = 6.9, mono105 = 6.3, mono11 = 6.6, mono12 = 7.2

    static func chars(_ count: Int, _ advance: Double) -> Double { Double(count) * advance }

    /// The mode pill: padding 11 either side, bold mono 11 with half a point of tracking.
    static func pill(_ text: String) -> Double { chars(text.count, mono11 + 0.5) + 22 }

    /// A keycap: its text and 12 points of padding, at least 18 wide.
    static func keycap(_ text: String) -> Double { max(18, chars(text.count, mono105) + 12) }

    /// The left column's width for what is dropped.
    static func left(_ content: StatusBarContent, _ dropped: Set<StatusBarLadder.Step>) -> Double {
        var groups: [Double] = []
        // [mode, session key, stepper]
        var first = pill(content.mode)
        if content.sessionKey != nil { first += 10 + 28 }
        if let stepper = content.stepper, !dropped.contains(.stepper) {
            var width = chars(stepper.number.description.count, ui11 + 0.4)
            let words = dropped.contains(.stepperWords) ? "/\(stepper.count)" : " of \(stepper.count)"
            width += chars(words.count, ui11)
            if content.stepperKeycaps {
                if !dropped.contains(.stepperKeys) { width += 2 * (18 + 6) }
            } else {
                width += 2 * (22 + 6)
            }
            first += 10 + width
        }
        groups.append(first)
        // The crumb.
        if content.crumb != nil, dropped.contains(.crumb) {
            // gone (the typed `:` line, `crumbText`, is not a crumb and stays)
        } else if let crumb = content.crumb {
            var width = 0.0
            if let host = crumb.host { width += chars(host.count + 1, ui11) + 6 }
            width += 18 + 6
            if !dropped.contains(.repoName) { width += chars(crumb.repo.count, ui13) + 6 }
            if let folder = crumb.folder {
                width += 20 + 14 + 18 + 4
                var name = chars(folder.count, ui13 + 0.4)
                if dropped.contains(.folderTo70) { name = min(name, 70) } else if dropped.contains(.folderTo128) {
                    name = min(name, 128)
                }
                width += name
            }
            if let branch = crumb.branch { width += 20 + 14 + 18 + 4 + min(chars(branch.count, ui11), 150) }
            if crumb.pr != nil, !dropped.contains(.prSegment) {
                width += 8 + 22 + (dropped.contains(.prNumber) ? 0 : chars(String(crumb.pr ?? 0).count + 1, ui11))
            }
            groups.append(width)
        } else if let text = content.crumbText {
            groups.append(min(chars(text.count, ui13), 420))
        }
        if content.sync != nil, !dropped.contains(.sync) { groups.append(24) }
        // 16 outside a hairline, 10 inside.
        return groups.reduce(0, +) + Double(max(groups.count - 1, 0)) * (16 * 2 + 1)
    }

    static func right(_ content: StatusBarContent, _ dropped: Set<StatusBarLadder.Step>) -> Double {
        var parts: [Double] = []
        if let notice = content.noticeCharacters {
            parts.append(dropped.contains(.noticeText) ? 30 : min(chars(notice, ui125), 320) + 34)
        }
        if let rail = content.rail, !rail.isEmpty { parts.append(railWidth(rail, dropped)) }
        if let diff = content.diff, !dropped.contains(.diff) {
            var width = 18 + chars("+\(diff.added)".count + "−\(diff.removed)".count, ui125) + 14
            if !dropped.contains(.diffFiles) { width += chars(diff.filesText.count, ui125) + 7 }
            parts.append(width)
        }
        if !dropped.contains(.hintKeys) {
            for hint in content.hints {
                var width = hint.key.isEmpty ? 0 : keycap(hint.key) + 6
                if !dropped.contains(.hintWords) { width += chars(hint.label.count, ui125) }
                parts.append(width)
            }
        }
        if let strip = content.stripCharacters { parts.append(min(chars(strip, mono11 + 0.4), 700)) }
        if !content.position.isEmpty { parts.append(chars(content.position.count, ui125)) }
        return parts.reduce(0, +) + Double(max(parts.count - 1, 0)) * 22
    }

    /// The summary's sunken well: 8 of padding either side, and each glyph with the number after it, 10 apart.
    static func railWidth(_ rail: RailBarSummary, _ dropped: Set<StatusBarLadder.Step>) -> Double {
        var widths: [Double] = []
        for item in rail.items {
            switch item {
            case .pull: widths.append(16 + 6 + (rail.facts.pullCount > 1 ? 4 + chars(
                    String(rail.facts.pullCount).count,
                    ui12
                ) : 0))
            case .review: if !dropped.contains(.railReview) { widths.append(16) }
            case .ports:
                if !dropped.contains(.railPorts) { widths.append(16 + 4 + chars(String(rail.facts.ports).count, ui12)) }
            case .looseEnds: widths.append(16 + 4 + chars(String(rail.facts.looseEnds).count, ui12))
            }
        }
        guard !widths.isEmpty else { return 0 }
        return widths.reduce(0, +) + Double(widths.count - 1) * 10 + 16
    }

    /// The centre cluster: the history glyph, the Run split (`Run` and a duration or a verdict), the commands button
    /// and its key, 14 apart.
    static func centre(_ content: StatusBarContent, _ dropped: Set<StatusBarLadder.Step>) -> Double {
        var parts: [Double] = dropped.contains(.historyGlyph) ? [] : [24]
        if content.hasRun { parts.append(dropped.contains(.runWord) ? 78 : 106) }
        if !dropped.contains(.commands) { parts.append(24 + 2 + keycap(":")) }
        return parts.reduce(0, +) + Double(max(parts.count - 1, 0)) * 14
    }

    public static func widths(_ content: StatusBarContent, dropped: Set<StatusBarLadder.Step>) -> StatusBarLadder
        .Widths
    {
        .init(left: left(content, dropped), centre: centre(content, dropped), right: right(content, dropped))
    }

    /// What drops, and where the columns land, in a bar `barWidth` wide.
    public static func resolve(_ content: StatusBarContent, barWidth: Double) -> StatusBarLadder.Resolution {
        StatusBarLadder.resolve(barWidth: barWidth) { widths(content, dropped: $0) }
    }
}
