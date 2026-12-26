import Foundation
@testable import HeedCore
import Testing

/// A tab with split panes in a narrow area shows the focused pane and a strip for each other (`PanePresentation`): a
/// pure function of the area, the tree and what was drawn last, so it is tested without a screen.
struct PanePresentationTests {
    static let cell = 7.2
    static let agent = PaneSpec(id: "a", role: .agent, title: "claude", directory: "/w")
    static let shell = PaneSpec(id: "z", role: .shell, title: "zsh", directory: "/w")
    static let third = PaneSpec(id: "t", role: .task, title: "tests", directory: "/w")
    static let plan = PaneSpec(id: "p", role: .plan, title: "plan", directory: "/w")

    static let two: PaneTree = .split(.horizontal, .leaf(agent), .leaf(shell), ratio: 0.5)
    static let three: PaneTree = .split(
        .horizontal, .leaf(agent), .split(.horizontal, .leaf(shell), .leaf(third), ratio: 0.5), ratio: 0.5
    )
    static let withPlan: PaneTree = .split(.horizontal, two, .leaf(plan), ratio: 0.7)
    static let stacked: PaneTree = .split(.vertical, .leaf(agent), .leaf(shell), ratio: 0.5)

    static var leaf: Double { 60 * cell + PanePresentation.padding }

    func resolve(
        _ tree: PaneTree, area: Double, focused: String = "a", zoomed: Bool = false, auto: Bool = true,
        columns: Int = 60, previous: PanePresentation.Mode? = nil
    ) -> PanePresentation {
        PanePresentation.resolve(
            .init(
                tree: tree, focused: focused, userZoomed: zoomed, autoTab: auto, area: area, cellWidth: Self.cell,
                minColumns: columns
            ),
            previous: previous
        )
    }

    // MARK: Thresholds

    @Test func minimumWidthSumsAlongHorizontalSplitsAndTakesTheWidestAcrossVertical() {
        let width = { PanePresentation.minimumWidth(of: $0, cellWidth: Self.cell, columns: 60) }
        #expect(width(.leaf(Self.agent)) == Self.leaf)
        #expect(width(Self.two) == 2 * Self.leaf + 1)
        #expect(width(Self.three) == 3 * Self.leaf + 2)
        #expect(width(Self.stacked) == Self.leaf)
        #expect(width(.leaf(Self.plan)) == PanePresentation.planMinimum)
    }

    @Test func twoPanesSplitWhenTheyFitAndFoldWhenTheyDoNot() {
        let need = 2 * Self.leaf + 1
        #expect(resolve(Self.two, area: need + 50).mode == .split)
        #expect(resolve(Self.two, area: need).mode == .split)
        let narrow = resolve(Self.two, area: need - 100)
        #expect(narrow.mode == .zoomedWithPeek)
        #expect(narrow.shown == .leaf(Self.agent))
        #expect(narrow.peeked == [Self.shell])
    }

    @Test func aSingleOrStackedFitPaneIsNeverFolded() {
        #expect(resolve(.leaf(Self.agent), area: 100).mode == .split)
        #expect(resolve(Self.stacked, area: Self.leaf + 5).mode == .split)
        #expect(resolve(Self.stacked, area: Self.leaf - 50).mode == .zoomedWithPeek)
    }

    @Test func threePanesNeedThreeTimesTheMinimum() {
        let need = 3 * Self.leaf + 2
        #expect(resolve(Self.three, area: need).mode == .split)
        let two = 2 * Self.leaf + 1
        // Room for two of three is not room for three.
        let folded = resolve(Self.three, area: two + 20)
        #expect(folded.mode == .zoomedWithPeek)
        #expect(folded.peeked.map(\.id) == ["z", "t"])
    }

    @Test func minColumnsMovesTheLine() {
        let area = 2 * (40 * Self.cell + PanePresentation.padding) + 1
        #expect(resolve(Self.two, area: area, columns: 40).mode == .split)
        #expect(resolve(Self.two, area: area, columns: 60).mode == .zoomedWithPeek)
        // A setting outside the bounds is clamped, not obeyed.
        #expect(PanePresentation.clampedColumns(5) == 20)
        #expect(PanePresentation.clampedColumns(900) == 200)
    }

    // MARK: Hysteresis

    @Test func theLayoutHoldsInsideThe24PointsOfPlay() {
        let need = 2 * Self.leaf + 1
        let h = PanePresentation.hysteresis
        // Split stays split until the area is 12 under what it needs.
        #expect(resolve(Self.two, area: need - h + 1, previous: .split).mode == .split)
        #expect(resolve(Self.two, area: need - h - 1, previous: .split).mode == .zoomedWithPeek)
        // Folded stays folded until the area is 12 over it.
        #expect(resolve(Self.two, area: need + h - 1, previous: .zoomedWithPeek).mode == .zoomedWithPeek)
        #expect(resolve(Self.two, area: need + h + 1, previous: .zoomedWithPeek).mode == .split)
    }

    @Test func aDragAcrossTheLineChangesTheLayoutOnceNotPerFrame() {
        let need = 2 * Self.leaf + 1
        var mode: PanePresentation.Mode?
        var changes = 0
        // Wobble by 20 points around the line, then settle wide.
        let down = Array(stride(from: need + 10, through: need - 10, by: -2.0))
        let up = Array(stride(from: need - 10, through: need + 10, by: 2.0))
        for area in down + up {
            let next = resolve(Self.two, area: area, previous: mode).mode
            if next != mode { changes += 1 }
            mode = next
        }
        #expect(changes == 1, "one commit to split, none while the drag stays inside the play")
        #expect(mode == .split)
    }

    // MARK: The user's zoom, focus, the plan

    @Test func theUsersOwnZoomWinsAndShowsNoStrips() {
        let zoomed = resolve(Self.two, area: 2000, focused: "z", zoomed: true)
        #expect(zoomed.mode == .userZoomed)
        #expect(zoomed.shown == .leaf(Self.shell))
        #expect(zoomed.peeked.isEmpty)
        #expect(resolve(Self.two, area: 300, zoomed: true).peeked.isEmpty)
    }

    @Test func theVisiblePaneIsTheFocusedOne() {
        let first = resolve(Self.two, area: 500, focused: "a")
        let second = resolve(Self.two, area: 500, focused: "z")
        #expect(first.shown == .leaf(Self.agent) && first.peeked == [Self.shell])
        #expect(second.shown == .leaf(Self.shell) && second.peeked == [Self.agent])
        // A focus the tree does not hold falls back to the first pane rather than showing nothing.
        #expect(resolve(Self.two, area: 500, focused: "gone").shown == .leaf(Self.agent))
    }

    @Test func theTreeIsNeverRewritten() {
        let before = Self.three
        _ = resolve(Self.three, area: 400)
        #expect(Self.three == before)
        #expect(resolve(Self.three, area: 400).shown.panes.count == 1)
    }

    @Test func thePlanFoldsFirst() {
        let both = 2 * Self.leaf + 1
        let all = both + 1 + PanePresentation.planMinimum
        #expect(resolve(Self.withPlan, area: all).mode == .split)
        // Without room for the plan the two terminals stay split and the plan is a strip.
        let folded = resolve(Self.withPlan, area: both + 40)
        #expect(folded.mode == .planFolded)
        #expect(folded.shown == Self.two)
        #expect(folded.peeked == [Self.plan])
        // Without room for two terminals the focused pane is alone, the plan and the other a strip each.
        let alone = resolve(Self.withPlan, area: both - 100)
        #expect(alone.mode == .zoomedWithPeek)
        #expect(alone.peeked.map(\.id) == ["z", "p"])
    }

    @Test func aFocusedPlanIsNotFolded() {
        let result = resolve(Self.withPlan, area: 2 * Self.leaf + 41, focused: "p")
        #expect(result.mode == .zoomedWithPeek)
        #expect(result.shown == .leaf(Self.plan))
    }

    @Test func settingOffKeepsTheSqueezedSplit() {
        #expect(resolve(Self.two, area: 300, auto: false).mode == .split)
        #expect(resolve(Self.two, area: 300, auto: false).peeked.isEmpty)
        // The user's zoom is theirs either way.
        #expect(resolve(Self.two, area: 300, zoomed: true, auto: false).mode == .userZoomed)
    }

    @Test func aNeighbourIsNamedByItsDirection() {
        #expect(Self.two.direction(from: "a", to: "z") == .right)
        #expect(Self.two.direction(from: "z", to: "a") == .left)
        #expect(Self.stacked.direction(from: "a", to: "z") == .down)
        #expect(Self.three.direction(from: "a", to: "t") == nil)
    }

    // MARK: The strip's words

    @Test func aStripReadsTheLastLineWithoutColourTags() {
        let screen = "{dim}old{/}\n{green}you@mac{/} codex-environments on main ❯\n  \n╰──────╯\n"
        #expect(PeekStrip.lastLine(of: screen) == "you@mac codex-environments on main ❯")
        #expect(PeekStrip.lastLine(of: "") == "")
    }

    @Test func theSpokenLabelIsTheWholeSentence() {
        let asks = PeekStrip(number: 1, name: "claude", line: "which of the two?", signal: .asks)
        #expect(asks.spoken == "Pane 1, claude, asks: which of the two?. Press to show it.")
        let quiet = PeekStrip(number: 2, name: "zsh", line: "", signal: .none)
        #expect(quiet.spoken == "Pane 2, zsh. Press to show it.")
        #expect(PeekStrip(number: 2, name: "zsh", line: "ok", signal: .output).spoken.contains("new output"))
    }

    // MARK: Config

    @Test func panesConfigDefaultsAndParses() {
        #expect(HeedConfig.default.panes == PaneSettings(autoTab: true, minColumns: 60))
        let source = """
        [panes]
        auto_tab = false
        min_columns = 80
        """
        #expect(ConfigLoader.decode(source).config?.panes == PaneSettings(autoTab: false, minColumns: 80))
        let (_, problems) = ConfigLoader.decode("[panes]\nmin_columns = 3\n")
        #expect(problems.map(\.path) == ["panes.min_columns"])
    }
}

/// The view reads the presentation instead of drawing the tree as it is. The app target cannot be linked here, so this
/// reads its source, as the other guards do.
struct PanePresentationGuardTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func source(_ path: String) -> String {
        (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    @Test func theCenterAreaDrawsThroughPanePresentation() {
        let area = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        #expect(area.contains("PanePresentation.resolve("))
        #expect(area.contains("PanePeekStrips("))
        #expect(area.contains("presentation.shown"))
        #expect(area.contains("model.config.panes.autoTab"))
    }

    @Test func theStripsAreQuietAndNamed() {
        let strips = Self.source("Sources/HeedApp/Views/PanePeekStrips.swift")
        #expect(strips.contains(".accessibilityLabel(strip.spoken)"))
        #expect(strips.contains(".help("))
        #expect(strips.contains("heedSelected"))
        // No left accent bars, no cards of its own.
        #expect(!strips.contains("Rectangle().fill"))
        #expect(!strips.contains(".onTapGesture"))
    }
}
