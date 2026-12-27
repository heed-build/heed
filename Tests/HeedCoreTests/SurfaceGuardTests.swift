import Foundation
import Testing

/// Views are made of the views system's components (`Sources/HeedApp/Theme/Surfaces.swift`, `Wayfinding.swift`), not of
/// their own fills. The app target cannot be linked here, so this reads its source, as `HoverAffordanceGuardTests`
/// does.
///
/// - A view that fills its own pane (`.fill(Theme.section)`, `.background(Theme.canvas)` ...) drifts from the island,
///   well and raised card. The view PRs move each file onto the components, so this counts what is left per file: a
/// file
///   may hold no more than its count below, and no file may start. Lower a number when a file loses one (a number above
///   what a file holds is a hole for the next fill: the guard names it).
/// - An object's sub-pages are a `ButtonGroup` in its `ObjectHeader`, a left rail is a `CollapsibleRail`, and no
///   `PaneBar` or breadcrumb comes back; the proofs below pin the places that already use them.
enum SurfaceLint {
    /// A line that fills a pane-sized surface itself.
    static func ownFills(in text: String) -> Int {
        text.components(separatedBy: "\n").count { line in
            let code = line.trimmingCharacters(in: .whitespaces)
            guard !code.hasPrefix("//") else { return false }
            // The plain-text test first: a Regex in a debug build is slow, and it held a pool thread for a minute.
            guard code.contains("(Theme.") else { return false }
            return code.contains(/(fill|background)\(Theme\.(section|bg2|canvas|pane|paneHeader)\b/)
        }
    }

    /// What each file held when the components arrived.
    static let ceiling: [String: Int] = [
        "Sources/HeedApp/Views/AddRepoView.swift": 4,
        "Sources/HeedApp/Views/ApprovalsView.swift": 1,
        "Sources/HeedApp/Views/AsksView.swift": 1,
        "Sources/HeedApp/Views/AwaySummaryView.swift": 1,
        "Sources/HeedApp/Views/BrowseReadViews.swift": 1,
        "Sources/HeedApp/Views/BrowseRunViews.swift": 4,
        "Sources/HeedApp/Views/BrowseView.swift": 1,
        "Sources/HeedApp/Views/CenterArea.swift": 3, // the pane, and its ring margin behind it
        "Sources/HeedApp/Views/DiffView.swift": 5,
        "Sources/HeedApp/Views/FacetFilterBar.swift": 1,
        "Sources/HeedApp/Views/FeedbackViews.swift": 4,
        "Sources/HeedApp/Views/GitHubViews.swift": 2,
        "Sources/HeedApp/Views/HelperViews.swift": 8,
        "Sources/HeedApp/Views/Inspector.swift": 3,
        "Sources/HeedApp/Views/LeaderHints.swift": 1,
        "Sources/HeedApp/Views/MainWindow.swift": 11,
        "Sources/HeedApp/Views/NotesViews.swift": 2,
        "Sources/HeedApp/Views/NudgeViews.swift": 2,
        "Sources/HeedApp/Views/PilotExplainer.swift": 1,
        "Sources/HeedApp/Views/RailModals.swift": 1,
        "Sources/HeedApp/Views/RepoSetupView.swift": 2,
        "Sources/HeedApp/Views/ResumeView.swift": 4,
        "Sources/HeedApp/Views/RunsCardView.swift": 2,
        "Sources/HeedApp/Views/SessionPanelViews.swift": 6,
        "Sources/HeedApp/Views/Settings/ConfigureView.swift": 1,
        "Sources/HeedApp/Views/Settings/PersonaSheets.swift": 2,
        "Sources/HeedApp/Views/Settings/SettingsView.swift": 1,
        "Sources/HeedApp/Views/SidePaneViews.swift": 4,
        "Sources/HeedApp/Views/StartWorkView.swift": 5,
        "Sources/HeedApp/Views/StatusViews.swift": 2,
        "Sources/HeedApp/Views/SwarmSummaryView.swift": 2,
        "Sources/HeedApp/Views/ThreadReader.swift": 1,
        "Sources/HeedApp/Views/ToolchainViews.swift": 5,
        "Sources/HeedApp/Views/TutorViews.swift": 3,
    ]
}

/// The design system has ONE selection language: the selected row, a keyboard cursor in a list and a current rail
/// item are the raised SEL fill (`heedSelected`), a hover is the one faint wash (`heedHover`), a picked row is the
/// amber
/// fill (`heedPicked`), and the blue focus ring (`heedFocusRing`, a field's ring) is for keyboard focus on an
/// interactive container, never a list row. A view that draws its own is the old language coming back: an outline on
/// the selected row, a left bar, a flat fill on the cursor.
enum SelectionLint {
    private static let words = "isCursor|cursor|selected|isSelected|current|picked|isPicked|chosen|active"

    /// What a view draws for selection itself: an outline that depends on the cursor, selected or picked state, a flat
    /// `Theme.bg3` / `raised` / `selected` fill that is clear otherwise, a left bar on the cursor row.
    static func ownSelection(in text: String) -> Int {
        let lines = text.components(separatedBy: "\n")
        var count = 0
        for (index, line) in lines.enumerated() {
            let code = line.trimmingCharacters(in: .whitespaces)
            guard !code.hasPrefix("//") else { continue }
            let statement = lines[index ..< min(index + 3, lines.count)].joined(separator: " ")
            // Each pattern waits behind a plain-text test that every line it can match passes: a Regex in a debug
            // build is slow, and this ran for a minute on a thread the whole suite shares.
            if code.contains("stroke"), code.contains(/(strokeBorder|\.stroke)\(/),
               statement.range(of: "\\b(\(words))\\b[^?\n]{0,40}\\?", options: .regularExpression) != nil
            { count += 1 }
            if code.contains("Theme."), code.contains("lear"),
               code.contains(/\?\s*Theme\.(bg3|raised2?|selected)\b[^\n]*:\s*(\.clear|Color\.clear)/) { count += 1 }
            if code.contains("alignment: .leading"),
               code.contains(/alignment: \.leading\) \{ if [^}]*(isCursor|selected|cursor|current)/) { count += 1 }
        }
        return count
    }

    /// Files whose remaining uses are not a list row's selection: a colour swatch picker's ring, a checkbox's
    /// edge, a field's focus ring. Lower a number when a file loses one.
    static let ceiling: [String: Int] = [
        "Sources/HeedApp/Views/GoalWizardView.swift": 1, // a checkbox's edge
        "Sources/HeedApp/Views/RailModals.swift": 1, // a timeline dot's halo
        "Sources/HeedApp/Views/Settings/OrgRepoSettings.swift": 1, // the colour swatches
        "Sources/HeedApp/Views/Settings/PersonaSheets.swift": 1, // a checkbox's edge
        "Sources/HeedApp/Views/StartWorkView.swift": 1, // the prompt field's ring
    ]
}

struct SurfaceGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func appSources() throws -> [(path: String, text: String)] {
        let base = root.appendingPathComponent("Sources/HeedApp")
        let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        var out: [(String, String)] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            try out.append((String(url.path.dropFirst(root.path.count + 1)), String(contentsOf: url, encoding: .utf8)))
        }
        #expect(out.count > 50)
        return out
    }

    @Test func noViewFillsItsOwnPaneBeyondWhatItHeldWhenTheComponentsArrived() throws {
        var over: [String] = []
        for file in try appSources() where !file.path.contains("/Theme/") {
            let held = SurfaceLint.ownFills(in: file.text)
            let allowed = SurfaceLint.ceiling[file.path] ?? 0
            if held > allowed {
                over.append("\(file.path): \(held) own fills, \(allowed) allowed: use island(), well() or raisedCard()")
            }
        }
        #expect(over.isEmpty, "\(over.joined(separator: "\n"))")
    }

    /// Dialogs that are the one modal (`Theme/Modal.swift`): they draw no scrim and no card of their own.
    static let modalFiles = [
        "Sources/HeedApp/Views/StartWorkView.swift", "Sources/HeedApp/Views/DiffView.swift",
        "Sources/HeedApp/Views/ApprovalsView.swift", "Sources/HeedApp/Views/HelpOverlay.swift",
        "Sources/HeedApp/Views/FirstRunView.swift",
    ]

    @Test func theModalsAreTheSharedComponentNotTheirOwnScrim() throws {
        for path in Self.modalFiles {
            let text = try source(path)
            #expect(!text.contains("Theme.scrim"), "\(path) draws its own scrim: use HeedModal")
            #expect(text.contains("HeedModal(") || text.contains("ModalCard("), "\(path) is not on HeedModal")
        }
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        let confirmation = try #require(window.range(of: "struct ConfirmationView"))
        let next = try #require(window.range(of: "struct ImportPickerView"))
        let body = String(window[confirmation.lowerBound ..< next.lowerBound])
        #expect(body.contains("HeedModal(") && !body.contains("Theme.scrim"), "the confirm is not on HeedModal")
    }

    /// Files that set a number (a count, a metric) large; titles are `CalmType.pageTitle` (20) at most, modals 17.
    static let bigNumbers: Set<String> = [
        "Sources/HeedApp/Views/BrowseOrgBuilderView.swift", "Sources/HeedApp/Views/BrowseBuilderView.swift",
        "Sources/HeedApp/Views/RecallView.swift", "Sources/HeedApp/Views/TelemetryView.swift",
        "Sources/HeedApp/Views/DashboardView.swift",
    ]

    @Test func noTitleIsSetAboveTwentyPoints() throws {
        var over: [String] = []
        for file in try appSources() where !Self.bigNumbers.contains(file.path) {
            for (number, line) in file.text.components(separatedBy: "\n").enumerated()
                where line.range(of: #"Theme\.ui\((2[1-9]|[3-9][0-9])[,)]"#, options: .regularExpression) != nil
            {
                over.append("\(file.path):\(number + 1)")
            }
        }
        #expect(
            over.isEmpty,
            "above 20 pt outside a number tile: use CalmType.pageTitle (\(over.joined(separator: ", ")))"
        )
    }

    /// A view picks a role (`Theme.ui`, `Theme.mono`, `Theme.prose`), never a face: the faces are named in
    /// `Theme.swift` and in the terminal's own font.
    static let faceFiles: Set<String> = [
        "Sources/HeedApp/Theme/Theme.swift", "Sources/HeedApp/Terminal/TerminalPane.swift",
        "Sources/HeedApp/Views/MainWindow.swift",
    ]

    @Test func noViewNamesAFaceOutsideTheThemeHelpers() throws {
        var bad: [String] = []
        for file in try appSources() where !Self.faceFiles.contains(file.path) {
            for (number, line) in file.text.components(separatedBy: "\n").enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                guard !code.hasPrefix("//") else { continue }
                if code.contains("design: .monospaced") || code.contains(".monospaced()") || code.contains("JetBrains")
                    || code.contains("monospacedSystemFont") || code.contains("design: .serif")
                    || code.contains("design: .rounded") || code.contains("Font.custom(") || code.contains(".custom(\"")
                {
                    bad.append("\(file.path):\(number + 1)")
                }
            }
        }
        #expect(
            bad.isEmpty,
            "name a role, not a face (Theme.ui, Theme.mono, Theme.prose): \(bad.joined(separator: ", "))"
        )
    }

    @Test func theCeilingNamesFilesThatExist() throws {
        let paths = try Set(appSources().map(\.path))
        for path in SurfaceLint.ceiling
            .keys
        {
            #expect(paths.contains(path), "\(path) is gone: drop it from the ceiling")
        }
    }

    @Test func anOwnFillIsCountedAndAComponentIsNot() {
        #expect(SurfaceLint.ownFills(in: "shape.fill(Theme.section)") == 1)
        #expect(SurfaceLint.ownFills(in: "x.background(Theme.canvas)\ny.background(Theme.bg2)") == 2)
        #expect(SurfaceLint.ownFills(in: "x.island()\ny.well()\nz.raisedCard()\nw.section()") == 0)
        #expect(SurfaceLint.ownFills(in: "// .fill(Theme.section) in a comment") == 0)
        #expect(SurfaceLint.ownFills(in: "x.fill(Theme.sectionShadow)") == 0)
    }

    @Test func noViewDrawsItsOwnRowSelectionOrHover() throws {
        var over: [String] = []
        for file in try appSources() where !file.path.contains("/Theme/") {
            let held = SelectionLint.ownSelection(in: file.text)
            let allowed = SelectionLint.ceiling[file.path] ?? 0
            if held > allowed {
                over.append("\(file.path): \(held) own selection styles, \(allowed) allowed: use heedSelected, "
                    + "heedHover or heedPicked (the blue ring is heedFocusRing, for a field or a terminal)")
            }
        }
        #expect(over.isEmpty, "\(over.joined(separator: "\n"))")
        for path in SelectionLint.ceiling.keys {
            #expect(try source(path).isEmpty == false, "\(path) is gone: drop it from the ceiling")
        }
    }

    @Test func theSelectionLintSeesTheOldLanguageAndNotTheNew() {
        #expect(SelectionLint.ownSelection(in: ".overlay(shape.strokeBorder(isCursor ? Theme.busy : .clear))") == 1)
        #expect(SelectionLint
            .ownSelection(in: ".strokeBorder(index == cursor ? Theme.fg4 : .clear,\n lineWidth: 1.5)") == 1)
        #expect(SelectionLint.ownSelection(in: ".background(selected ? Theme.bg3 : .clear)") == 1)
        #expect(SelectionLint
            .ownSelection(in: ".background(RoundedRectangle().fill(on ? Theme.raised2 : .clear))") == 1)
        #expect(SelectionLint
            .ownSelection(in: ".overlay(alignment: .leading) { if isCursor { Theme.block.frame(width: 2) } }") == 1)
        #expect(SelectionLint.ownSelection(in: ".heedSelected(isCursor, radius: 8)\n.heedHover(radius: 8)") == 0)
        #expect(SelectionLint
            .ownSelection(in: ".heedFocusRing(typing != nil)\n.strokeBorder(typing ? Theme.busy : .clear)") == 0)
        #expect(SelectionLint.ownSelection(in: "// .strokeBorder(isCursor ? Theme.busy : .clear)") == 0)
    }

    @Test func oneModifierSelectsAndHoverDrawsNoEdge() throws {
        let hover = try source("Sources/HeedApp/Theme/Hover.swift")
        #expect(hover.contains("func heedSelected(") && hover.contains("func heedPicked(") && hover
            .contains("func heedFocusRing("))
        let surfaces = try source("Sources/HeedApp/Theme/Surfaces.swift")
        #expect(!surfaces.contains("func liftedSelection("), "a second selection modifier is back")
        // The hover's wash and the selected fill have no outline: neither struct strokes.
        let lift = try #require(hover.range(of: "struct Lift: View"))
        let sunken = try #require(hover.range(of: "/// The one sunken style"))
        #expect(
            !String(hover[lift.lowerBound ..< sunken.lowerBound]).contains("strokeBorder"),
            "the hover grew an edge"
        )
        #expect(!surfaces.contains("struct SelFill"), "the raised selection fill is back")
        // The selected fill draws no outline of its own: the sunken style's hairline is inside its shape.
        let selected = try #require(hover.range(of: "struct SelectedRow: ViewModifier"))
        #expect(!String(hover[selected.lowerBound...]).contains("strokeBorder(Theme.fg"))
        // Selection is always sunken: the solid accent branch and its parameter are gone.
        #expect(!hover.contains("SelectionFill") && !hover.contains("emphasis:") && !hover.contains("Theme.accent)"))
        for path in ["Sources/HeedApp/Theme/Calm.swift"] {
            let lit = try source(path)
            let row = try #require(lit.range(of: "private struct LitRow"))
            let end = try #require(lit.range(of: "/// The shape of a pane inside a section"))
            #expect(
                !String(lit[row.lowerBound ..< end.lowerBound]).contains("strokeBorder"),
                "a lit row grew an outline"
            )
        }
    }

    @Test func theFiveSurfacesHaveOneModifierEach() throws {
        let surfaces = try source("Sources/HeedApp/Theme/Surfaces.swift")
        for modifier in [
            "func island(", "func flatIsland(", "func well(", "func raisedCard(",
            "func fieldSurface(", "func dockSurface(",
        ] {
            #expect(surfaces.contains(modifier), "\(modifier) is missing")
        }
        // An island is one flat section fill (no gradient to the canvas); a well is the one sunken style.
        #expect(!surfaces.contains("LinearGradient(\n                stops"))
        #expect(surfaces.contains("Sunken(radius: radius)"))
    }

    @Test func theActionsDockIsOneComponentWithItsOwnSurfaceAndButtonsThatDoNotTakeItsHue() throws {
        let surfaces = try source("Sources/HeedApp/Theme/Surfaces.swift")
        // The body is plum with an inset highlight and a shadow thrown upward; the corner under the tab is square.
        #expect(surfaces.contains("colors: [Theme.dockTop, Theme.dockBottom]"))
        #expect(surfaces.contains("y: -8"))
        #expect(surfaces.contains("topTrailingRadius: tabbed ? 0 : radius"))
        let palette = try source("Sources/HeedCore/Chrome/CalmPalette.swift")
        #expect(palette.contains("dockTop = HexPair(dark: 0x241F2E") && palette
            .contains("dockBottom = HexPair(dark: 0x18141F"))
        let dock = try source("Sources/HeedApp/Theme/ActionsDock.swift")
        #expect(dock.contains(".dockSurface(tabbed: tab != nil)"))
        // A button: the normal bordered secondary, every one the same, locked ones in place with a lock.
        #expect(dock.contains("Theme.dockButtonFill") && dock.contains("Theme.dockButtonEdge"))
        #expect(dock.contains("action.isLocked ? \"lock\" : action.glyph"))
        #expect(dock.contains(".help(action.locked ?? [action.help"))
        let buttonStart = try #require(dock.range(of: "private struct DockButton"))
        let buttonEnd = try #require(dock.range(of: "struct DockChipView"))
        let button = dock[buttonStart.lowerBound ..< buttonEnd.lowerBound]
        #expect(!button.contains(".opacity("), "a locked action is never faded")
        // No filled primary: the fill is the one shared fill, whatever the button is.
        #expect(!button.contains("Theme.done") && !button.contains("Theme.inverse") && !button.contains("onAccent"))
        // The working glyph is one swap.
        #expect(dock.contains("struct DockWorkingGlyph: View") && dock.contains("case .working: DockWorkingGlyph()"))
        // Keys come from the keymap, never typed into the dock.
        #expect(dock.contains("model.keyText(for: action.command)"))
    }

    @Test func theWayfindingComponentsExist() throws {
        let wayfinding = try source("Sources/HeedApp/Theme/Wayfinding.swift")
        for type in [
            "struct ObjectHeader<", "struct CollapsibleRail<", "struct RailRow:",
            "struct RailGroupLabel:", "struct RailFooter:",
        ] {
            #expect(wayfinding.contains(type), "\(type) is missing")
        }
        // One tab and segmented component, in its own file: nothing else draws a tray of choices.
        let tabs = try source("Sources/HeedApp/Theme/SegmentedTabs.swift")
        #expect(tabs.contains("struct SegmentedTabs: View") && tabs.contains("SegmentedMetrics.itemHeight"))
        #expect(!wayfinding.contains("struct ButtonGroup"), "a second tab component is back")
        // The rail's collapse goes through the one command, so it has a key, `:` and a persisted state.
        #expect(wayfinding.contains("CommandInvocation(name: \"rail.toggle\""))
    }

    @Test func aRunningGoalsHeaderIsAButtonGroupOverAWholeTitleAndNoBreadcrumbOrTabStrip() throws {
        let running = try source("Sources/HeedApp/Views/GoalRunningView.swift")
        // Lead, Board, Plan: one group of buttons on the first row, the state at the right, the title under it.
        #expect(running.contains("SegmentedTabs(") && running.contains("ButtonGroupItem("))
        #expect(running.contains("GoalSubPage.allCases"))
        let header = try #require(running.range(of: "private struct RunningHeader"))
        let body = String(running[header.lowerBound...].prefix(2600))
        let group = try #require(body.range(of: "SegmentedTabs("))
        let title = try #require(body.range(of: "Text(running.goal.title)"))
        #expect(group.lowerBound < title.lowerBound, "the group is the first row, the title is under it")
        // 20 pt, whole: it wraps and is never cut to one line.
        #expect(body.contains("CalmType.pageTitle") && body.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(!body[title.lowerBound...].prefix(400).contains("lineLimit"), "the title is never truncated")
        #expect(!running.contains("CalmTabs(") && !running.contains("PaneBar(") && !running.contains("CrumbLine"))
        // The other panes of a goal are built the same way: the group first, the title under it, no pane bar.
        let bar = try source("Sources/HeedApp/Views/GoalGuideViews.swift")
        let pane = try #require(bar.range(of: "struct GoalPaneHeader"))
        let paneBody = String(bar[pane.lowerBound...].prefix(1800))
        let paneGroup = try #require(paneBody.range(of: "SegmentedTabs("))
        let paneTitle = try #require(paneBody.range(of: "Text(pane == .unassigned"))
        #expect(paneGroup.lowerBound < paneTitle.lowerBound, "the group is the first row, the title is under it")
        #expect(!bar.contains("ObjectHeader(") && !bar.contains("CalmTabs("))
        #expect(!bar.contains("PaneBar(") && !bar.contains("CrumbLine") && !bar.contains("PaneCrumb"))
        #expect(try !source("Sources/HeedApp/Views/PaneBar.swift").contains("struct PaneBar"))
    }

    @Test func noBreadcrumbOrPaneBarTypeIsLeft() throws {
        for file in try appSources() {
            for word in ["GoalPaneBar", "SettingsBreadcrumb", "struct PaneBar"] {
                #expect(!file.text.contains(word), "\(file.path) still has \(word)")
            }
        }
    }

    @Test func contentInAnIslandIsFlatAndOnlyInteractiveContainersKeepABorder() throws {
        // Browse's read of an item, the Goals plan and History's detail are content: hairlines and spacing, no box.
        func slice(_ path: String, from start: String, to end: String) throws -> String {
            let text = try source(path)
            let lower = try #require(text.range(of: start))
            let upper = try #require(text.range(of: end, range: lower.upperBound ..< text.endIndex))
            return String(text[lower.lowerBound ..< upper.lowerBound])
        }
        let read = try slice(
            "Sources/HeedApp/Views/BrowseReadViews.swift",
            from: "struct BrowseReadCard",
            to: "private func facts"
        )
        let plan = try slice(
            "Sources/HeedApp/Views/GoalRightRail.swift",
            from: "private struct PlanCard",
            to: "/// The plan's parts as one bar"
        )
        let history = try slice(
            "Sources/HeedApp/Views/HistoryView.swift",
            from: "private struct HistoryDetail",
            to: "private struct EventDetail"
        )
        let event = try slice(
            "Sources/HeedApp/Views/HistoryView.swift",
            from: "private struct EventDetail",
            to: "enum Durations"
        )
        for (name, code) in [
            ("the read", read),
            ("the plan", plan),
            ("History's detail", history),
            ("an event's detail", event),
        ] {
            for box in [".raisedCard(", ".well(", "strokeBorder(", ".island(", ".background(RoundedRectangle"] {
                #expect(!code.contains(box), "\(name) is boxed again: \(box)")
            }
        }
    }

    @Test func theFilterIsOneComponentWithNoIdleCountAndOneSortChip() throws {
        let facet = try source("Sources/HeedApp/Views/FacetFilterBar.swift")
        #expect(facet.contains("static let height: CGFloat = SessionsControls.height"), "as tall as Sessions' controls")
        #expect(facet.contains("} else if typing || narrowed {"), "the count shows only with filter text")
        #expect(!facet.contains("(typing || narrowed ? "), "an idle field shows no count")
        let history = try source("Sources/HeedApp/Views/HistoryView.swift")
        #expect(!history.contains("sortHeader"), "History's text sort row is one chip in the filter row")
        #expect(history.contains("sortChip(browser)"))
        let goals = try source("Sources/HeedApp/Views/GoalsListRail.swift")
        let field = try #require(goals.range(of: "struct GoalsFilterField"))
        #expect(String(goals[field.lowerBound...].prefix(2200)).contains("FacetFilterBar.height"))
        #expect(try source("Sources/HeedApp/Views/TelemetryView.swift").contains("FacetFilterBar.height"))
    }

    @Test func theRunningGoalsRailIsBuiltOfTheSharedComponentsWithThePlumDockAtItsFoot() throws {
        let rail = try source("Sources/HeedApp/Views/GoalRightRail.swift")
        #expect(rail.contains("ActionsDock(") && rail.contains("struct GoalDock"))
        #expect(rail.contains(".raisedCard(radius:"), "the PR cards, which a click opens, are raised cards")
        #expect(rail.contains("WorkingGlyphView(") && rail.contains("struct StripedBar"))
        // Every rail control is a named command, never a handler of its own.
        for command in ["rail.filter", "rail.agent", "rail.fold", "worker.open"] {
            #expect(rail.contains("\"\(command)\""), "\(command)")
        }
        let chat = try source("Sources/HeedApp/Views/LeadChatView.swift")
        #expect(chat.contains("lead.say") && chat.contains(".buttonStyle(.calm(.primary, small: true))"))
        // Approve is the one deep-green primary on its card, Deny is not.
        let approve = try #require(chat.range(of: "Button(\"Approve\")"))
        #expect(chat[approve.lowerBound...].prefix(200).contains(".calm(.primary"))
        let deny = try #require(chat.range(of: "Button(\"Deny\")"))
        #expect(chat[deny.lowerBound...].prefix(200).contains(".calm(.secondary"))
    }

    @Test func noRetiredPaneOfAGoalIsLeftInTheSource() throws {
        // Reviewers, Agents, Map, the item board and the tab strip are gone: no command, key scope or type names them.
        let retired = [
            "\"goal.reviewers\"", "\"goal.agents\"", "\"goal.map\"", "\"goalreviewers\"", "\"goalagents\"",
            "\"goalmap\"", "\"goalboard\"", "GoalPaneTabs", "GoalReviewersPane", "GoalAgentsPane", "GoalMapPane",
            "GoalBoardPane", "\"review.accept\"", "\"review.fix\"", "\"review.why\"", "\"swarm.map.move\"",
            "\"goal.item.column\"", "\"goal.item.move",
        ]
        let me = "Tests/HeedCoreTests/SurfaceGuardTests.swift"
        for file in try appSources() + coreSources() where file.path != me {
            // A byte search: `String.contains` over every source file ran for seconds in a debug build.
            let bytes = Array(file.text.utf8)
            for word in retired where Self.has(word, in: bytes) {
                Issue.record("\(file.path) still names \(word)")
            }
        }
    }

    private static func has(_ word: String, in bytes: [UInt8]) -> Bool {
        let needle = Array(word.utf8)
        return bytes.withUnsafeBufferPointer { hay in
            needle.withUnsafeBufferPointer { memmem(hay.baseAddress, hay.count, $0.baseAddress, $0.count) != nil }
        }
    }

    private func coreSources() throws -> [(path: String, text: String)] {
        let base = root.appendingPathComponent("Sources/HeedCore")
        let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        var out: [(String, String)] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            try out.append((String(url.path.dropFirst(root.path.count + 1)), String(contentsOf: url, encoding: .utf8)))
        }
        return out
    }

    @Test func goalsListsItsGoalsInACollapsibleRailAndDrawsItsDataInWellsAndItsObjectsInRaisedCards() throws {
        let goals = try source("Sources/HeedApp/Views/GoalsView.swift")
        #expect(goals.contains("CollapsibleRail(id: \"goals\""))
        #expect(!goals.contains("PaneSection") && !goals.contains(".section()"))
        #expect(try source("Sources/HeedApp/Views/GoalPanel.swift").contains(".well()"))
        #expect(try source("Sources/HeedApp/Views/GoalProposalViews.swift").contains(".raisedCard(radius: 12,"))
        // The wizard has no breadcrumb either: an object header, as a goal's pages have.
        let wizard = try source("Sources/HeedApp/Views/GoalWizardView.swift")
        #expect(wizard.contains("ObjectHeader("))
        #expect(!wizard.contains("CrumbLine") && !wizard.contains("PaneCrumb"))
        // And no breadcrumb is left anywhere: nothing draws one.
        for file in try appSources() {
            #expect(!file.text.contains("struct CrumbLine") && !file.text.contains("struct PaneCrumb"), "\(file.path)")
        }
    }

    @Test func goalsIsARailIslandPlusOneContentIslandThatFallsToOneColumnWhenNarrow() throws {
        let goals = try source("Sources/HeedApp/Views/GoalsView.swift")
        #expect(goals.contains(".environment(\\.insideIsland, true)") && goals.contains(".island()"))
        #expect(goals.contains("GoalsLayout.shutBelow") && goals.contains("GoalsLayout.columns("))
        let running = try source("Sources/HeedApp/Views/GoalRunningView.swift")
        #expect(running.contains("GoalsLayout.columns("), "the lead page never narrows its chat to a character a line")
        // Empty states are the one centred pattern, not a bespoke placeholder.
        #expect(goals.contains("EmptyState("))
        let browse = try source("Sources/HeedApp/Views/BrowseView.swift")
        #expect(browse.contains("title: \"Nothing selected\""))
    }

    @Test func insightsIsABareRailOnTheCanvasAndOneContentIsland() throws {
        let bar = try source("Sources/HeedApp/Views/PaneBar.swift")
        #expect(bar.contains(".bare()") && bar.contains(".environment(\\.insideIsland, true)"))
        let dashboard = try source("Sources/HeedApp/Views/DashboardView.swift")
        #expect(dashboard.contains("CalmType.tileHeight"), "the four tiles are one height")
        #expect(!dashboard.contains(".overlay(alignment: .leading)"), "no left-accent bar on a shipped row")
        #expect(dashboard.contains("SparkRuns.hasLine(spark)"), "a sparkline of fewer than two points is not drawn")
        // The empty state centres on one line: a primary button, then a quiet link.
        let empty = try source("Sources/HeedApp/Views/EmptyState.swift")
        #expect(empty.contains("CalmButtonStyle(kind: .primary)") && empty.contains("VStack(alignment: .center"))
    }

    @Test func insightsPicksItsPageInACollapsibleRailNotAStrip() throws {
        let bar = try source("Sources/HeedApp/Views/PaneBar.swift")
        #expect(bar.contains("CollapsibleRail(id: \"insights\""))
        #expect(bar.contains("RailRow("))
        #expect(!bar.contains("CalmTabs("))
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        #expect(!window.contains("HistoryPaneBar"))
        #expect(window.components(separatedBy: "InsightsPage {").count - 1 == 8)
    }

    @Test func insightsPagesSitOnTheCanvasWithWellsAndIslands() throws {
        // The page is not wrapped in a section; the figures are wells and the detail of a list page is an island.
        let bar = try source("Sources/HeedApp/Views/PaneBar.swift")
        #expect(!bar.contains(".section()") && !bar.contains("sectioned"))
        for page in ["Dashboard", "Telemetry", "Trace"] {
            let text = try source("Sources/HeedApp/Views/\(page)View.swift")
            #expect(text.contains(".well()"), "\(page) draws its data in wells")
            #expect(!text.contains(".section()"), "\(page) does not nest a section")
        }
        for page in ["History", "Ledger", "Mindmap", "Standup", "Audit", "CallLog"] {
            let text = try source("Sources/HeedApp/Views/\(page)View.swift")
            // An island of its own, or the stack and the docked island, which draw it with the dock under it.
            #expect(
                text.contains(".island()") || text.contains("InsightsStack(") || text.contains("DockedIsland("),
                "\(page)'s detail is an island"
            )
            #expect(!text.contains("Theme.bg2"), "\(page) fills nothing itself")
        }
        // The call log's filter row starts with the input, then the chips.
        let log = try source("Sources/HeedApp/Views/CallLogView.swift")
        let input = try #require(log.range(of: "FilterPill(view: .log)"))
        let chips = try #require(log.range(of: "FilterChip(label: \"All\""))
        #expect(input.lowerBound < chips.lowerBound)
    }

    @Test func browseHasARepoButtonGroupACollapsibleRailAndGlyphMarkers() throws {
        let header = try source("Sources/HeedApp/Views/BrowseRepoHeaderView.swift")
        #expect(header.contains("SegmentedTabs(items:") && header.contains("ButtonGroupItem("))
        #expect(!header.contains("PaneBar(") && !header.contains("CrumbLine") && !header.contains("PaneCrumb"))
        let view = try source("Sources/HeedApp/Views/BrowseView.swift")
        #expect(view.contains("CollapsibleRail(id: \"browse\""))
        #expect(view.contains("RailRow(") && view.contains("RailGroupLabel("))
        // The type marker is a glyph, never the two-letter pill.
        let tag = try #require(view.range(of: "struct TypeTag: View"))
        let body = view[tag.lowerBound...].prefix(700)
        #expect(body.contains("Image(systemName:") && !body.contains("\"IS\"") && !body.contains("\"PR\""))
        // The filter is one field: the glyph, the chips, then the input, under one surface; what it offers opens from
        // the field's own edge (the alignment guide puts it 8 points under it), never a card in a card.
        let row = try #require(view.range(of: "struct BrowseFilterField: View"))
        let field = view[row.lowerBound...].prefix(2600)
        #expect(field.contains(".fieldSurface(radius: 12"))
        #expect(field.contains("BrowseHeader(") && field.contains("FacetFilterBar("))
        #expect(field.contains(".alignmentGuide(.bottom) { $0[.top] - 8 }"))
        #expect(!view.contains("struct BrowseFilterCard"))
        let chipBody = try #require(view.range(of: "private func chip(_ name: String"))
        #expect(!view[chipBody.lowerBound...].prefix(1200).contains("active:"), "every chip is one tint")
        // The autopilot tab: raised cards for what it does, wells for what runs and what was done.
        let autopilot = try source("Sources/HeedApp/Views/AutopilotBrowseViews.swift")
        #expect(autopilot.contains(".raisedCard(radius: 12, accent:") && autopilot.contains(".well()"))
    }

    @Test func theSwitcherIsOneCapsuleOfSegmentedTabsAndTheStatusBarIsFlat() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        #expect(!window.contains("private struct ViewTab"), "the title bar has its own tab again")
        let views = try #require(window.range(of: "private var views: some View"))
        let body = window[views.lowerBound...].prefix(1200)
        #expect(body.contains("SegmentedTabs(") && body.contains("MainSwitcher.item(view.rawValue)?.glyph"))
        #expect(body.contains("attention: MainSwitcher.dot("))
        let status = try #require(window.range(of: "struct StatusBar: View"))
        #expect(!window[status.lowerBound...].prefix(4200).contains(".island("), "the status bar is plain text")
    }

    @Test func theUpdateIsADotAndAWordNeverABluePill() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        let zen = try source("Sources/HeedApp/Views/ZenColumnsViews.swift")
        let dot = try source("Sources/HeedApp/Views/UpdateDot.swift")
        let updater = try source("Sources/HeedApp/Updates/Updater.swift")
        for text in [window, zen, dot] {
            #expect(!text.lowercased().contains("update available"), "no Update Available pill")
            #expect(!text.contains("Capsule") || text == window, "the dot is not drawn in a capsule")
        }
        #expect(!dot.contains(".background") && !dot.contains("Capsule"), "a dot and a word, no tinted pill")
        #expect(dot.contains("Circle().fill(") && dot.contains("frame(width: 6, height: 6)"))
        #expect(window.contains("UpdateDot(") && zen.contains("UpdateDot("), "the bar and Zen's line both draw it")
        // A scheduled update reports to the dot instead of opening Sparkle's window by itself.
        #expect(updater.contains("supportsGentleScheduledUpdateReminders: Bool { true }"))
        let scheduled = try #require(updater.range(of: "standardUserDriverShouldHandleShowingScheduledUpdate"))
        #expect(updater[scheduled.lowerBound...].prefix(300).contains("false"), "a scheduled update shows no window")
    }

    @Test func theTitleBarHoldsTheSlotAndTheStatusBarHasNoCluster() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        let title = try #require(window.range(of: "struct TitleBar: View"))
        let titleEnd = try #require(window.range(of: "private struct SettingsCog: View"))
        let titleBody = window[title.lowerBound ..< titleEnd.lowerBound]
        #expect(titleBody.contains("ToolbarSlot.place(") && titleBody.contains("ToolbarSlotView("))
        #expect(titleBody.contains("ToolbarSlotMenuItems("), "a folded slot has to be in the ⋯ menu")
        #expect(titleBody.contains("\"notices.log\"") && titleBody.contains("\"mode.command\""))
        let status = try #require(window.range(of: "struct StatusBar: View"))
        let statusBody = window[status.lowerBound...].prefix(6000)
        #expect(!statusBody.contains("ToolbarSlotView") && !statusBody.contains("StatusRunSplit"))
        #expect(!window.contains("CentredBarLayout") && !window.contains("StatusCentreCluster"))
        // The flat Zen page draws its own title row and status line: the slot's capsule is not in it. Its status line
        // carries the Run split alone (as glyphs), when the slot's own rule says the session has a Run.
        let zen = try source("Sources/HeedApp/Views/ZenColumnsViews.swift")
        #expect(!zen.contains("ToolbarSlotView") && !zen.contains("ToolbarSlot.place(") && !zen
            .contains("ToolbarSlotMenuItems"))
    }

    @Test func everyFieldUsesTheBrighterFieldSurface() throws {
        #expect(try source("Sources/HeedApp/Theme/Calm.swift").contains(".fieldSurface(ring: ring)"))
        #expect(try source("Sources/HeedApp/Views/FacetFilterBar.swift")
            .contains(".fieldSurface(radius: radius, ring: ring)"))
        #expect(try source("Sources/HeedApp/Views/Settings/SettingsRows.swift").contains(".fieldSurface("))
        #expect(try source("Sources/HeedApp/Theme/Surfaces.swift").contains("static let fieldPlaceholder = fg2"))
    }

    @Test func settingsKeepsItsTreeBareWithRightChevronsAndFlatRowsInOneContentIsland() throws {
        let view = try source("Sources/HeedApp/Views/Settings/SettingsView.swift")
        #expect(view.contains(".island()"))
        #expect(view.contains(".heedSelected(isSelected(node)"))
        #expect(view.contains(".raisedCard(radius: 17)"))
        #expect(!view.contains(".section()"))
        // The rail is bare on the canvas and the page is the one island: search and Configure sit in the rail, not in
        // a framed bar.
        #expect(view.components(separatedBy: ".island(").count == 2)
        #expect(!view.contains("SettingsTopBar"))
        // A group's chevron comes after its name and its marks, on the right.
        let group = try #require(view.range(of: "case let .group(group):"))
        let page = try #require(view.range(of: "case let .page(page):"))
        let body = view[group.upperBound ..< page.lowerBound]
        let name = try #require(body.range(of: "Text(group.title)"))
        let chevron = try #require(body.range(of: "Image(systemName: shown.folded"))
        #expect(name.lowerBound < chevron.lowerBound)
        // A group's rows sit flat between hairlines (no grey tray); a segmented choice is a tray with a lifted
        // selection.
        let rows = try source("Sources/HeedApp/Views/Settings/SettingsRows.swift")
        #expect(!rows.contains(".well(radius: Theme.Radius.card)"))
        #expect(rows.contains("SegmentedTabs("))
    }

    @Test func settingsTabsAreButtonGroupsAndSearchDrawsNoCrumbLine() throws {
        for path in [
            "Sources/HeedApp/Views/Settings/ScopeList.swift", "Sources/HeedApp/Views/Settings/OrgRepoSettings.swift",
            "Sources/HeedApp/Views/Settings/GitHubPages.swift",
        ] {
            let text = try source(path)
            #expect(text.contains("SegmentedTabs("), "\(path) draws its tabs itself")
            #expect(!text.contains("CalmTabs(") && !text.contains("settingsTabTrack"), "\(path) keeps a strip")
        }
        let search = try source("Sources/HeedApp/Views/Settings/SettingsSearchView.swift")
        #expect(!search.contains("Text(\"›\")"))
    }

    @Test func theRailStateIsKeptPerMacThroughTheCommand() throws {
        let model = try source("Sources/HeedApp/Model/AppModel.swift")
        #expect(model.contains("RailCollapse.decode(UserDefaults.standard.data(forKey: \"railCollapse\"))"))
        #expect(model.contains("case \"rail.toggle\": toggleRail(command.arguments.first)"))
    }

    @Test func recallIsARailOnTheCanvasWithWellsAnIslandAndARaisedCard() throws {
        let view = try source("Sources/HeedApp/Views/RecallView.swift")
        let pages = try source("Sources/HeedApp/Views/RecallPages.swift")
        // The left rail is a collapsible rail with aligned group labels; no sidebar of its own.
        #expect(view.contains("CollapsibleRail(id: \"recall\""))
        #expect(view.contains("RailGroupLabel(title: \"Knowledge\")") && view
            .contains("RailGroupLabel(title: \"Lenses\")"))
        #expect(view.contains("RailRow("))
        // Content sits on the canvas: no pane is a `.section()`.
        #expect(!view.contains(".section()") && !pages.contains(".section()"))
        // Figures and the constellation are wells, "Remember when" is raised, the ask field is the bright one.
        #expect(view.components(separatedBy: ".well(radius: 12)").count - 1 == 2)
        #expect(view.contains(".raisedCard(radius: 12)"))
        // (the composer is glass while glass is on, `fieldSurface` otherwise: `composerSurface`)
        #expect(view.contains(".composerSurface("))
        // The component page: standing decisions a well, open loose ends and works with a raised card, no kicker.
        let page = try #require(pages.range(of: "struct RecallComponentPageView"))
        let body = pages[page.lowerBound...].prefix(1800)
        #expect(body.contains(".well(radius: 14)") && body.contains(".raisedCard(radius: 14)"))
        #expect(!pages.contains("Text(\"Component · "))
        // One content island next to the rail; the Evidence column is a column of it, never an island of its own.
        #expect(view.components(separatedBy: ".island()").count - 1 == 1)
        #expect(view.contains(".environment(\\.insideIsland, true)"))
        #expect(pages.contains("RecallEvidencePanel()") && !pages.contains("InsightsStack(") && !pages
            .contains(".island()"))
    }

    @Test func headerFactsAndDashboardTilesGiveWayWholeNotClipped() throws {
        // The repo header's facts drop whole parts when the row is tight (`mai…` was the clipped alternative).
        let header = try source("Sources/HeedApp/Views/BrowseRepoHeaderView.swift")
        #expect(header.contains("ViewThatFits(in: .horizontal)"))
        // The cluster keeps its natural width, so a fallback is chosen whole.
        #expect(header.contains("struct StatusCluster") && header.contains(".fixedSize()"))
        // A dashboard tile's number never wraps (`4 4 h`): the sparkline shrinks instead of a fixed 150 pt.
        let tiles = try source("Sources/HeedApp/Views/DashboardView.swift")
        #expect(tiles.contains(".lineLimit(1).fixedSize()"))
        let charts = try source("Sources/HeedApp/Theme/Charts.swift")
        #expect(charts.contains("minWidth: 40, idealWidth: 150, maxWidth: 150"))
        #expect(!charts.contains(".frame(width: 150, height: 44)"))
    }

    @Test func browseIsOneContentIslandWhoseHeaderHoldsTheTabsAndTheField() throws {
        let view = try source("Sources/HeedApp/Views/BrowseView.swift")
        // Exactly one island for the content (the rail has its own); the list and the reader are split by a hairline.
        let content = try #require(view.range(of: "@ViewBuilder private func content("))
        let end = try #require(view.range(of: "private func listAndReader("))
        let region = view[content.lowerBound ..< end.lowerBound]
        #expect(region.components(separatedBy: ".island()").count == 2, "one island around header, list and reader")
        #expect(region.contains(".environment(\\.insideIsland, true)"))
        let split = view[end.lowerBound...].prefix(2200)
        #expect(split.contains("HStack(alignment: .top, spacing: 0)") && split
            .contains("Theme.hairline.frame(width: 1)"))
        #expect(!split.contains(".island("), "the reader and the bulk panel are not islands of their own")
        let header = try source("Sources/HeedApp/Views/BrowseRepoHeaderView.swift")
        #expect(header.contains("BrowseFilterField()") && header.contains("BrowseCount(part: .figures)"))
        // The age column is right-aligned and the readiness column keeps its width when a row has none.
        #expect(view.contains("readinessColumn") && view.contains("ageColumn"))
        // A nested island draws nothing: never an island in an island.
        let surfaces = try source("Sources/HeedApp/Theme/Surfaces.swift")
        #expect(surfaces.contains("@Environment(\\.insideIsland) private var inside"))
    }
}
