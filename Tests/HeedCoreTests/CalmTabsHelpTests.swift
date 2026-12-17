import Testing

@testable import HeedCore

@Suite("Tabs and panes chrome")
struct PaneChromeTests {
    @Test("one tab hides the bar and the focused pane's header carries the controls")
    func singleTab() {
        #expect(!PaneChrome.showsTabBar(tabCount: 1))
        #expect(PaneChrome.barTools(tabCount: 1, paneCount: 1).isEmpty)
        #expect(PaneChrome.headerTools(tabCount: 1, paneCount: 1).map(\.command)
            == ["pane.split.right", "pane.split.below", "tab.new"])
    }

    @Test("zoom joins the header once there are panes to zoom into")
    func zoomAppears() {
        #expect(PaneChrome.headerTools(tabCount: 1, paneCount: 2).map(\.command)
            == ["pane.split.right", "pane.split.below", "pane.zoom", "tab.new"])
    }

    @Test("several tabs show the bar, with the controls on it and none in the header")
    func severalTabs() {
        #expect(PaneChrome.showsTabBar(tabCount: 2))
        #expect(PaneChrome.headerTools(tabCount: 3, paneCount: 2).isEmpty)
        let tools = PaneChrome.barTools(tabCount: 2, paneCount: 1)
        #expect(tools.map(\.command) == ["pane.split.right", "pane.split.below", "pane.zoom"])
        #expect(tools.map(\.enabled) == [true, true, false])
        #expect(PaneChrome.barTools(tabCount: 2, paneCount: 2).last?.enabled == true)
    }

    @Test("closing back to one tab hides the bar again")
    func backToOne() {
        #expect(PaneChrome.showsTabBar(tabCount: 2))
        #expect(!PaneChrome.showsTabBar(tabCount: 1))
    }

    @Test("every control is a command that exists, so the keys keep working")
    func commandsExist() {
        for tool in PaneChrome.headerTools(tabCount: 1, paneCount: 2) + PaneChrome.barTools(tabCount: 2, paneCount: 2) {
            #expect(Commands.spec(tool.command) != nil, "\(tool.command)")
        }
    }
}

@Suite("Keyboard help sheet")
struct HelpSheetTests {
    private func query(
        _ tab: HelpSheet.Tab = .normal, text: String = "", isSessions: Bool = true, commands: [String] = []
    ) -> HelpSheet.Query {
        .init(tab: tab, viewTitle: "Sessions", isSessions: isSessions, viewCommands: commands, text: text)
    }

    @Test("every named command exists")
    func commandsExist() {
        for tab in HelpSheet.Tab.allCases {
            for section in HelpSheet.sections(query(tab)) {
                for row in section.rows {
                    for case let .command(name) in row.keys {
                        #expect(Commands.spec(name) != nil, "\(tab) \(section.title): \(name)")
                    }
                }
            }
        }
    }

    @Test("the view's keys come first with a you-are-here chip, then Move, Views, Panes and tabs, Modes")
    func normalOrder() {
        let sections = HelpSheet.sections(query())
        #expect(sections.map(\.title) == ["In Sessions", "Move", "Views", "Panes and tabs", "Modes"])
        #expect(sections.first?.chip == "you are here")
        #expect(sections.dropFirst().allSatisfy { $0.chip == nil })
    }

    @Test("the Views card lists the views in the top bar's order")
    func viewsCardOrder() throws {
        let views = try #require(HelpSheet.sections(query()).first { $0.title == "Views" })
        #expect(views.rows.map(\.label) == ["Sessions", "Browse", "Goals", "Autopilot", "Insights"])
    }

    @Test("a view with no curated keys lists what its keymap binds, once, without repeating the generic sections")
    func derived() {
        let sections = HelpSheet.sections(
            query(isSessions: false, commands: ["history.reopen", "row.next", "history.reopen", "history.events"])
        )
        let names = sections[0].rows.compactMap(\.runs)
        #expect(names == ["history.reopen", "history.events"])
    }

    @Test("a tab per mode, FILTER only while the / line is open")
    func tabs() {
        #expect(HelpSheet.Tab(mode: .normal, filtering: true) == .filter)
        #expect(HelpSheet.Tab(mode: .insert, filtering: true) == .insert)
        #expect(HelpSheet.Tab(mode: .command, filtering: false) == .command)
        #expect(HelpSheet.Tab(name: .ask) == .ask)
        #expect(HelpSheet.Tab(name: .zoom) == .zoom)
        #expect(HelpSheet.Tab(name: .run) == .run)
        #expect(HelpSheet.Tab.allCases.map(\.rawValue) == ModeName.allCases.map(\.rawValue))
    }

    @Test("ASK and ZOOM each have a section that says what its keys do")
    func askAndZoomTabs() {
        let ask = HelpSheet.sections(query(.ask))
        #expect(ask.map(\.title) == ["In ASK"])
        #expect(ask[0].rows.compactMap(\.runs).contains("swarm.answer"))
        #expect(ask[0].rows.compactMap(\.runs).contains("asks.leave"))
        let zoom = HelpSheet.sections(query(.zoom))
        #expect(zoom.map(\.title) == ["In ZOOM"])
        #expect(zoom[0].rows.compactMap(\.runs).contains("pane.zoom"))
        #expect(!HelpSheet.Tab.ask.blurb.isEmpty && !HelpSheet.Tab.zoom.blurb.isEmpty)
    }

    @Test("RUN lists the keys of the Runs card, every one a command with a key in RUN's scope")
    func runTab() {
        let run = HelpSheet.sections(query(.run))
        #expect(run.map(\.title) == ["In RUN"])
        let commands = run[0].rows.flatMap(\.keys).compactMap { key -> String? in
            if case let .command(name) = key { name } else { nil }
        }
        let bound = Set(DefaultKeys.scoped["sessionsruns"]?.map(\.1) ?? [])
        for name in commands where name.hasPrefix("taskrun.") {
            #expect(bound.contains(name), "\(name) has no key in RUN")
        }
        #expect(!HelpSheet.Tab.run.blurb.isEmpty)
    }

    @Test("INSERT names the configured escape chord once, and not twice when it is the default one")
    func insertEscape() {
        let custom = HelpSheet.sections(.init(tab: .insert, viewTitle: "", isSessions: true, insertEscape: "⌃\\"))
        #expect(custom[0].rows[0].keys == [.literal("⇧⎋"), .literal("⌃\\")])
        let same = HelpSheet.sections(.init(tab: .insert, viewTitle: "", isSessions: true, insertEscape: "⇧⎋"))
        #expect(same[0].rows[0].keys == [.literal("⇧⎋")])
    }

    @Test("a search finds commands by name, summary and key, across every tab")
    func search() {
        let byName = HelpSheet.sections(query(.insert, text: "split"))
        #expect(byName[0].title == "Matches")
        #expect(byName[0].rows.compactMap(\.runs).contains("pane.split.right"))
        let byKey = HelpSheet.sections(.init(
            tab: .normal, viewTitle: "", isSessions: true, text: "⌃w v",
            keyText: { $0 == "pane.split.right" ? "⌃w v" : nil }
        ))
        #expect(byKey[0].rows.compactMap(\.runs) == ["pane.split.right"])
        #expect(HelpSheet.sections(query(text: "zzzzqq"))[0].title.hasPrefix("Nothing matches"))
    }

    @Test("a row label is a short first clause")
    func labels() {
        #expect(HelpSheet.shortLabel("split right") == "Split right")
        #expect(HelpSheet.shortLabel("pin the session; it stays on top") == "Pin the session")
        #expect(HelpSheet.shortLabel(String(repeating: "word ", count: 20)).count <= 36)
    }

    @Test("the legend has every state, the dotted ring, the autopilot bolt and the pointer")
    func legend() {
        let glyphs = HelpSheet.legend.map(\.glyph)
        for state in AgentState.allCases {
            #expect(glyphs.contains(.state(state, guessed: false)))
        }
        #expect(glyphs.contains(.state(.working, guessed: true)))
        #expect(glyphs.contains(.autopilot))
        #expect(glyphs.contains(.pointer))
    }
}

@Suite("Start work hints")
struct StartWorkFootTests {
    @Test("three hints in either mode, ending in the way out")
    func three() {
        for editing in [true, false] {
            let hints = StartWorkFoot.hints(editing: editing)
            #expect(hints.count == 3)
            #expect(hints[1].key == "⌘↩")
            #expect(hints[2].key == "⎋")
        }
        #expect(StartWorkFoot.hints(editing: true)[2].label == "stop typing")
        #expect(StartWorkFoot.hints(editing: false)[2].label == "cancel")
        #expect(StartWorkFoot.pill(editing: true) == "INSERT")
        #expect(StartWorkFoot.pill(editing: false) == "NORMAL")
    }
}

@Suite("Leader panel")
struct LeaderPanelTests {
    @Test("each leader has a name, and an unknown one still reads")
    func titles() {
        #expect(LeaderPanel.title(forPending: "g") == "go to")
        #expect(LeaderPanel.title(forPending: "⌃w") == "panes and tabs")
        #expect(LeaderPanel.title(forPending: "'") == "jump to a pin")
        #expect(LeaderPanel.title(forPending: "q") == "then")
    }
}

struct PaneRingTests {
    @Test func theInputRingIsOnlyOnTheFocusedPaneInInsert() {
        #expect(PaneChrome.ring(paneFocused: true, insert: true) == .input)
        #expect(PaneChrome.ring(paneFocused: true, insert: false) == .quiet)
        #expect(PaneChrome.ring(paneFocused: false, insert: true) == .none)
        #expect(PaneChrome.ring(paneFocused: false, insert: false) == .none)
        #expect(PaneChrome.ringWidth == 1.5)
    }
}
