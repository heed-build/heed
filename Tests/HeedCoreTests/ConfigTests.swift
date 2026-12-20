import Foundation
@testable import HeedCore
import Testing

struct TOMLTests {
    @Test func parsesTheConstructsTheConfigUses() throws {
        let doc = try TOMLDocument("""
        # comment
        top = "level" # trailing
        [worktrees]
        root = '~/code/wt'
        roots = [
          "~/Projects", # one
          "~/code",
        ]
        [agents.claude]
        command = "claude \\"quoted\\""
        days = 1_4
        ratio = 0.5
        on = true
        [repos."acme/docs-toolkit".tasks]
        test = "dotnet test"
        inline = { a = 1, "b c" = "d" }
        prompt = \"\"\"
        line one
        line two\"\"\"
        """)
        #expect(doc.root.value(at: ["top"]) == .string("level"))
        #expect(doc.root.value(at: ["worktrees", "root"]) == .string("~/code/wt"))
        #expect(doc.root.value(at: ["worktrees", "roots"])?.array?.count == 2)
        #expect(doc.root.value(at: ["agents", "claude", "command"]) == .string("claude \"quoted\""))
        #expect(doc.root.value(at: ["agents", "claude", "days"]) == .integer(14))
        #expect(doc.root.value(at: ["agents", "claude", "ratio"]) == .float(0.5))
        #expect(doc.root.value(at: ["agents", "claude", "on"]) == .bool(true))
        #expect(doc.root.value(at: ["repos", "acme/docs-toolkit", "tasks", "test"]) == .string("dotnet test"))
        #expect(doc.root.value(at: ["repos", "acme/docs-toolkit", "tasks", "inline", "b c"]) == .string("d"))
        #expect(doc.root
            .value(at: ["repos", "acme/docs-toolkit", "tasks", "prompt"]) == .string("line one\nline two"))
    }

    @Test func reportsErrorsWithLines() {
        #expect(throws: TOMLError.self) { try TOMLDocument("a = \"open") }
        #expect(throws: TOMLError.self) { try TOMLDocument("[[arrays]]") }
        #expect(throws: TOMLError.self) { try TOMLDocument("a = 1\na = 2") }
        do {
            _ = try TOMLDocument("ok = 1\n[t]\nbad = \n")
        } catch {
            #expect(error.line == 3)
        }
    }

    @Test func settingKeepsCommentsAndLayout() throws {
        let source = """
        # my notes
        [worktrees]
        root = "~/code/wt"   # where they go

        [cleanup]
        idle_days = 14
        """
        let doc = try TOMLDocument(source)
        let edited = doc.setting(["worktrees", "root"], to: .string("~/wt"))
        #expect(edited.contains("root = \"~/wt\"   # where they go"))
        #expect(edited.contains("# my notes"))
        let added = try TOMLDocument(edited).setting(["cleanup", "delete_branch"], to: .bool(false))
        #expect(added.contains("idle_days = 14\ndelete_branch = false"))
        let newTable = try TOMLDocument(added).setting(["orgs", "acme", "color"], to: .string("teal"))
        #expect(try TOMLDocument(newTable).root.value(at: ["orgs", "acme", "color"]) == .string("teal"))
        #expect(newTable.hasSuffix("[orgs.acme]\ncolor = \"teal\"\n"))
    }
}

struct ConfigTests {
    @Test func theDefaultFileMeansTheDefaults() {
        let (config, problems) = ConfigLoader.decode(ConfigLoader.defaultSource)
        #expect(problems.isEmpty)
        #expect(config == HeedConfig.default)
        #expect(config?.insertEscape == "<C-\\>")
    }

    /// The Issues view's settings went with it. A file that still has them loads: `"involved"` (the old default,
    /// written into every config.toml) is what heed does now and passes quietly; anything else says it does nothing.
    /// So do `[keys.inbox]` and `[keys.issues]`, whose views are gone.
    @Test func theIssuesViewsSettingsStillLoad() throws {
        let (config, problems) = ConfigLoader.decode("""
        [issues]
        default = "involved"
        [orgs.globex]
        color = "pink"
        issues = "all"
        [repos."globex/noisy"]
        issues = "involved"
        [repos."employer/x"]
        issues = "sometimes"
        [keys.inbox]
        x = "items.read"
        """)
        let loaded = try #require(config)
        #expect(loaded.orgColors == ["globex": "pink"])
        #expect(problems.map(\.path).sorted() == ["keys.inbox", "orgs.globex.issues", "repos.employer/x.issues"])
        #expect(problems.allSatisfy { $0.message.hasPrefix("no longer used") })
    }

    @Test func valuesOverrideAndCustomAgentsAppear() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [worktrees]
        root = "~/wt"
        [sessions]
        default_agent = "mytool"
        resume_on_launch = "always"
        [agents.mytool]
        command = "mytool --fast"
        prompt = "stdin"
        [agents.codex]
        resume = ""
        [orgs.acme]
        color = "teal"
        [repos."acme/docs-toolkit".tasks]
        test = "dotnet test"
        [keys]
        insert_escape = "<C-g>"
        [keys.normal]
        "J" = "row.next"
        [keys.repos]
        "D" = "select.remove"
        """)
        #expect(problems.isEmpty)
        let config = try #require(decoded)
        #expect(config.work.worktreeRoot == "~/wt")
        #expect(config.work.resumeOnLaunch == .always)
        #expect(config.work.agent("mytool")?.prompt == .stdin)
        #expect(config.work.agent("codex")?.resumeArguments == nil)
        #expect(config.orgColors["acme"] == "teal")
        #expect(config.repos["acme/docs-toolkit"]?.tasks.first?.1 == "dotnet test")
        let built = config.keymaps()
        #expect(built.problems.isEmpty)
        #expect(try built.keymaps[.normal]?.lookup(KeyNotation.parse("J")) == .command("row.next"))
        #expect(try built.keymaps[.insert]?.lookup(KeyNotation.parse("<C-g>")) == .command("mode.normal"))
        #expect(try built.scoped["repos"]?.lookup(KeyNotation.parse("D")) == .command("select.remove"))
    }

    @Test func badValuesAreReportedAndDefaultsKept() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [sessions]
        resume_on_launch = "sometimes"
        default_agent = "nobody"
        [cleanup]
        idle_days = 0
        [agents.ghost]
        prompt = "argument"
        [keys.nonsense]
        "x" = "row.next"
        """)
        let config = try #require(decoded)
        #expect(config.work.resumeOnLaunch == .ask)
        #expect(config.work.defaultAgent == "claude")
        #expect(config.cleanup.idleDays == 14)
        #expect(Set(problems.map(\.path)) == [
            "sessions.resume_on_launch", "sessions.default_agent", "cleanup.idle_days", "agents.ghost.command",
            "keys.nonsense",
        ])
    }

    @Test func syntaxErrorsGiveNoConfig() {
        let (config, problems) = ConfigLoader.decode("[worktrees\nroot = 1")
        #expect(config == nil)
        #expect(problems.first?.message.contains("line 1") == true)
    }
}

struct OutsideWindowConfigTests {
    @Test func uiAndActivateShortcutDecode() {
        #expect(HeedConfig.default.showMenuBarItem && HeedConfig.default.showDockState)
        #expect(HeedConfig.default.globalActivate == "<C-M-h>")
        let (config, problems) = ConfigLoader.decode("""
        [ui]
        menu_bar = false
        dock_state = false
        [keys]
        global_activate = ""
        """)
        #expect(problems.isEmpty)
        #expect(config?.showMenuBarItem == false)
        #expect(config?.showDockState == false)
        #expect(config?.globalActivate == "")
    }

    @Test func theFrostedTintIsAutoUnlessSet() {
        #expect(HeedConfig.default.frostedTint == .auto)
        for tint in FrostedTint.allCases {
            let (config, problems) = ConfigLoader.decode("[ui]\nfrosted_tint = \"\(tint.rawValue)\"\n")
            #expect(problems.isEmpty && config?.frostedTint == tint)
        }
    }

    @Test func anUnknownTintIsAProblemAndKeepsTheDefault() {
        let (config, problems) = ConfigLoader.decode("[ui]\nfrosted_tint = \"night\"\n")
        #expect(problems.map(\.path) == ["ui.frosted_tint"])
        #expect(problems.map(\.message) == ["expected auto, light, dark or solid"])
        #expect(config?.frostedTint == .auto)
    }

    /// The classic light theme was removed: a config that still names a style (any value) loads without a problem and
    /// gets the one light theme.
    @Test func anOldLightStyleIsIgnoredWithoutAProblem() {
        for style in ["classic", "frosted", "glass"] {
            let (config, problems) = ConfigLoader.decode("[ui]\nlight_style = \"\(style)\"\nframed = 1\n")
            #expect(problems.isEmpty, "light_style = \(style)")
            #expect(config?.frostedTint == .auto)
        }
    }

    @Test func appearanceFollowsTheSystemUnlessSet() {
        #expect(HeedConfig.default.appearance == .system)
        for appearance in Appearance.allCases {
            let (config, problems) = ConfigLoader.decode("[ui]\nappearance = \"\(appearance.rawValue)\"\n")
            #expect(problems.isEmpty)
            #expect(config?.appearance == appearance)
        }
        #expect(HeedConfig.default.darkTerminal == false)
        #expect(ConfigLoader.decode("[ui]\ndark_terminal = true\n").0?.darkTerminal == true)
        let (config, problems) = ConfigLoader.decode("[ui]\nappearance = \"sepia\"\n")
        #expect(problems.map(\.path) == ["ui.appearance"])
        #expect(config?.appearance == .system)
    }

    @Test func theSummaryOpensAfterEightHoursAwayByDefault() {
        #expect(HeedConfig.default.summaryAwayHours == 8)
        let (config, problems) = ConfigLoader.decode("""
        [summary]
        away_hours = 0
        """)
        #expect(problems.isEmpty)
        #expect(config?.summaryAwayHours == 0)
    }

    @Test func updatesAreCheckedAndAskedAboutByDefault() {
        #expect(HeedConfig.default.updates == UpdateSettings(check: true, install: .ask))
        let (config, problems) = ConfigLoader.decode("""
        [updates]
        check = false
        install = "auto"
        """)
        #expect(problems.isEmpty)
        #expect(config?.updates == UpdateSettings(check: false, install: .auto))
        let (_, bad) = ConfigLoader.decode("""
        [updates]
        install = "silently"
        """)
        #expect(bad.map(\.path) == ["updates.install"])
    }
}
