import Foundation
@testable import HeedCore
import Testing

/// The Sessions list's group header and its rows share one glyph column, and the space above a group is outside the
/// header's hit area. The app target cannot be linked here, so the wiring is read from its source, as
/// `HoverAffordanceGuardTests` does.
struct SessionListLayoutTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theTileFillsTheGlyphColumn() {
        #expect(SessionListLayout.tileSize == SessionListLayout.glyphColumn)
        #expect(SessionListLayout.glyphColumn == 20)
        // The tile fits the header's row, Quiet and Dense.
        #expect(SessionListLayout.tileSize <= SessionListLayout.headerHeightDense)
    }

    @Test func aGroupGapIsTwentyAndTheFirstGroupHasNone() {
        #expect(SessionListLayout.gapAbove(first: false, dense: false) == 20)
        #expect(SessionListLayout.gapAbove(first: false, dense: true) == 18)
        #expect(SessionListLayout.gapAbove(first: true, dense: false) <= 2)
        #expect(SessionListLayout.gapAbove(first: true, dense: true) == 0)
    }

    @Test func denseKeepsASpacerAboveAGroupAndTheSameColumn() {
        #expect(SessionListLayout.gapAbove(first: false, dense: true) > SessionListLayout.gapAbove(
            first: true,
            dense: true
        ))
        #expect(SessionListLayout.gapAbove(first: false, dense: true) < SessionListLayout.gapAbove(
            first: false,
            dense: false
        ))
        // One column and one inset for both modes: nothing in the layout is per mode.
        #expect(SessionListLayout.glyphColumn == SessionListLayout.tileSize)
    }

    @Test func theHeaderAndTheRowShareTheColumnAndEveryTileIsSizedToIt() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        // One column width for the tile, and every tile kind sized to it; no per-mode scaling.
        #expect(header.contains(".frame(width: SessionListLayout.glyphColumn)"))
        #expect(header.contains("size: SessionListLayout.tileSize"))
        #expect(header.contains(".frame(width: SessionListLayout.tileSize, height: SessionListLayout.tileSize)"))
        #expect(!header.contains("scaleEffect"))
        #expect(header.contains(".padding(.horizontal, CGFloat(RailGrid.contentPad))"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let row = try #require(sidebar.range(of: "struct SessionRow"))
        let rowBody = String(sidebar[row.lowerBound...].prefix(6000))
        #expect(rowBody.contains(".frame(width: SessionListLayout.glyphColumn)"))
        #expect(rowBody.contains(".padding(.horizontal, CGFloat(RailGrid.contentPad))"))
    }

    @Test func theHeaderHasItsChevronAtTheRightWithTheCountBesideItOnlyWhenFolded() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        // The chevron is the last thing in the row, after the count (folded) or the note (open).
        let row = try #require(header.range(of: "foldedEnd\n            } else {"))
        let tail = String(header[row.lowerBound...])
        #expect(tail.contains("chevron\n        }"))
        #expect(!header.contains(".overlay(alignment: .leading) { chevron }"))
        #expect(header.contains("if folded == true {\n                foldedEnd"))
        // The open header has no count, and no fold button at the right.
        #expect(!header.contains("FoldSlot(") && !header.contains("countView"))
        #expect(header.contains("weight: .semibold"))
        // A folded group's name takes the colour of what waits: amber when one is blocked, else violet.
        #expect(header.contains("SessionsView.headerTint(folded: folded == true, needing: needing, blocked: blocked)"))
        #expect(header.contains("case .blocked: Theme.block") && header.contains("case .asking: Theme.ask"))
    }

    @Test func aWaitingRowDrawsNoFillAndOnlyTheSelectedRowIsFilled() throws {
        let calm = try source("Sources/HeedApp/Theme/Calm.swift")
        let start = try #require(calm.range(of: "private struct LitRow"))
        let end = try #require(calm.range(of: "/// The shape of a pane inside a section"))
        let body = String(calm[start.lowerBound ..< end.lowerBound])
        #expect(body.contains(".heedSelected(selected, radius: Theme.Radius.railWell)"))
        #expect(!body.contains("Theme.block") && !body.contains("Theme.ask") && !body.contains("LinearGradient"))
    }

    @Test func hintLabelsShareOneTypedPrefixRuleAndHintHidesTheRowNumbers() throws {
        let components = try source("Sources/HeedApp/Theme/Components.swift")
        #expect(components.contains("struct HintTypedText"))
        // Key caps, the badge on a row and a session's id all draw the typed letters through it.
        #expect(components.contains("HintTypedText(label: text, typed: typed)"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        #expect(sidebar.contains("HintTypedText(label: label, typed: typed, faded:"))
        // The session row draws its relative number only where keys always show: not in HINT, where the ids are
        // the labels.
        #expect(sidebar.contains("if keyVisibility == .always {"))
        #expect(!sidebar.contains("if keyVisibility != .hidden {"))
        // The shared RowNumber of the PR, Browse, Watch and call-log lists hides it in HINT too.
        let github = try source("Sources/HeedApp/Views/GitHubViews.swift")
        let row = try #require(github.range(of: "struct RowNumber: View"))
        #expect(String(github[row.lowerBound...].prefix(700)).contains("visibility == .revealed ? 0 : 1"))
    }

    @Test func theSelectedRowIsTheOneSunkenStyleWhetherOrNotTheListHasTheKeyboard() throws {
        let hover = try source("Sources/HeedApp/Theme/Hover.swift")
        for part in [
            "struct Sunken: View", "Theme.sunkFill", "Theme.sunkShade", "Theme.sunkEdge", "Theme.sunkRim",
            "Theme.pressFill", "var listFocused: Bool", ".offset(y: selected ? 0.5 : 0)",
        ] {
            #expect(hover.contains(part), "\(part)")
        }
        #expect(!hover.contains("Theme.accent"), "a selected row went back to the accent fill")
        #expect(
            !FileManager.default
                .fileExists(atPath: root.appendingPathComponent("Sources/HeedApp/Theme/SessionSelection.swift").path),
            "the second selection fill is back"
        )
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        #expect(window.contains(".environment(\\.listFocused, model.mode != .insert)"))
    }

    @Test func theSpaceAboveAGroupIsASpacerOutsideTheHitArea() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        // The header is its row: no padding above or below inside its own hit area, and no `first` to decide one.
        #expect(!header.contains(".padding(.top"))
        #expect(!header.contains(".padding(.bottom"))
        #expect(!header.contains("var first"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let fn = try #require(sidebar.range(of: "private func groupHeader"))
        let body = String(sidebar[fn.lowerBound...].prefix(1200))
        let spacer = try #require(body.range(of: "GroupGapHairline("))
        let tap = try #require(body.range(of: ".tap(radius: CGFloat(RailGrid.wellRadius))"))
        // The spacer comes before, and outside, the view that takes the hover and the tap.
        #expect(spacer.lowerBound < tap.lowerBound)
        #expect(!body[..<spacer.lowerBound].contains(".tap("))
    }

    @Test func theGapCarriesAFadingHairlineExceptAboveTheFirstGroup() throws {
        #expect(SessionListLayout.hasHairline(first: false))
        #expect(!SessionListLayout.hasHairline(first: true))
        #expect(SessionListLayout.hairlineHeight == 1)
        #expect(SessionListLayout.hairlineAlpha == 0.12)
        // Centred in the gap, Quiet (20) and Dense (18).
        #expect(SessionListLayout.hairlineOffset(gap: SessionListLayout.groupGap) == 9.5)
        #expect(SessionListLayout.hairlineOffset(gap: SessionListLayout.groupGapDense) == 8.5)
        let wayfinding = try source("Sources/HeedApp/Theme/Wayfinding.swift")
        let view = try #require(wayfinding.range(of: "struct GroupGapHairline"))
        let body = String(wayfinding[view.lowerBound...])
        #expect(body.contains("SessionListLayout.hairlineAlpha"))
        #expect(body.contains("startPoint: .leading, endPoint: .trailing"))
        #expect(body.contains(".frame(height: SessionListLayout.hairlineHeight)"))
        #expect(body.contains(".padding(.horizontal, inset)"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        #expect(sidebar.contains("hairline: SessionListLayout.hasHairline(first: first)"))
    }

    @Test func aGroupHeaderNameIsLargerThanARowTitleInBothModes() {
        #expect(SessionListLayout.headerTitleSize > SessionListLayout.rowTitleSize)
        #expect(SessionListLayout.headerTitleSize == 16)
    }

    @Test func aGroupHeaderNameKeepsItsSizeInDenseAndTheGapAboveIsMargin() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        #expect(header.contains("Theme.ui(SessionListLayout.headerTitleSize, weight: .semibold)"))
        #expect(!header.contains("headerTitleSizeDense"))
        // The dense space above a group grew by margin (the spacer outside the hit area), on the CalmSpace scale.
        #expect(SessionListLayout.groupGapDense == CalmSpace.l + CalmSpace.s)
        #expect(SessionListLayout.groupGapDense == 18)
        #expect(SessionListLayout.groupGap == 20)
        #expect(SessionListLayout.firstGroupGapDense == 0)
        #expect(SessionListLayout.firstGroupGap == 2)
    }

    @Test func theRailHeaderHasATitleBlockAndThePlusAndNoSecondFilterOrDensityControl() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let head = try #require(controls.range(of: "struct SessionsRailHeader"))
        let body = String(controls[head.lowerBound...].prefix(3200))
        #expect(body.contains("SessionsBar.subtitle("))
        #expect(body.contains("newMenu"))
        #expect(body.contains("\"sidebar.toggle\""))
        // Filter and density live once, in the bar: no capsule, no second filter button or density toggle here.
        let end = try #require(controls.range(of: "enum SessionsControls"))
        let head2 = String(controls[head.lowerBound ..< end.lowerBound])
        #expect(!head2.contains("Capsule()"))
        #expect(!head2.contains("FilterMenu"))
        #expect(!head2.contains("sessions-header-"))
        #expect(!head2.contains("Control.view.command"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        #expect(sidebar.contains("SessionsRailHeader("))
        #expect(sidebar
            .contains("FacetFilterBar(view: .sessions, stacked: true, plus: false, railGrid: true, chipsBelow: true)"))
        #expect(sidebar.contains("style: .bordered"))
    }

    /// The rail's structure (design round 2, filters A): header, the search field, the chips, the list, and ONE bar
    /// clamped at the foot that replaces the pill row and the `N repos · N worktrees` footer.
    @Test func theRailIsHeaderSearchChipsListAndOneBottomBar() throws {
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let rail = try #require(sidebar.range(of: "SessionsRailHeader("))
        let body = String(sidebar[rail.lowerBound...].prefix(2400))
        let positions = [
            "SessionsRailHeader(",
            "FacetFilterBar(",
            "SessionFilterChips()",
            "sessionList(list)",
            "SessionsBottomBar(",
        ]
        .compactMap { body.range(of: $0)?.lowerBound }
        #expect(positions.count == 5)
        #expect(positions == positions.sorted(), "header, field, chips, list, bar in that order")
        #expect(!sidebar.contains("RailFooter("), "the bar replaced the footer")
        #expect(!sidebar.contains("SessionsControls()"), "the pill row is gone")
        #expect(sidebar.contains("SessionsBottomBar(width: width)"))
    }

    /// The bar's buttons are IconButtons with a title (and so a tooltip), never a bare glyph that is clicked.
    @Test func theBarButtonsAreIconButtonsWithTitles() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionsBottomBar: View"))
        let end = try #require(controls.range(of: "struct SessionsFilterMenu"))
        let bar = String(controls[start.lowerBound ..< end.lowerBound])
        #expect(
            bar.components(separatedBy: "IconButton(").count - 1 == 4,
            "group and sort share one, then filter, density, and the one count button repos and worktrees share"
        )
        #expect(!bar.contains(".tap("), "no clicked bare glyph")
        #expect(!bar.contains("Image(systemName:"))
        for needle in [
            "reposTooltip(", "worktreesTooltip(", "filterHover(", "rowsHover(", "control.hover(view)",
            "\"sessions.repos.open\"", "\"sessions.worktrees.open\"",
        ] {
            #expect(bar.contains(needle), "\(needle) missing")
        }
    }

    @Test func theSessionIdIsPlainMonoTextInOneFixedColumnAfterTheAge() throws {
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let chip = try #require(sidebar.range(of: "struct SessionIDChip"))
        let rest = String(sidebar[chip.lowerBound...])
        let body = String(rest[..<(rest.range(of: "struct HintBadge")?.lowerBound ?? rest.endIndex)])
        #expect(body.contains("static let fontSize: CGFloat = 12"))
        #expect(body.contains("Theme.mono(SessionIDChip.fontSize, weight: .semibold)"))
        #expect(body.contains("Theme.idInk"))
        #expect(body.contains(".frame(width: SessionIDChip.columnWidth, alignment: .trailing)"))
        // A keycap: a quiet capsule with a hairline, and the typed letters in HINT go through the shared label.
        #expect(body.contains(".background(Capsule()") && body.contains(".overlay(Capsule().strokeBorder("))
        #expect(body.contains("HintTypedText(label: id, typed: typed)"))
        #expect(body.contains("selected"))
        // The right cluster, in one place: other repos, external, the PR glyph, the pill or age, then the id.
        let line = try #require(sidebar.range(of: "private var cluster"))
        let title = String(sidebar[line.lowerBound...].prefix(4000))
        let repos = try #require(title.range(of: "ExtraReposMarkView("))
        let external = try #require(title.range(of: "ExternalMark("))
        let pull = try #require(title.range(of: "PullMarkGlyph("))
        let pill = try #require(title.range(of: "RowPillView("))
        let age = try #require(title.range(of: "Text(age)"))
        let id = try #require(title.range(of: "                idChip\n"))
        #expect(repos.lowerBound < external.lowerBound && external.lowerBound < pull.lowerBound)
        #expect(pull.lowerBound < pill.lowerBound && pill.lowerBound < age.lowerBound && age.lowerBound < id.lowerBound)
        #expect(!sidebar.contains("PullStrip") && !sidebar.contains("RepoPill") && !sidebar.contains("denseGlance"))
        #expect(!sidebar.contains(".overlay(alignment: .bottomTrailing) {\n            // Under the age"))
        #expect(CalmPalette.idInk.dark == 0xC9CDD3)
    }

    @Test func theBarHasFourViewButtonsThenTheTwoCountButtonsAndTheDensityToggles() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionsBottomBar: View"))
        let end = try #require(controls.range(of: "struct SessionsFilterMenu"))
        let bar = String(controls[start.lowerBound ..< end.lowerBound])
        let order = [
            "menuButton(.group",
            "menuButton(.sort",
            "filterButton(active)",
            "SessionsView.Control.view.command",
            "\"sessions-repos\"",
            "\"sessions-worktrees\"",
        ]
        .compactMap { bar.range(of: $0)?.lowerBound }
        #expect(order.count == 6 && order == order.sorted())
        #expect(bar.contains("showsCounts(width:"))
        #expect(bar.contains("arrowEdge: .top"), "the menus open above the bar")
        #expect(controls.contains("static let toggleWidth"))
    }

    @Test func theBrowseRailGroupsFoldThroughTheSharedHeader() throws {
        let browse = try source("Sources/HeedApp/Views/BrowseView.swift")
        for group in ["\"queries\"", "\"repos\""] {
            #expect(browse.contains("\(group), ") || browse.contains("\(group),\n"), "\(group)")
            #expect(browse.contains("group(\n            \(group)") || browse.contains("group(\(group)"), "\(group)")
        }
        // The rail's order, top to bottom: Repos in the scrolling body, then Queries and Autopilot clamped in the foot.
        let body = try #require(browse.range(of: "CollapsibleRail(id: \"browse\""))
        let repos = try #require(browse.range(of: "group(\"repos\"", range: body.lowerBound ..< browse.endIndex))
        let foot = try #require(browse.range(of: ".footer(clampedFoot)"))
        let queries = try #require(browse.range(of: "queriesGroup\n            autopilotFoot"))
        #expect(repos.lowerBound < foot.lowerBound)
        #expect(!browse[body.lowerBound ..< foot.lowerBound].contains("group(\n            \"queries\""))
        #expect(queries.lowerBound > foot.lowerBound)
        let wayfinding = try source("Sources/HeedApp/Theme/Wayfinding.swift")
        #expect(wayfinding.contains("FoldSlot(folded: folded, count: fold.count)"))
        #expect(wayfinding.contains("GroupGapHairline("))
    }
}
