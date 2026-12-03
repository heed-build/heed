import Foundation
@testable import HeedCore
import Testing

/// The Settings window's keyboard: the ring on a row, what `h` `l` `space` write, the status card, the sidebar's marks.
struct SettingsRowFocusTests {
    private let toggle = SettingsRowControl.toggle(path: ["a", "on"], isOn: false)
    private let choice = SettingsRowControl.choice(
        path: ["a", "mode"],
        options: ["ask", "always", "never"],
        current: "ask"
    )
    private let stepper = SettingsRowControl.stepper(
        path: ["a", "n"], value: 3, step: 1, range: 1 ... 5, places: 0
    )

    private func focus(on id: String? = nil) -> SettingsRowFocus {
        SettingsRowFocus(rows: [
            SettingsRowSpec(id: "text", label: "Name"),
            SettingsRowSpec(id: "toggle", label: "Shell split", control: toggle),
            SettingsRowSpec(id: "choice", label: "Resume on launch", control: choice),
            SettingsRowSpec(id: "stepper", label: "Max rounds", control: stepper),
        ], focused: id)
    }

    @Test func jMovesDownAndKUpAndTheRingStopsAtTheEnds() {
        var rows = focus()
        rows.move(by: 1)
        #expect(rows.focused == "text")
        rows.move(by: 1)
        #expect(rows.focused == "toggle")
        rows.move(by: -1)
        rows.move(by: -1)
        #expect(rows.focused == "text")
        rows.jump(toEnd: true)
        rows.move(by: 1)
        #expect(rows.focused == "stepper")
    }

    @Test func kWithNoRingLandsOnTheLastRow() {
        var rows = focus()
        rows.move(by: -1)
        #expect(rows.focused == "stepper")
    }

    @Test func rowsThatVanishTakeTheRingWithThem() {
        var rows = focus(on: "choice")
        rows.update([SettingsRowSpec(id: "text", label: "Name")])
        #expect(rows.focused == nil)
        var kept = focus(on: "choice")
        kept.update(kept.rows.reversed())
        #expect(kept.focused == "choice")
    }

    @Test func lAndHStepThroughAChoiceAndStopAtItsEnds() {
        let rows = focus(on: "choice")
        #expect(rows.change(by: 1) == SettingsRowWrite(path: ["a", "mode"], value: .string("always")))
        #expect(rows.change(by: -1) == nil)
        var last = rows
        last.update(rows.rows.map { $0.id == "choice" ? SettingsRowSpec(
            id: "choice", label: "x",
            control: .choice(path: ["a", "mode"], options: ["ask", "always", "never"], current: "never")
        ) : $0 })
        #expect(last.change(by: 1) == nil)
        #expect(last.change(by: -1) == SettingsRowWrite(path: ["a", "mode"], value: .string("always")))
    }

    @Test func aStepperStepsInsideItsRange() {
        let rows = focus(on: "stepper")
        #expect(rows.change(by: 1) == SettingsRowWrite(path: ["a", "n"], value: .integer(4)))
        #expect(rows.change(by: -1) == SettingsRowWrite(path: ["a", "n"], value: .integer(2)))
        let top = SettingsRowFocus(rows: [SettingsRowSpec(
            id: "s", label: "s", control: .stepper(path: ["n"], value: 5, step: 1, range: 1 ... 5, places: 0)
        )], focused: "s")
        #expect(top.change(by: 1) == nil)
    }

    @Test func aDecimalStepperRoundsToItsPlaces() {
        let rows = SettingsRowFocus(rows: [SettingsRowSpec(
            id: "s", label: "s", control: .stepper(path: ["x"], value: 0.1, step: 0.1, range: 0 ... 1, places: 1)
        )], focused: "s")
        #expect(rows.change(by: 1) == SettingsRowWrite(path: ["x"], value: .float(0.2)))
    }

    @Test func spaceFlipsASwitchAndCyclesAChoice() {
        #expect(focus(on: "toggle").toggle() == SettingsRowWrite(path: ["a", "on"], value: .bool(true)))
        #expect(focus(on: "choice").toggle() == SettingsRowWrite(path: ["a", "mode"], value: .string("always")))
        #expect(focus(on: "text").toggle() == nil)
        #expect(focus().toggle() == nil)
    }

    @Test func aChoiceWhoseNextOptionIsTheDefaultRemovesTheKey() {
        let rows = SettingsRowFocus(rows: [SettingsRowSpec(
            id: "c", label: "c", control: .choice(path: ["k"], options: ["", "squash"], current: "squash")
        )], focused: "c")
        #expect(rows.toggle() == SettingsRowWrite(path: ["k"], value: nil))
    }

    @Test func hAndLDoNothingOnASwitchOrAPlainRow() {
        #expect(focus(on: "toggle").change(by: 1) == nil)
        #expect(focus(on: "text").change(by: 1) == nil)
    }

    @Test func thePositionReadsOneOfN() {
        #expect(focus().position == "4 settings")
        #expect(focus(on: "choice").position == "3 of 4")
        #expect(SettingsRowFocus().position == "")
    }
}

struct SettingsStatusTests {
    private func rows(_ control: SettingsRowControl) -> SettingsRowFocus {
        SettingsRowFocus(
            rows: [SettingsRowSpec(id: "r", label: "Resume on launch", control: control)], focused: "r"
        )
    }

    @Test func normalNamesTheRowAndTheKeyThatChangesIt() {
        let card = SettingsStatus.card(
            page: .general, focus: rows(.choice(path: ["p"], options: ["a", "b"], current: "a")), query: "",
            typing: false, keysShown: false
        )
        #expect(card.pill == "NORMAL")
        #expect(card.crumb == "Settings · General · Resume on launch")
        #expect(card.hints.map(StatusCard.text) == ["h l change", "/ search"])
        #expect(card.position == "1 of 1")
    }

    @Test func aSwitchSaysSpace() {
        let card = SettingsStatus.card(
            page: .general, focus: rows(.toggle(path: ["p"], isOn: true)), query: "", typing: false, keysShown: false
        )
        #expect(card.hints.first.map(StatusCard.text) == "space toggle")
    }

    @Test func theCardNeverCarriesMoreThanTwoHints() {
        for control in [SettingsRowControl.none, .toggle(path: [], isOn: true)] {
            for keys in [false, true] {
                let card = SettingsStatus.card(
                    page: .keys, focus: rows(control), query: "", typing: false, keysShown: keys
                )
                #expect(card.hints.count <= StatusCard.maxHints)
            }
        }
    }

    @Test func typingInTheSearchIsFilterMode() {
        let card = SettingsStatus.card(
            page: .general, focus: SettingsRowFocus(), query: " resume ", typing: true, keysShown: false
        )
        #expect(card.pill == "FILTER")
        #expect(card.crumb == "Settings · search “resume”")
        #expect(card.hints.map(StatusCard.text) == ["↩ open", "⎋ clear"])
    }

    @Test func aKeptSearchStaysNormalAndNamesTheSearch() {
        let card = SettingsStatus.card(
            page: .general, focus: SettingsRowFocus(), query: "resume", typing: false, keysShown: false
        )
        #expect(card.pill == "NORMAL")
        #expect(card.crumb == "Settings · search “resume”")
    }

    @Test func fShowsKeysAsHint() {
        let card = SettingsStatus.card(
            page: .general, focus: SettingsRowFocus(), query: "", typing: false, keysShown: true
        )
        #expect(card.pill == "HINT")
    }
}

struct SettingsKeysTests {
    /// Every key of the scope binds, none waiting on a NORMAL key, and every command it runs exists.
    @Test func everyKeyBindsAndRunsAKnownCommand() {
        let built = Keymaps.build()
        for scope in SettingsKeys.scopes {
            #expect(!built.problems.contains { $0.message.contains("[keys.\(scope)]") }, "\(scope)")
            for (notation, command) in SettingsKeys.scoped[scope] ?? [] {
                let keys = try? KeyNotation.parse(notation)
                #expect(keys.map { built.scoped[scope]?.lookup($0) } == .some(.command(command)), "\(notation)")
                #expect(Commands.spec(CommandInvocation(parsing: command).name) != nil, "\(command)")
            }
        }
    }

    @Test func theKeysTheBoardsNameAreBound() {
        let keymap = Keymaps.build().scoped["settings"]
        for (notation, command) in [
            ("j", "settings.row 1"), ("k", "settings.row -1"), ("h", "settings.change -1"),
            ("l", "settings.change 1"), ("/", "settings.search"), ("F", "settings.keys"),
            ("<Esc>", "settings.close"), ("<CR>", "settings.toggle"), ("<Space>", "settings.toggle"),
        ] {
            let keys = try? KeyNotation.parse(notation)
            #expect(keys.flatMap { keymap?.lookup($0) } == .command(command), "\(notation)")
        }
    }

    @Test func settingsPagesStillOpenByTheirOldNames() {
        #expect(SettingsPage.named("keys") == .keys)
        #expect(SettingsPage.named("modes") == .keys)
        #expect(SettingsPage.named("pilot") == .pilot)
        #expect(SettingsPage.named("model-calls") == .modelCalls)
    }
}

struct SettingsMarksTests {
    @Test func aPageWithGapsOrRefusedValuesShowsADotAndTheirCount() {
        let gaps = SettingsCatalog.gaps(in: .default, chosen: ChosenSettings())
        let marks = SettingsMarks(gaps: gaps, counts: SettingsCatalog.counts(in: .default))
        let withGaps = Set(gaps.map(\.page))
        for page in SettingsPage.allCases {
            #expect(marks.showsDot(page) == withGaps.contains(page), "\(page)")
            #expect(marks.gaps(page) == gaps.count { $0.page == page })
        }
        #expect(withGaps.isEmpty == false)
        for group in SettingsGroup.allCases {
            #expect(marks.count(group) == group.pages.reduce(0) { $0 + marks.count($1) })
        }
    }

    @Test func aDecidedSettingIsNoLongerAGap() {
        let gaps = SettingsCatalog.gaps(in: .default, chosen: ChosenSettings())
        let first = gaps[0]
        var chosen = ChosenSettings()
        chosen.choose(first.id)
        let after = SettingsCatalog.gaps(in: .default, chosen: chosen)
        let marks = SettingsMarks(gaps: after, counts: SettingsCatalog.counts(in: .default))
        #expect(marks.gaps(first.page) == gaps.count { $0.page == first.page } - 1)
    }

    @Test func aRefusedValueMarksItsPageRed() {
        let (config, problems) = ConfigLoader.decode("[pilot]\ngreen = \"sometimes\"\n")
        let marks = SettingsMarks(
            gaps: [], counts: SettingsCatalog.counts(in: config ?? .default, problems: problems)
        )
        #expect(marks.isProblem(.pilot))
        #expect(marks.showsDot(.pilot))
        #expect(!marks.showsDot(.general))
    }

    @Test func aSettingsPathNamesItsGroupPageAndSection() {
        #expect(SettingsPage.general.path(section: "Sessions") == ["Heed", "General", "Sessions"])
        // A part that repeats the one before it is said once.
        #expect(SettingsPage.agents.path() == ["Agents"])
        #expect(SettingsPage.agents.path(section: "Agents") == ["Agents"])
        #expect(SettingsPage.pilot.path(section: "Get it green") == ["GitHub", "Autopilot", "Get it green"])
    }
}

struct BindingsTableTests {
    private func table(_ source: String = "") -> [BindingRow] {
        let config = ConfigLoader.decode(source).config ?? .default
        let built = config.keymaps()
        return BindingsTable.rows(
            keymaps: built.keymaps, scoped: built.scoped, overrides: config.keys, scopedOverrides: config.scopedKeys,
            problems: built.problems
        )
    }

    @Test func listsEveryDefaultBindingOnceWithItsScope() {
        let rows = table()
        let built = HeedConfig.default.keymaps()
        let expected = Mode.allCases.reduce(0) { $0 + (built.keymaps[$1]?.bindings.count ?? 0) }
            + built.scoped.values.reduce(0) { $0 + $1.bindings.count }
        #expect(rows.count == expected)
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(rows.allSatisfy { !$0.changed && $0.conflict == nil })
        #expect(rows.contains { $0.scope == "normal" && $0.command == "mode.hint" })
    }

    @Test func aRebindIsMarkedChangedAndNothingElseIs() {
        let rows = table("[keys.normal]\n\"zq\" = \"mode.hint\"\n")
        let changed = rows.filter(\.changed)
        #expect(changed.count == 1)
        #expect(changed.first?.keys == "zq")
        #expect(changed.first?.command == "mode.hint")
    }

    @Test func aBindingHeedCouldNotKeepIsListedAsAConflict() {
        // `g` is a prefix of NORMAL's `gg`: binding it would stop `gg` ever firing.
        let rows = table("[keys.normal]\n\"g\" = \"mode.hint\"\n")
        let conflicts = rows.filter { $0.conflict != nil }
        #expect(conflicts.count == 1)
        #expect(conflicts.first?.keys == "g")
        #expect(conflicts.first?.scope == "normal")
    }

    @Test func filtersByWordsScopeAndModified() {
        let rows = table("[keys.normal]\n\"zq\" = \"mode.hint\"\n")
        #expect(BindingsTable.filter(rows, text: "mode.hint").allSatisfy { $0.command.contains("mode.hint") })
        #expect(BindingsTable.filter(rows, text: "").count == rows.count)
        #expect(BindingsTable.filter(rows, text: "", scope: "visual").allSatisfy { $0.scope == "visual" })
        #expect(BindingsTable.filter(rows, text: "", modifiedOnly: true).count == 1)
        #expect(BindingsTable.filter(rows, text: "zzzzqqq").isEmpty)
        #expect(BindingsTable.count(shown: 6, of: 212) == "6 of 212")
    }

    @Test func scopesListTheModesFirstThenTheViews() {
        let scopes = BindingsTable.scopes(table())
        #expect(Array(scopes.prefix(2)) == ["normal", "insert"])
        #expect(scopes.contains("settings"))
        let views = scopes.drop { Mode.allCases.map(\.rawValue).contains($0) }
        #expect(Array(views) == views.sorted())
    }
}

struct PilotCoverageTests {
    private let repos = [
        Repo(org: "acme", name: "docs-toolkit"), Repo(org: "acme", name: "docs-website"),
        Repo(org: "acme", name: "ingest"), Repo(org: "globex", name: "markgraph"),
    ]

    private func rules(_ source: String) -> PilotRules { (ConfigLoader.decode(source).config ?? .default).pilot }

    @Test func countsWhereGreenIsOnAndWhichReposSayTheirOwn() {
        let coverage = PilotCoverage(setting: .green, repos: repos, rules: rules("""
        [pilot]
        green = "ask"
        [repos."acme/docs-toolkit"]
        green = "auto"
        [orgs.globex]
        green = "off"
        """))
        #expect(coverage.onCount == 1)
        #expect(coverage.headline == "Green is on in 1 of 4 repos")
        #expect(coverage.entries.map(\.level) == [.on, .ask, .ask, .off])
        #expect(coverage.overrides.map(\.repo) == ["docs-toolkit", "markgraph"])
    }

    @Test func saysSoWhenNothingIsOn() {
        let coverage = PilotCoverage(setting: .green, repos: repos, rules: rules("[pilot]\ngreen = \"off\"\n"))
        #expect(coverage.headline == "Green is off in all 4 repos")
        #expect(PilotCoverage(setting: .green, repos: [], rules: PilotRules()).headline == "Green: no repos yet")
    }

    @Test func mergeCountsAnythingButOff() {
        let coverage = PilotCoverage(setting: .merge, repos: repos, rules: rules("[pilot]\nmerge = \"heed\"\n"))
        #expect(coverage.onCount == 4)
        #expect(coverage.headline == "Merging is on in 4 of 4 repos")
    }

    @Test func levelsCarryTheButtonsGlyphs() {
        #expect(PullActions.glyph(green: .auto).symbol == "bolt.fill")
        #expect(PullActions.glyph(green: .ask).symbol == "cursorarrow")
        #expect(PullActions.glyph(green: .off).symbol == "cursorarrow")
        #expect(AutoFeed.allCases.map(\.levelTitle) == ["Off", "Ask", "Auto"])
        #expect(MergeMode.allCases.map(\.levelTitle) == ["Off", "Auto", "Heed"])
        #expect(SettingsTab.instructions.pillTitle == "Instructions")
    }
}
