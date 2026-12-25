import Testing

@testable import HeedCore

@Suite struct ToolbarSlotTests {
    // MARK: What each view holds

    @Test func eachViewHoldsItsMainAction() {
        #expect(ToolbarSlot.content(tab: .sessions, hasRun: true) == .run)
        #expect(ToolbarSlot.content(tab: .browse, hasRun: false) == .refresh)
        #expect(ToolbarSlot.content(tab: .pulls, hasRun: false) == .refresh)
        #expect(ToolbarSlot.content(tab: .goals, hasRun: false) == .newGoal)
        #expect(ToolbarSlot.content(tab: .recall, hasRun: false) == .newAsk)
        #expect(ToolbarSlot.content(tab: .none, hasRun: true) == .empty, "Insights, Settings: nothing, even with a Run")
    }

    @Test func aSessionWithoutAWorktreeHasNoRunAndTheSlotIsEmpty() {
        #expect(ToolbarSlot.content(tab: .sessions, hasRun: false) == .empty)
    }

    @Test func everySlotCommandIsARealCommandWithADefaultKey() throws {
        let bound = Set(DefaultKeys.normal.map(\.1) + DefaultKeys.scoped.values.flatMap { $0.map(\.1) })
        for (content, tab) in [
            (ToolbarSlot.Content.refresh, ToolbarSlot.Tab.browse), (.refresh, .pulls), (.newGoal, .goals),
            (.newAsk, .recall),
        ] {
            let command = try #require(ToolbarSlot.command(content, tab: tab))
            #expect(Commands.spec(command) != nil, "\(command) is not a command")
            #expect(bound.contains(command), "\(command) has no default key")
        }
        #expect(ToolbarSlot.command(.refresh, tab: .browse) == "browse.refresh")
        #expect(ToolbarSlot.command(.refresh, tab: .pulls) == "refresh.pulls")
        #expect(ToolbarSlot.command(.run, tab: .sessions) == nil, "Run's commands come from RunSplit.face")
    }

    @Test func runsCommandsExistToo() {
        for state in [RunControl.State.idle, .running(task: "t", elapsed: "1s"), .failed(task: "t", age: "1m")] {
            let face = RunSplit.face(state, duration: nil, hovering: false)
            #expect(Commands.spec(face.command) != nil)
            if let menu = face.menuCommand { #expect(Commands.spec(menu) != nil) }
        }
    }

    // MARK: Nothing that left the chrome is lost

    @Test func historyAndCommandsAreStillReachableByKeyPaletteAndTheOverflowMenu() {
        let keys = DefaultKeys.normal.reduce(into: [String: [String]]()) { $0[$1.1, default: []].append($1.0) }
        // The message log: `gm`; the command line: `:`; the run keys: `g!` and `!`.
        #expect(keys["notices.log"]?.contains("gm") == true)
        #expect(keys["mode.command"]?.contains(":") == true)
        #expect(keys["task.rerun"]?.contains("g!") == true)
        #expect(keys["task.run"]?.contains("!") == true)
        for command in ["notices.log", "mode.command", "task.rerun", "task.run", "task.show", "task.stop"] {
            #expect(Commands.all.contains { $0.name == command }, "\(command) is not in Commands.all")
        }
        #expect(ToolbarSlot.overflowCommands == ["notices.log", "mode.command"])
    }

    // MARK: The refresh's words

    @Test func theRefreshSaysHowLongAgoItSyncedInAGlance() {
        #expect(ToolbarSlot.syncText(.synced(age: "2 minutes ago")) == "synced 2m")
        #expect(ToolbarSlot.syncText(.synced(age: "1 hour ago")) == "synced 1h")
        #expect(ToolbarSlot.syncText(.synced(age: "3 months ago")) == "synced 3mo")
        #expect(ToolbarSlot.syncText(.synced(age: "45 seconds ago", hidden: 2)) == "synced 45s · 2 hidden")
        #expect(ToolbarSlot.syncText(.synced(age: "1 day ago", partial: true)) == "synced 1d · some not refreshed")
        #expect(ToolbarSlot.syncText(.synced(age: "in 0 seconds")) == "synced just now")
        #expect(ToolbarSlot.syncText(.syncing) == "syncing…" && ToolbarSlot.syncText(.unknown) == nil)
        #expect(ToolbarSlot.syncIsWarning(.offline) && ToolbarSlot.syncIsWarning(.failed))
        #expect(!ToolbarSlot.syncIsWarning(.syncing))
    }

    // MARK: Placement and the ladder

    private func place(
        _ content: ToolbarSlot.Content, width: Double, tabsAreRow: Bool? = nil, pill: Bool = true, chars: Int = 9
    ) -> ToolbarSlot.Placement {
        let row = tabsAreRow ?? (width >= BrowseLayout.halfMinimum)
        let zen = TitleBarGeometry.zenButton(width: width, tabsAreRow: row)
        let pin = !row && zen != .overflow
        let right = TitleBarGeometry.rightWidth(
            compact: width < 1180, needsPill: pill, reminders: 0, zenInline: zen == .inline, pinInline: pin,
            overflow: zen == .overflow
        )
        return ToolbarSlot.place(
            content: content, barWidth: width, leftEnd: TitleBarGeometry.leftEnd(tabsAreRow: row, fullScreen: false),
            rightWidth: right, labelChars: chars
        )
    }

    @Test func atFullTheSlotHasItsWordsAndSitsOnTheWindowsCentre() throws {
        // Tabs that end well left of the centre: nothing pushes the slot, so it is exactly on the window's middle.
        for content in [ToolbarSlot.Content.run, .refresh, .newGoal, .newAsk] {
            let placed = ToolbarSlot.place(
                content: content, barWidth: 1440, leftEnd: 560, rightWidth: 420, labelChars: 9
            )
            #expect(placed.form == .labels)
            let size = ToolbarSlot.width(content, form: .labels, labelChars: 9)
            #expect(try abs(#require(placed.minX) + size / 2 - 720) < 0.001, "\(content) is off the centre")
        }
        // With the real tabs (a row of five and a badge) the slot may have to slide a little right of the middle.
        let slid = place(.run, width: 1440)
        #expect(slid.form == .labels)
    }

    @Test func belowFullTheWordsFoldToTheGlyph() {
        #expect(place(.run, width: 1179).form == .glyph)
        #expect(place(.newGoal, width: 1000).form == .glyph)
        #expect(place(.run, width: 1180).form == .labels)
    }

    @Test func emptyViewsHaveNoSlotAndNothingMoves() {
        #expect(place(.empty, width: 1440) == .init(form: .absent, minX: nil))
        #expect(ToolbarSlot.width(.empty, form: .labels) == 0)
    }

    @Test func whenTheSidesDifferTheSlotSlidesAlongTheGapAndNeverOverlapsEither() throws {
        // A wide left (a row of tabs) and a wide right (the pill and reminders): at 800 the centre is not free.
        let leftEnd = 500.0, right = 160.0
        let placed = ToolbarSlot.place(content: .run, barWidth: 800, leftEnd: leftEnd, rightWidth: right)
        let size = ToolbarSlot.width(.run, form: .glyph)
        let minX = try #require(placed.minX)
        #expect(minX >= leftEnd + ToolbarSlot.margin - 0.001)
        #expect(minX + size <= 800 - right - ToolbarSlot.margin + 0.001)
        #expect(abs(minX + size / 2 - 400) > 1, "it should have moved off the window's centre")
        // And the other way: a wide right pushes it left.
        let left = ToolbarSlot.place(content: .run, barWidth: 800, leftEnd: 200, rightWidth: 480)
        let leftX = try #require(left.minX)
        #expect(leftX + size <= 800 - 480 - ToolbarSlot.margin + 0.001 && leftX + size / 2 < 400)
    }

    @Test func narrowingNeverBringsBackAWiderFormAndTheSlotFoldsIntoTheOverflowLast() {
        // Within a regime of the tabs (a row from 640, the switcher below), narrowing only folds more.
        for (range, name) in [
            (stride(from: 1440.0, through: 640, by: -10), "row"),
            (stride(from: 639.0, through: 320, by: -10), "switcher"),
        ] {
            var worst = ToolbarSlot.Form.labels
            for width in range {
                let form = place(.run, width: width).form
                #expect(form >= worst, "\(name): \(form) is wider than \(worst) at \(width)")
                worst = max(worst, form)
            }
        }
        // With the switcher the slot stays whole to the middle of Side and is in the ⋯ before Slim.
        let folded = stride(from: 639.0, through: 320, by: -1).first { place(.run, width: $0).form == .folded }
        #expect((folded ?? 0) <= 560 && (folded ?? 0) >= 400, "folded at \(folded ?? 0)")
    }

    @Test func runIsReachableAt720And560And480And400ThroughTheSlotOrTheOverflow() {
        for width in [720.0, 560, 480, 400] {
            let placed = place(.run, width: width)
            if placed.form == .folded {
                // Folded: the ⋯ is drawn, and its menu leads with Run.
                let zen = TitleBarGeometry.zenButton(width: width, tabsAreRow: width >= BrowseLayout.halfMinimum)
                #expect(ToolbarSlot.overflowShown(slotFolded: true, zen: zen), "no way to Run at \(width)")
            } else {
                #expect(placed.minX != nil, "Run has no place at \(width)")
            }
        }
    }

    @Test func aRunningTimeWidensTheSlotAndFoldsItSooner() {
        let plain = ToolbarSlot.width(.run, form: .glyph)
        let timed = ToolbarSlot.width(.run, form: .glyph, hasTime: true)
        #expect(timed > plain)
    }

    // MARK: The overflow

    @Test func theOverflowIsDrawnWhenAnythingFoldedIntoIt() {
        #expect(!ToolbarSlot.overflowShown(slotFolded: false, zen: .inline))
        #expect(!ToolbarSlot.overflowShown(slotFolded: false, zen: .none))
        #expect(ToolbarSlot.overflowShown(slotFolded: true, zen: .inline))
        #expect(ToolbarSlot.overflowShown(slotFolded: false, zen: .overflow))
    }

    @Test func theOverflowWearsTheWorstDotOfWhatItHolds() {
        let failed = RunControl.State.failed(task: "t", age: "1m")
        let running = RunControl.State.running(task: "t", elapsed: "3s")
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: failed, unread: nil) == .failed)
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: running, unread: nil) == .running)
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: running, unread: .warn) == .running)
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: failed, unread: .warn) == .failed)
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: running, unread: .error) == .failed)
        #expect(ToolbarSlot.dot(slotFolded: false, content: .run, run: nil, unread: .warn) == .warning)
        #expect(ToolbarSlot.dot(slotFolded: true, content: .run, run: .idle, unread: .info) == nil)
        // A run still in the bar is not in the menu: it does not colour the ⋯.
        #expect(ToolbarSlot.dot(slotFolded: false, content: .run, run: failed, unread: nil) == nil)
        // Another view's slot has no run to show.
        #expect(ToolbarSlot.dot(slotFolded: true, content: .newGoal, run: failed, unread: nil) == nil)
    }
}
