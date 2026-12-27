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
    static let cellHeight = 15.0
    static let header = 40.0
    /// What one pane asks of a stack's height at 8 rows.
    static var rowsHeight: Double { 8 * cellHeight + PanePresentation.padding + header }

    func resolve(
        _ tree: PaneTree, area: Double, focused: String = "a", zoomed: Bool = false, auto: Bool = true,
        columns: Int = 60, height: Double = 0, rows: Int = 8, previous: PanePresentation.Mode? = nil
    ) -> PanePresentation {
        PanePresentation.resolve(
            .init(
                tree: tree, focused: focused, userZoomed: zoomed, autoTab: auto, area: area, cellWidth: Self.cell,
                minColumns: columns, height: height, cellHeight: height > 0 ? Self.cellHeight : 0, minRows: rows,
                headerHeight: Self.header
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

    // MARK: Stacking

    /// A width that holds no two terminals side by side but one.
    static var narrow: Double { leaf + 30 }

    @Test func tallEnoughStacksInsteadOfFolding() {
        let tall = 2 * Self.rowsHeight + 1
        let stacked = resolve(Self.two, area: Self.narrow, height: tall + 50)
        #expect(stacked.mode == .stacked)
        #expect(stacked.shown == .split(.vertical, .leaf(Self.agent), .leaf(Self.shell), ratio: 0.5))
        #expect(stacked.peeked.isEmpty)
        #expect(stacked.paneHeight == Self.rowsHeight)
        #expect(stacked.redrawn && !stacked.folds)
        // The line is the two panes at their rows (a first draw has the play of a split on its side).
        #expect(resolve(Self.two, area: Self.narrow, height: tall).mode == .stacked)
        #expect(resolve(Self.two, area: Self.narrow, height: tall - PanePresentation.hysteresis - 1)
            .mode == .zoomedWithPeek)
    }

    @Test func tooShortFallsBackToTheFocusedPaneAndStrips() {
        let short = resolve(Self.two, area: Self.narrow, height: Self.rowsHeight + 40)
        #expect(short.mode == .zoomedWithPeek)
        #expect(short.shown == .leaf(Self.agent) && short.peeked == [Self.shell])
        // An unknown height never stacks.
        #expect(resolve(Self.two, area: Self.narrow).mode == .zoomedWithPeek)
    }

    @Test func minRowsMovesTheHeightLine() {
        let height = 2 * (4 * Self.cellHeight + PanePresentation.padding + Self.header) + 1
        #expect(resolve(Self.two, area: Self.narrow, height: height, rows: 4).mode == .stacked)
        #expect(resolve(Self.two, area: Self.narrow, height: height, rows: 8).mode == .zoomedWithPeek)
        #expect(PanePresentation.clampedRows(1) == 3)
        #expect(PanePresentation.clampedRows(500) == 100)
    }

    @Test func aWideEnoughAreaStaysSplitHoweverTall() {
        #expect(resolve(Self.two, area: 2 * Self.leaf + 1, height: 2000).mode == .split)
    }

    @Test func threePanesInARowBecomeAColumnOfThree() {
        let tall = 3 * Self.rowsHeight + 2
        let column = resolve(Self.three, area: Self.narrow, height: tall)
        #expect(column.mode == .stacked)
        #expect(column.shown.panes.map(\.id) == ["a", "z", "t"])
        #expect(column.shown == .split(
            .vertical, .leaf(Self.agent),
            .split(.vertical, .leaf(Self.shell), .leaf(Self.third), ratio: 0.5), ratio: 0.5
        ))
        // Room for two of three rows is not room for three.
        #expect(resolve(Self.three, area: Self.narrow, height: tall - PanePresentation.hysteresis - 1)
            .mode == .zoomedWithPeek)
    }

    @Test func aMixedTreeTurnsOnlyTheSplitsThatDoNotFit() {
        // [agent | [shell over tests]] in a room that holds one terminal: the outer split turns, the inner one is as it
        // was.
        let mixed: PaneTree = .split(
            .horizontal, .leaf(Self.agent),
            .split(.vertical, .leaf(Self.shell), .leaf(Self.third), ratio: 0.3), ratio: 0.4
        )
        let result = resolve(mixed, area: Self.narrow, height: 3 * Self.rowsHeight + 2)
        #expect(result.mode == .stacked)
        #expect(result.shown == .split(
            .vertical, .leaf(Self.agent),
            .split(.vertical, .leaf(Self.shell), .leaf(Self.third), ratio: 0.3), ratio: 0.4
        ))
        // Two terminals side by side that fit stay side by side while the third turns under them.
        let wide: PaneTree = .split(.vertical, Self.two, .leaf(Self.third), ratio: 0.6)
        let area = 2 * Self.leaf + 1
        #expect(resolve(wide, area: area, height: 900).mode == .split)
        let outer: PaneTree = .split(.horizontal, Self.two, .leaf(Self.third), ratio: 0.6)
        let partial = resolve(outer, area: area + 20, height: 2 * Self.rowsHeight + 1)
        #expect(partial.mode == .stacked)
        #expect(partial.shown == .split(.vertical, Self.two, .leaf(Self.third), ratio: 0.6))
    }

    @Test func theShapeAndPathsOfTheTreeSurviveStacking() {
        let result = resolve(Self.three, area: Self.narrow, height: 2000)
        func shape(_ tree: PaneTree) -> [String] {
            switch tree {
            case let .leaf(pane): [pane.id]
            case let .split(_, a, b, _): ["("] + shape(a) + shape(b) + [")"]
            }
        }
        #expect(shape(result.shown) == shape(Self.three))
        // The tree itself is never rewritten.
        #expect(result.shown.ratio(at: [.second]) == Self.three.ratio(at: [.second]))
    }

    @Test func stackingHasTheSameTwelvePointsOfPlayInBothAxes() {
        let h = PanePresentation.hysteresis
        let tall = 2 * Self.rowsHeight + 1
        // Height: stacked holds until 12 under its need, folded needs 12 over it.
        #expect(resolve(Self.two, area: Self.narrow, height: tall - h + 1, previous: .stacked).mode == .stacked)
        #expect(resolve(Self.two, area: Self.narrow, height: tall - h - 1, previous: .stacked).mode == .zoomedWithPeek)
        #expect(
            resolve(Self.two, area: Self.narrow, height: tall + h - 1, previous: .zoomedWithPeek).mode
                == .zoomedWithPeek
        )
        #expect(resolve(Self.two, area: Self.narrow, height: tall + h + 1, previous: .zoomedWithPeek).mode == .stacked)
        // Width: stacked goes back to split only 12 over the line, and split stacks only 12 under it.
        let need = 2 * Self.leaf + 1
        #expect(resolve(Self.two, area: need + h - 1, height: 2000, previous: .stacked).mode == .stacked)
        #expect(resolve(Self.two, area: need + h + 1, height: 2000, previous: .stacked).mode == .split)
        #expect(resolve(Self.two, area: need - h + 1, height: 2000, previous: .split).mode == .split)
        #expect(resolve(Self.two, area: need - h - 1, height: 2000, previous: .split).mode == .stacked)
    }

    @Test func aDragAcrossTheHeightLineChangesTheLayoutOnce() {
        let tall = 2 * Self.rowsHeight + 1
        var mode: PanePresentation.Mode?
        var changes = 0
        let down = Array(stride(from: tall + 10, through: tall - 10, by: -2.0))
        let up = Array(stride(from: tall - 10, through: tall + 10, by: 2.0))
        for height in down + up {
            let next = resolve(Self.two, area: Self.narrow, height: height, previous: mode).mode
            if next != mode { changes += 1 }
            mode = next
        }
        #expect(changes == 1)
    }

    @Test func thePlanFoldsBeforeTheStackAndTheStackBeforeTheZoom() {
        let both = 2 * Self.leaf + 1
        // Room for two terminals: the plan is a strip and the rest stays split, however tall.
        #expect(resolve(Self.withPlan, area: both + 40, height: 2000).mode == .planFolded)
        // No room for two side by side: everything, the plan too, is stacked.
        let result = resolve(Self.withPlan, area: Self.narrow, height: 3 * Self.rowsHeight + 2)
        #expect(result.mode == .stacked)
        #expect(result.shown.panes.map(\.id) == ["a", "z", "p"])
        #expect(result.peeked.isEmpty)
        #expect(resolve(Self.withPlan, area: Self.narrow, height: 2 * Self.rowsHeight).mode == .zoomedWithPeek)
    }

    @Test func theUsersZoomWinsOverStackingAndSettingOffKeepsTheSplit() {
        let zoomed = resolve(Self.two, area: Self.narrow, focused: "z", zoomed: true, height: 2000)
        #expect(zoomed.mode == .userZoomed && zoomed.shown == .leaf(Self.shell) && zoomed.peeked.isEmpty)
        let off = resolve(Self.two, area: Self.narrow, auto: false, height: 2000)
        #expect(off.mode == .split && off.shown == Self.two)
    }

    @Test func stackedFocusFollowsTheStackInReadingOrder() {
        let stacked = resolve(Self.three, area: Self.narrow, height: 2000)
        func go(_ from: String, _ direction: PaneTree.Direction) -> String? { stacked.neighbor(of: from, direction) }
        // Left and up are the pane before, right and down the pane after, whichever key is pressed.
        #expect(go("a", .down) == "z" && go("a", .right) == "z")
        #expect(go("z", .up) == "a" && go("z", .left) == "a")
        #expect(go("z", .down) == "t" && go("z", .right) == "t")
        #expect(go("t", .down) == nil && go("t", .right) == nil && go("a", .up) == nil && go("a", .left) == nil)
        // Not stacked, the presentation has no say.
        #expect(resolve(Self.two, area: 2000).neighbor(of: "a", .right) == nil)
        // The tab moves its focus the same way, and the plain way when nothing is stacked.
        var tab = PaneTab(title: "t", tree: Self.three)
        tab.focus(.right, stacked: stacked.shown)
        #expect(tab.focused == "z")
        tab.focus(.down, stacked: stacked.shown)
        #expect(tab.focused == "t")
        tab.focus(.left, stacked: nil)
        #expect(tab.focused == "z")
    }

    @Test func aMixedStackKeepsLeftAndRightWhereTheyStillAreSideBySide() {
        let outer: PaneTree = .split(.horizontal, Self.two, .leaf(Self.third), ratio: 0.6)
        let shown = PanePresentation.stacking(outer, fitting: 2 * Self.leaf + 20, cellWidth: Self.cell, columns: 60)
        #expect(PanePresentation.stackedNeighbor(of: "a", .right, in: shown) == "z")
        #expect(PanePresentation.stackedNeighbor(of: "z", .down, in: shown) == "t")
        #expect(PanePresentation.stackedNeighbor(of: "t", .up, in: shown) == "z")
    }

    @Test func clickingAStripMakesThatPaneTheShownOne() {
        // The model of a click on strip 2: the tab focuses it, and the presentation shows exactly that pane.
        var tab = PaneTab(title: "t", tree: Self.two)
        let before = resolve(tab.tree, area: 400, focused: tab.focused)
        #expect(before.shown == .leaf(Self.agent) && before.peeked == [Self.shell])
        tab.focused = before.peeked[0].id
        let after = resolve(tab.tree, area: 400, focused: tab.focused, previous: before.mode)
        #expect(after.shown == .leaf(Self.shell) && after.peeked == [Self.agent])
        // And back: every strip leads to its pane, in either mode.
        tab.focused = after.peeked[0].id
        #expect(resolve(tab.tree, area: 400, focused: tab.focused, previous: after.mode).shown == .leaf(Self.agent))
        // The keys do the same as the click.
        var keyed = PaneTab(title: "t", tree: Self.two)
        keyed.focus(.right)
        #expect(resolve(keyed.tree, area: 400, focused: keyed.focused).shown == .leaf(Self.shell))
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
        #expect(HeedConfig.default.panes == PaneSettings(autoTab: true, minColumns: 60, minRows: 8))
        let source = """
        [panes]
        auto_tab = false
        min_columns = 80
        min_rows = 12
        """
        #expect(
            ConfigLoader.decode(source).config?.panes == PaneSettings(autoTab: false, minColumns: 80, minRows: 12)
        )
        let (_, problems) = ConfigLoader.decode("[panes]\nmin_columns = 3\nmin_rows = 2\n")
        #expect(problems.map(\.path).sorted() == ["panes.min_columns", "panes.min_rows"])
        #expect(ConfigLoader.decode("[panes]\nmin_rows = 100\n").problems.isEmpty)
        #expect(ConfigLoader.decode("[panes]\nmin_rows = 101\n").problems.map(\.path) == ["panes.min_rows"])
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
        #expect(area.contains("model.config.panes.minRows"))
        #expect(area.contains("presentation.mode == .stacked"))
    }

    /// Why a click on a strip showed nothing: a narrow tab draws one pane at one place in the view tree and the focus
    /// changes which, so without an identity per pane SwiftUI kept the first pane's terminal (`makeNSView` runs once
    /// per identity) under the second pane's header.
    @Test func eachPaneKeepsItsOwnTerminalIdentity() {
        let area = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        let terminal = area.range(of: "TerminalPane(")
        #expect(terminal != nil)
        let after = terminal.map { String(area[$0.lowerBound...].prefix(400)) } ?? ""
        #expect(
            after.contains(".id(pane.id)"),
            "a TerminalPane needs .id(pane.id) or a swapped pane keeps the old terminal"
        )
        #expect(area.contains("FakeTerminal(pane: pane).id(pane.id)"))
    }

    @Test func theStripsAreButtonsThatTakeTheClickNothingCoversThem() {
        let strips = Self.source("Sources/HeedApp/Views/PanePeekStrips.swift")
        #expect(strips.contains("model.clickedPane(pane.id)"))
        #expect(strips.contains(".contentShape(Rectangle())"))
        #expect(strips.contains(".accessibilityAddTraits(.isButton)"))
        #expect(strips.contains(".accessibilityAction"))
        #expect(!strips.contains("allowsHitTesting(false)"))
        // In the center area the strips sit beside the pane, not under an overlay that cannot be hit.
        let area = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        let around = area.range(of: "PanePeekStrips(peeked").map { String(area[$0.lowerBound...].prefix(200)) } ?? ""
        #expect(!around.contains("allowsHitTesting(false)"))
        #expect(!around.contains(".overlay"))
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
