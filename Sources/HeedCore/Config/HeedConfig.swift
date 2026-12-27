import Foundation

/// Everything `~/.config/heed/config.toml` says, as domain values. Every section has one shape: agents are all
/// `[agents.<name>]` with the same fields (built-in or custom), key bindings are `[keys.<mode or view>]` tables of
/// notation = command, repos and orgs are keyed by name.
public struct HeedConfig: Equatable, Sendable {
    public var work: WorkSettings
    public var insertEscape: String
    /// The system-wide shortcut that opens Start work over any app; "" turns it off.
    public var globalStartWork = "<C-M-Space>"
    /// The system-wide shortcut that brings Heed to the front; "" turns it off.
    public var globalActivate = "<C-M-h>"
    /// `[ui]`: Heed outside its window.
    public var showMenuBarItem = true
    public var showDockState = true
    /// `[ui] appearance`: heed's colours, light, dark, or whichever macOS is using.
    public var appearance = Appearance.system
    /// `[ui] dark_terminal`: terminal panes stay dark when the rest of heed is light.
    public var darkTerminal = false
    /// `[ui] frosted_tint`: how much white the frosted glass carries over the desktop behind the window.
    public var frostedTint = FrostedTint.auto
    /// `[zen] appearance`: the field Zen draws on, black or white whatever the window is, or the window's own.
    public var zenAppearance = ZenAppearance.auto
    /// `[notifications]`: a macOS notification when a session starts needing you.
    public var notifications = NotificationSettings()
    /// `[approvals]`: how long an agent's permission hook waits for your answer in heed.
    public var approvals = ApprovalSettings()
    /// `[attention]`: quiet hours, which notifications respect.
    public var attention = AttentionSettings()
    public var browse = BrowseSettings()
    /// `[summary] away_hours`: how long away (from the Mac, or with heed quit) before the summary of what happened
    /// opens on its own; 0 never opens it.
    public var summaryAwayHours = 8
    /// `[summary] when`, `idle_hours`, `include`: when History's ledger is written, and what it holds.
    public var ledger = LedgerSettings()
    /// `[keys.normal]`, `[keys.visual]`, ...: overrides laid over the defaults.
    public var keys: [Mode: [(String, String)]]
    /// `[keys.repos]`, `[keys.attention]`, ...: per-view overrides.
    public var scopedKeys: [String: [(String, String)]]
    public var orgColors: [String: String]
    public var repos: [String: RepoConfig]
    public var cleanup: CleanupRule
    public var githubPollSeconds: Int
    public var tools = ToolSettings()
    /// `[pilot]`, with org and repo levels: watching PRs, get it green.
    public var pilot = PilotRules()
    /// `[hosts.<name>]`: machines heed drives over ssh, by name.
    public var hosts: [String: HostConfig] = [:]
    /// `[connect]`: whether this heed talks to other heeds over your tailnet (experimental, off by default).
    public var connect = ConnectSettings()
    /// `[peers.<name>]`: the heeds and phones on your tailnet, and how far each may go on this Mac.
    public var peers: [String: PeerConfig] = [:]
    /// `[updates]`: whether heed looks for a new version, and whether it asks before installing one.
    public var updates = UpdateSettings()
    /// `[panes]`: how split panes are drawn when the window is too narrow for them.
    public var panes = PaneSettings()
    /// `[nudges]`: what's new after an update, and how often heed points at the settings worth a look.
    public var nudges = NudgeSettings()
    /// `[usage]`: whether the inspector shows a cost, and the prices it estimates one from.
    public var usage = UsageSettings()
    /// `[log]`: how long the call log keeps each kind of call.
    public var log = CallRetention()
    /// `[telemetry]`: heed's receiver for the agents' own OpenTelemetry, and how long it keeps what they send.
    public var telemetry = TelemetrySettings()
    /// `[llm]`, and `llm` / `llm_model` in `[agents.<name>]`: heed's own model calls.
    public var llm = LLMSettings()
    /// `[decisions]`: who answers heed's typed questions (Settings › Decisions & Hunch).
    public var decisions = DecisionSettings()
    /// `[hunch]`: Hunch's checkpoint, and whether it learns from your corrections.
    public var hunch = HunchSettings()
    /// `[mindmap]`: whether finished work is grouped into History's Mindmap, and whether heed may place it alone.
    public var mindmap = MindmapSettings()
    /// `[memory]`: what sessions are told from the Mindmap at launch.
    public var memory = MemorySettings()
    /// `[notes]`: "How we work here", the notes heed adds per repo from what you keep doing.
    public var notes = NotesSettings()
    /// `[recall]`: what the memory tells agents: a brief at the start and read-only tools.
    public var recall = RecallSettings()
    /// `[standup]`: reports on the days you choose, one per Mindmap.
    public var standup = StandupSettings()
    /// `[local]`: what heed keeps on this Mac to learn local decisions from (screen snapshots). Off by default.
    public var local = LocalSettings()
    /// `[start_work]`: whether the on-device model helps Start work guess.
    public var startWork = StartWorkSettings()
    /// `[goals]`: what goals do on their own.
    public var goals = GoalSettings()
    /// `[helpers]`: the agent helpers run over ACP, and what one may spend.
    public var helpers = HelperSettings()
    /// `[personas]`: when the library's personas look at a session's work.
    public var personas = SessionPanelSettings()

    public struct RepoConfig: Equatable, Sendable {
        public var color: String?
        /// Pinned tasks (test, build, docs preview): name → command.
        public var tasks: [(String, String)]

        public static func == (lhs: RepoConfig, rhs: RepoConfig) -> Bool {
            lhs.color == rhs.color && lhs.tasks.map(\.0) == rhs.tasks.map(\.0) && lhs.tasks
                .map(\.1) == rhs.tasks
                .map(\.1)
        }
    }

    public static let `default` = HeedConfig(
        work: .default, insertEscape: DefaultKeys.insertEscape, keys: [:], scopedKeys: [:], orgColors: [:], repos: [:],
        cleanup: CleanupRule(), githubPollSeconds: 60
    )

    public static func == (lhs: HeedConfig, rhs: HeedConfig) -> Bool {
        func flat(_ table: [Mode: [(String, String)]]) -> [String] {
            table.sorted { $0.key.rawValue < $1.key.rawValue }
                .flatMap { mode, pairs in pairs.map { "\(mode):\($0)=\($1)" } }
        }
        func flat(_ table: [String: [(String, String)]]) -> [String] {
            table.sorted { $0.key < $1.key }.flatMap { scope, pairs in pairs.map { "\(scope):\($0)=\($1)" } }
        }
        let same = [
            lhs.work == rhs.work,
            lhs.insertEscape == rhs.insertEscape,
            lhs.globalStartWork == rhs.globalStartWork,
            lhs.globalActivate == rhs.globalActivate,
            lhs.showMenuBarItem == rhs.showMenuBarItem,
            lhs.showDockState == rhs.showDockState,
            lhs.appearance == rhs.appearance,
            lhs.darkTerminal == rhs.darkTerminal,
            lhs.frostedTint == rhs.frostedTint,
            lhs.zenAppearance == rhs.zenAppearance,
            lhs.notifications == rhs.notifications,
            lhs.approvals == rhs.approvals,
            lhs.attention == rhs.attention,
            lhs.browse == rhs.browse,
            lhs.summaryAwayHours == rhs.summaryAwayHours,
            lhs.ledger == rhs.ledger,
            flat(lhs.keys) == flat(rhs.keys),
            flat(lhs.scopedKeys) == flat(rhs.scopedKeys),
            lhs.orgColors == rhs.orgColors,
            lhs.repos == rhs.repos,
            lhs.cleanup == rhs.cleanup,
            lhs.githubPollSeconds == rhs.githubPollSeconds,
            lhs.tools == rhs.tools,
            lhs.pilot == rhs.pilot,
            lhs.hosts == rhs.hosts,
            lhs.connect == rhs.connect,
            lhs.peers == rhs.peers,
            lhs.updates == rhs.updates,
            lhs.panes == rhs.panes,
            lhs.nudges == rhs.nudges,
            lhs.usage == rhs.usage,
            lhs.log == rhs.log,
            lhs.telemetry == rhs.telemetry,
            lhs.llm == rhs.llm,
            lhs.decisions == rhs.decisions,
            lhs.hunch == rhs.hunch,
            lhs.mindmap == rhs.mindmap,
            lhs.memory == rhs.memory,
            lhs.notes == rhs.notes,
            lhs.recall == rhs.recall,
            lhs.standup == rhs.standup,
            lhs.local == rhs.local,
            lhs.startWork == rhs.startWork,
            lhs.goals == rhs.goals,
            lhs.personas == rhs.personas,
        ]
        return !same.contains(false)
    }

    /// The keymaps this config asks for, with problems reported per entry.
    public func keymaps() -> (keymaps: [Mode: Keymap], scoped: [String: Keymap], problems: [Keymaps.Problem]) {
        Keymaps.build(overrides: keys, scopedOverrides: scopedKeys, insertEscape: insertEscape)
    }
}

/// The one cleanup rule of version 1: worktrees with no activity for `idleDays` are removed by the sweep. Dirty or
/// unpushed work is never removed (not configurable), nor anything a pinned session uses.
public struct CleanupRule: Equatable, Sendable, Codable {
    /// Off by default: worktrees are only removed by hand until you turn this on.
    public var enabled = false
    public var idleDays = 14
    public var deleteBranch = true
    public var askBeforeSweep = false
    /// How long work saved from removed worktrees (`refs/heed/archive/…`) is kept before a sweep drops it; 0 keeps it.
    public var keepArchiveDays = 90

    public init(
        enabled: Bool = false, idleDays: Int = 14, deleteBranch: Bool = true, askBeforeSweep: Bool = false,
        keepArchiveDays: Int = 90
    ) {
        self.enabled = enabled
        self.idleDays = idleDays
        self.deleteBranch = deleteBranch
        self.askBeforeSweep = askBeforeSweep
        self.keepArchiveDays = keepArchiveDays
    }
}

public struct ConfigProblem: Equatable, Sendable, CustomStringConvertible {
    public let path: String
    public let message: String
    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }

    public var description: String { path.isEmpty ? message : "\(path): \(message)" }
}

public enum ConfigLoader {
    /// `~/.config/heed/config.toml` (or `$XDG_CONFIG_HOME/heed/config.toml`).
    public static func defaultFile() -> URL {
        let base = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("heed/config.toml")
    }

    /// Parses and decodes. A syntax error returns no config (the caller keeps the last good one); a value that does
    /// not fit is reported and its default kept, so one typo never disables the rest.
    public static func decode(_ source: String) -> (config: HeedConfig?, problems: [ConfigProblem]) {
        let document: TOMLDocument
        do {
            document = try TOMLDocument(source)
        } catch {
            return (nil, [ConfigProblem(path: "", message: error.description)])
        }
        var problems: [ConfigProblem] = []
        var config = HeedConfig.default
        let root = document.root

        func string(_ path: [String]) -> String? {
            guard let value = root.value(at: path) else { return nil }
            guard let text = value.string else {
                problems.append(ConfigProblem(path: path.joined(separator: "."), message: "expected a string"))
                return nil
            }
            return text
        }
        func integer(_ path: [String], range: ClosedRange<Int>) -> Int? {
            guard let value = root.value(at: path) else { return nil }
            guard let number = value.integer, range.contains(number) else {
                problems.append(ConfigProblem(
                    path: path.joined(separator: "."),
                    message: "expected a number from \(range.lowerBound) to \(range.upperBound)"
                ))
                return nil
            }
            return number
        }
        func bool(_ path: [String]) -> Bool? {
            guard let value = root.value(at: path) else { return nil }
            guard let flag = value.bool else {
                problems.append(ConfigProblem(path: path.joined(separator: "."), message: "expected true or false"))
                return nil
            }
            return flag
        }
        func strings(_ path: [String]) -> [String]? {
            guard let value = root.value(at: path) else { return nil }
            guard let items = value.array?.compactMap(\.string), items.count == value.array?.count else {
                problems.append(ConfigProblem(path: path.joined(separator: "."), message: "expected a list of strings"))
                return nil
            }
            return items
        }
        func pairs(_ path: [String]) -> [(String, String)] {
            guard let table = root.value(at: path)?.table else { return [] }
            return table.keys.compactMap { key in
                guard let text = table[key]?.string else {
                    problems.append(ConfigProblem(
                        path: (path + [key]).joined(separator: "."),
                        message: "expected a string"
                    ))
                    return nil
                }
                return (key, text)
            }
        }

        // [worktrees]
        if let root = string(["worktrees", "root"]) { config.work.worktreeRoot = root }
        if let roots = strings(["worktrees", "repo_roots"]) { config.work.repoRoots = roots }
        if let paths = strings(["worktrees", "repo_paths"]) { config.work.repoPaths = paths }
        if let prefix = string(["worktrees", "default_prefix"]) { config.work.prefixes.defaultPrefix = prefix }
        if let flag = bool(["worktrees", "offer_trust"]) { config.work.offerTrust = flag }
        if let flag = bool(["worktrees", "install_per_worktree"]) { config.work.installPerWorktree = flag }
        if let text = string(["worktrees", "after_add"]) {
            if let after = AfterAdd(rawValue: text.lowercased()) {
                config.work.afterAdd = after
            } else {
                problems.append(ConfigProblem(
                    path: "worktrees.after_add", message: "expected setup, start_work or add"
                ))
            }
        }
        if let table = root.value(at: ["worktrees", "prefixes"])?.table {
            var prefixes: [String: [String]] = [:]
            for prefix in table.keys {
                if let words = strings(["worktrees", "prefixes", prefix]) {
                    prefixes[prefix] = words.map { $0.lowercased() }
                }
            }
            config.work.prefixes.prefixes = prefixes
        }
        // [helpers]
        if let name = string(["helpers", "agent"]) {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            config.helpers.agent = trimmed.isEmpty ? nil : trimmed
        }
        if let line = string(["helpers", "command"]) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            config.helpers.command = trimmed.isEmpty ? nil : trimmed
        }
        if let value = root.value(at: ["helpers", "spend_cap"]) {
            let dollars: Double? = switch value {
            case let .float(number): number
            case let .integer(number): Double(number)
            default: nil
            }
            if let dollars, dollars >= 0 {
                config.helpers.spendCap = dollars
            } else {
                problems.append(ConfigProblem(
                    path: "helpers.spend_cap",
                    message: "expected a number of dollars, 0 or more"
                ))
            }
        }
        // [personas]
        for (key, path) in [
            ("built", \SessionPanelSettings.built), ("says_done", \.saysDone), ("before_pr", \.beforePR),
            ("second_repo", \.secondRepo), ("long", \.long),
        ] as [(String, WritableKeyPath<SessionPanelSettings, Bool>)] {
            if let flag = bool(["personas", key]) { config.personas[keyPath: path] = flag }
        }
        if let files = integer(["personas", "built_files"], range: 1 ... 1000) { config.personas.builtFiles = files }
        if let lines = integer(["personas", "built_lines"], range: 1 ... 100_000) { config.personas.builtLines = lines }
        if let seconds = integer(["personas", "hold_seconds"], range: 0 ... SessionPanelSettings.maxHold) {
            config.personas.holdSeconds = seconds
        }
        if let hours = integer(["personas", "long_hours"], range: 1 ... 168) { config.personas.longHours = hours }
        if let text = string(["personas", "offers"]) {
            if let offers = SessionPanelSettings.Offers(rawValue: text) {
                config.personas.offers = offers
            } else {
                problems.append(ConfigProblem(
                    path: "personas.offers",
                    message: "expected \"ask\", \"look\" or \"never\""
                ))
            }
        }
        if let text = string(["personas", "look_model"]) {
            if let tier = LLMTier(rawValue: text) {
                config.personas.lookModel = tier
            } else {
                problems.append(ConfigProblem(
                    path: "personas.look_model",
                    message: "expected \"cheap\", \"standard\" or \"strong\""
                ))
            }
        }
        // [start_work]
        if let flag = bool(["start_work", "smart_guesses"]) { config.startWork.smartGuesses = flag }
        if let flag = bool(["start_work", "size_check"]) { config.startWork.sizeCheck = flag }
        // [sessions]
        if let agent = string(["sessions", "default_agent"]) { config.work.defaultAgent = agent }
        if let policy = string(["sessions", "resume_on_launch"]) {
            if let parsed = ResumePolicy(rawValue: policy) {
                config.work.resumeOnLaunch = parsed
            } else {
                problems.append(ConfigProblem(
                    path: "sessions.resume_on_launch",
                    message: "expected ask, always or never"
                ))
            }
        }
        if let text = string(["sessions", "continue_prompt"]) { config.work.continuePrompt = text }
        if let flag = bool(["sessions", "shell_split"]) { config.work.shellSplit = flag }
        if let flag = bool(["sessions", "name_sessions"]) { config.work.nameSessions = flag }
        if let flag = bool(["sessions", "offer_handover"]) { config.work.offerHandover = flag }
        if let flag = bool(["sessions", "claude_inbox"]) { config.work.channels.claudeInbox = flag }
        if let flag = bool(["sessions", "codex_queue"]) { config.work.channels.codexQueue = flag }
        if let text = string(["sessions", "persist"]) {
            if let persist = PanePersistence(rawValue: text.lowercased()) {
                config.work.persist = persist
            } else {
                problems.append(ConfigProblem(path: "sessions.persist", message: "expected auto, zmx or none"))
            }
        }
        // [cleanup]
        if let flag = bool(["cleanup", "enabled"]) { config.cleanup.enabled = flag }
        if let days = integer(["cleanup", "idle_days"], range: 1 ... 365) { config.cleanup.idleDays = days }
        if let flag = bool(["cleanup", "delete_branch"]) { config.cleanup.deleteBranch = flag }
        if let flag = bool(["cleanup", "ask_before_sweep"]) { config.cleanup.askBeforeSweep = flag }
        if let days = integer(["cleanup", "keep_archive_days"], range: 0 ... 3650) {
            config.cleanup.keepArchiveDays = days
        }
        // [github]
        if let seconds = integer(["github", "poll_seconds"], range: 15 ... 3600) { config.githubPollSeconds = seconds }
        // [pilot], and the same keys under [orgs.<name>] and [repos."org/name"] below
        func green(_ path: [String]) -> AutoFeed? {
            guard let text = string(path) else { return nil }
            guard let mode = AutoFeed.named(text) else {
                problems.append(ConfigProblem(path: path.joined(separator: "."), message: "expected off, ask or auto"))
                return nil
            }
            return mode
        }
        func merge(_ path: [String]) -> MergeMode? {
            guard let text = string(path) else { return nil }
            guard let mode = MergeMode.named(text) else {
                problems.append(ConfigProblem(path: path.joined(separator: "."), message: "expected off, auto or heed"))
                return nil
            }
            return mode
        }
        func mergeMethod(_ path: [String]) -> String? {
            guard let text = string(path)?.lowercased() else { return nil }
            guard ["squash", "merge", "rebase"].contains(text) else {
                problems.append(ConfigProblem(
                    path: path.joined(separator: "."),
                    message: "expected squash, merge or rebase"
                ))
                return nil
            }
            return text
        }
        func pilotOverrides(_ base: [String]) -> PilotOverrides {
            var overrides = PilotOverrides(
                watch: bool(base + ["watch"]), green: green(base + ["green"]),
                maxRounds: integer(base + ["max_rounds"], range: 1 ... 20), merge: merge(base + ["merge"]),
                mergeMethod: mergeMethod(base + ["merge_method"]), updateBranches: bool(base + ["update_branches"]),
                copilotConflicts: bool(base + ["copilot_conflicts"]),
                copilotComments: bool(base + ["copilot_comments"]), reviewers: strings(base + ["reviewers"])
            )
            overrides.quietMinutes = integer(base + ["quiet_minutes"], range: 0 ... 1440)
            overrides.trustedReviewers = strings(base + ["trusted_reviewers"])
            overrides.trustedAuthors = strings(base + ["trusted_authors"])
            overrides.gateChecks = strings(base + ["gate_checks"])
            overrides.holdLabels = strings(base + ["hold_labels"])
            overrides.selfReview = string(base + ["self_review"]).map { $0.trimmingCharacters(in: .whitespaces) }
            if base.first == "repos" { overrides.adminMerge = bool(base + ["admin_merge"]) }
            if let text = string(base + ["merge_now"]) {
                if let value = MergeNowConfirm.named(text) {
                    overrides.mergeNow = value
                } else {
                    problems.append(ConfigProblem(
                        path: (base + ["merge_now"]).joined(separator: "."), message: "expected ask or auto"
                    ))
                }
            }
            if let text = string(base + ["force_merge"]) {
                if let value = ForceMerge.named(text) {
                    overrides.forceMerge = value
                } else {
                    problems.append(ConfigProblem(
                        path: (base + ["force_merge"]).joined(separator: "."), message: "expected off, ask or auto"
                    ))
                }
            }
            if let text = string(base + ["external"]) {
                if let value = AutopilotExternal.Policy.named(text) {
                    overrides.external = value
                } else {
                    problems.append(ConfigProblem(
                        path: (base + ["external"]).joined(separator: "."), message: "expected watch or ask"
                    ))
                }
            }
            for removed in ["send_after_idle", "send_to"] where root.value(at: base + [removed]) != nil {
                problems.append(ConfigProblem(
                    path: (base + [removed]).joined(separator: "."),
                    message: "no longer used: get it green always runs in the background now"
                ))
            }
            overrides.agent = string(base + ["agent"]).flatMap { $0.isEmpty ? nil : $0.lowercased() }
            overrides.model = string(base + ["model"]).flatMap { $0.isEmpty ? nil : $0 }
            overrides.effort = string(base + ["effort"]).flatMap { $0.isEmpty ? nil : $0.lowercased() }
            overrides.mergeAgent = string(base + ["merge_agent"]).flatMap { $0.isEmpty ? nil : $0.lowercased() }
            overrides.mergeModel = string(base + ["merge_model"]).flatMap { $0.isEmpty ? nil : $0 }
            overrides.mergeEffort = string(base + ["merge_effort"]).flatMap { $0.isEmpty ? nil : $0.lowercased() }
            if let text = string(base + ["run_in"]) {
                if let runIn = RunIn.named(text) {
                    overrides.runIn = runIn
                } else {
                    problems.append(ConfigProblem(
                        path: (base + ["run_in"]).joined(separator: "."),
                        message: "expected helper, background or session"
                    ))
                }
            }
            let trimmed = { (key: String) in
                string(base + [key]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            overrides.greenInstructions = trimmed("green_instructions")
            overrides.reviewInstructions = trimmed("review_instructions")
            overrides.startInstructions = trimmed("start_instructions")
            overrides.summaryInstructions = trimmed("summary_instructions")
            overrides.summarySignOff = bool(base + ["summary_sign_off"])
            return overrides
        }
        let pilotDefaults = pilotOverrides(["pilot"])
        if let watch = pilotDefaults.watch { config.pilot.defaults.watch = watch }
        if let mode = pilotDefaults.green { config.pilot.defaults.green = mode }
        if let rounds = pilotDefaults.maxRounds { config.pilot.defaults.maxRounds = rounds }
        if let mode = pilotDefaults.merge { config.pilot.defaults.merge = mode }
        if let method = pilotDefaults.mergeMethod { config.pilot.defaults.mergeMethod = method }
        if let flag = pilotDefaults.updateBranches { config.pilot.defaults.updateBranches = flag }
        if let flag = pilotDefaults.copilotConflicts { config.pilot.defaults.copilotConflicts = flag }
        if let flag = pilotDefaults.copilotComments { config.pilot.defaults.copilotComments = flag }
        if let list = pilotDefaults.reviewers { config.pilot.defaults.reviewers = list }
        if let minutes = pilotDefaults.quietMinutes { config.pilot.defaults.quietMinutes = minutes }
        if let list = pilotDefaults.trustedReviewers { config.pilot.defaults.trustedReviewers = list }
        if let list = pilotDefaults.trustedAuthors { config.pilot.defaults.trustedAuthors = list }
        if let list = pilotDefaults.gateChecks { config.pilot.defaults.gateChecks = list }
        if let list = pilotDefaults.holdLabels { config.pilot.defaults.holdLabels = list }
        if let command = pilotDefaults.selfReview { config.pilot.defaults.selfReview = command.isEmpty ? nil : command }
        config.pilot.defaults.agent = pilotDefaults.agent
        config.pilot.defaults.model = pilotDefaults.model
        config.pilot.defaults.effort = pilotDefaults.effort
        if let runIn = pilotDefaults.runIn { config.pilot.defaults.runIn = runIn }
        config.pilot.defaults.mergeAgent = pilotDefaults.mergeAgent
        config.pilot.defaults.mergeModel = pilotDefaults.mergeModel
        config.pilot.defaults.mergeEffort = pilotDefaults.mergeEffort
        config.pilot.defaults.greenInstructions = pilotDefaults.greenInstructions ?? ""
        config.pilot.defaults.reviewInstructions = pilotDefaults.reviewInstructions ?? ""
        config.pilot.defaults.startInstructions = pilotDefaults.startInstructions ?? ""
        config.pilot.defaults.summaryInstructions = pilotDefaults.summaryInstructions ?? ""
        if let flag = pilotDefaults.summarySignOff { config.pilot.defaults.summarySignOff = flag }
        if let value = pilotDefaults.mergeNow { config.pilot.defaults.mergeNow = value }
        if let value = pilotDefaults.forceMerge { config.pilot.defaults.forceMerge = value }
        if let value = pilotDefaults.external { config.pilot.defaults.external = value }
        if let text = string(["pilot", "run_timeout"]) {
            if case let .seconds(seconds) = PilotDuration.parse(text), seconds >= 60 {
                config.pilot.defaults.runTimeout = seconds
            } else {
                problems.append(ConfigProblem(path: "pilot.run_timeout", message: "expected a duration like 30m or 1h"))
            }
        }
        if bool(["pilot", "admin_merge"]) != nil {
            problems.append(ConfigProblem(
                path: "pilot.admin_merge",
                message: "admin_merge is per repo only: [repos.\"org/name\"] admin_merge = true"
            ))
        }
        if let text = string(["pilot", "merge_schedule"]) {
            if text.lowercased() == "manual" {
                config.pilot.defaults.mergeSchedule = nil
            } else if case let .seconds(seconds) = PilotDuration.parse(text), seconds >= 300 {
                config.pilot.defaults.mergeSchedule = seconds
            } else {
                problems.append(ConfigProblem(
                    path: "pilot.merge_schedule",
                    message: "expected a duration of at least 5m, like 15m or 1h, or manual"
                ))
            }
        }
        if let text = string(["pilot", "pause"]) {
            switch PilotDuration.parse(text) {
            case let .seconds(seconds): config.pilot.defaults.pause = seconds
            case .forever: config.pilot.defaults.pause = nil
            case .off, nil:
                problems.append(ConfigProblem(
                    path: "pilot.pause",
                    message: "expected a duration like 1h, 30m or forever"
                ))
            }
        }
        // [tools]
        if let git = string(["tools", "git"]) { config.tools.git = git }
        if let gh = string(["tools", "gh"]) { config.tools.gh = gh }
        if let zmx = string(["tools", "zmx"]) { config.tools.zmx = zmx }
        if let tailscale = string(["tools", "tailscale"]) { config.tools.tailscale = tailscale }
        if let path = strings(["tools", "path"]) { config.tools.path = path }
        /// `[issues] default`, `[orgs.x] issues` and `[repos."x/y"] issues` chose which issues the Issues view showed;
        /// the view and every-issue-in-a-repo went. A file that still sets one loads as before. `"involved"` (the old
        /// default, written uncommented into every config.toml) is what heed does now, so it passes in silence; any
        /// other value says it no longer does anything.
        func retiredIssues(_ path: [String]) {
            guard let value = root.value(at: path), value.string?.lowercased() != "involved" else { return }
            problems.append(ConfigProblem(
                path: path.joined(separator: "."),
                message: "no longer used: the Issues view is gone"
            ))
        }
        retiredIssues(["issues", "default"])

        // [agents.<name>]: built-ins are overridden field by field; other names are custom agents.
        if let agents = root.value(at: ["agents"])?.table {
            for name in agents.keys {
                guard agents[name]?.table != nil else {
                    problems.append(ConfigProblem(path: "agents.\(name)", message: "expected a table"))
                    continue
                }
                let base = config.work.agents.first { $0.name == name }
                guard let command = string(["agents", name, "command"]) ?? base?.command else {
                    problems.append(ConfigProblem(
                        path: "agents.\(name).command",
                        message: "a custom agent needs a command"
                    ))
                    continue
                }
                var agent = base ?? AgentProfile(name: name, command: command)
                agent.command = command
                if let delivery = string(["agents", name, "prompt"]) {
                    if let parsed = PromptDelivery(rawValue: delivery) {
                        agent.prompt = parsed
                    } else {
                        problems.append(ConfigProblem(
                            path: "agents.\(name).prompt", message: "expected argument, stdin, paste or file"
                        ))
                    }
                }
                if let plan = string(["agents", name, "plan"]) { agent.planArguments = plan.isEmpty ? nil : plan }
                if let flag = string(["agents", name, "model_flag"]) { agent.modelFlag = flag.isEmpty ? nil : flag }
                if let flag = string(["agents", name, "effort_flag"]) { agent.effortFlag = flag.isEmpty ? nil : flag }
                if let model = string(["agents", name, "model"]) {
                    agent.model = model.trimmingCharacters(in: .whitespaces).isEmpty ? nil : model
                }
                if let effort = string(["agents", name, "effort"]) {
                    agent.effort = effort.trimmingCharacters(in: .whitespaces).isEmpty ? nil : effort.lowercased()
                }
                if let resume = string(["agents", name, "resume"]) {
                    agent.resumeArguments = resume.isEmpty ? nil : resume
                }
                for (profile, line) in pairs(["agents", name, "profiles"]) {
                    agent.profiles[profile] = line
                }
                for (state, pattern) in pairs(["agents", name, "patterns"]) {
                    guard AgentState(rawValue: state) != nil else {
                        problems.append(ConfigProblem(path: "agents.\(name).patterns.\(state)", message: "not a state"))
                        continue
                    }
                    guard (try? NSRegularExpression(pattern: pattern)) != nil else {
                        problems.append(ConfigProblem(
                            path: "agents.\(name).patterns.\(state)",
                            message: "not a valid regex"
                        ))
                        continue
                    }
                    agent.patterns[state] = pattern
                }
                let llm = LLMSettings.Agent(
                    enabled: bool(["agents", name, "llm"]), model: string(["agents", name, "llm_model"])
                )
                if llm != LLMSettings.Agent() { config.llm.agents[name] = llm }
                if let index = config.work.agents.firstIndex(where: { $0.name == name }) {
                    config.work.agents[index] = agent
                } else {
                    config.work.agents.append(agent)
                }
            }
        }
        if config.work.agent(config.work.defaultAgent) == nil {
            problems.append(ConfigProblem(
                path: "sessions.default_agent",
                message: "no agent named \(config.work.defaultAgent)"
            ))
            config.work.defaultAgent = HeedConfig.default.work.defaultAgent
        }

        // [orgs.<name>] and [repos."org/name"]
        if let orgs = root.value(at: ["orgs"])?.table {
            for org in orgs.keys {
                if let color = string(["orgs", org, "color"]) { config.orgColors[org] = color }
                retiredIssues(["orgs", org, "issues"])
                if let setup = strings(["orgs", org, "setup"]) { config.work.setup.orgs[org] = setup }
                let pilot = pilotOverrides(["orgs", org])
                if !pilot.isEmpty { config.pilot.orgs[org] = pilot }
                if let tracker = string(["orgs", org, "goals_tracker"]) { config.goals.mirror.trackers[org] = tracker }
                if let flag = bool(["orgs", org, "goals_mirror"]) { config.goals.mirror.mirrors[org] = flag }
                if let questions = strings(["orgs", org, "standup_questions"]) {
                    config.standup.questionsByInstance[MindmapInstance.name(org)] = questions
                }
            }
        }
        // [hosts.<name>]: ssh, tailscale, transport, user, repo_roots, worktree_root, color.
        if let hosts = root.value(at: ["hosts"])?.table {
            let colors = ["teal", "periwinkle", "pink", "sky"]
            for name in hosts.keys.sorted() {
                var host = HostConfig(name: name, ssh: string(["hosts", name, "ssh"]))
                if let roots = strings(["hosts", name, "repo_roots"]) {
                    host.repoRoots = roots
                    host.explicitRepoRoots = true
                }
                if let root = string(["hosts", name, "worktree_root"]) {
                    host.worktreeRoot = root
                    host.explicitWorktreeRoot = true
                }
                if let machine = string(["hosts", name, "tailscale"]) {
                    if machine.isEmpty || machine.contains(where: \.isWhitespace) {
                        problems.append(ConfigProblem(
                            path: "hosts.\(name).tailscale",
                            message: "expected a machine name on your tailnet, like \"devbox\""
                        ))
                    } else {
                        host.tailscale = machine
                    }
                }
                if let transport = string(["hosts", name, "transport"]) {
                    if let parsed = HostTransport(rawValue: transport) {
                        host.transport = parsed
                    } else {
                        problems.append(ConfigProblem(
                            path: "hosts.\(name).transport",
                            message: "expected ssh or tailscale"
                        ))
                    }
                }
                if host.transport == .ssh, host.tailscale != nil {
                    problems.append(ConfigProblem(
                        path: "hosts.\(name).transport",
                        message: "transport = \"ssh\" ignores tailscale = \"\(host.tailscale ?? "")\""
                    ))
                }
                if let user = string(["hosts", name, "user"]), !user.isEmpty { host.user = user }
                if let color = string(["hosts", name, "color"]) {
                    if colors.contains(color) {
                        host.color = color
                    } else {
                        problems.append(ConfigProblem(
                            path: "hosts.\(name).color",
                            message: "expected one of \(colors.joined(separator: ", ")) (amber and green mean states)"
                        ))
                    }
                }
                config.hosts[name] = host
            }
        }
        // [connect] and [peers.<name>]: not in the shipped template or Settings yet (Connect is experimental).
        ConnectSettings.decode(root, into: &config, problems: &problems)
        if let repos = root.value(at: ["repos"])?.table {
            for slug in repos.keys {
                let repo = HeedConfig.RepoConfig(
                    color: string(["repos", slug, "color"]), tasks: pairs(["repos", slug, "tasks"])
                )
                config.repos[slug] = repo
                if let setup = strings(["repos", slug, "setup"]) { config.work.setup.repos[slug] = setup }
                retiredIssues(["repos", slug, "issues"])
                let pilot = pilotOverrides(["repos", slug])
                if !pilot.isEmpty { config.pilot.repos[slug] = pilot }
                if let tracker = string(["repos", slug, "goals_tracker"]) {
                    config.goals.mirror.trackers[slug] = tracker
                }
                if let flag = bool(["repos", slug, "goals_mirror"]) { config.goals.mirror.mirrors[slug] = flag }
                if !repo.tasks
                    .isEmpty { config.work.tasks[slug] = repo.tasks.map { TaskSpec(name: $0.0, command: $0.1) } }
            }
        }
        // Launches read it from the work settings; the rule itself is [pilot]'s, with its org and repo levels.
        config.work.signOff = config.pilot.signOffRule

        // [keys]
        if let escape = string(["keys", "insert_escape"]) { config.insertEscape = escape }
        if let shortcut = string(["keys", "global_start_work"]) { config.globalStartWork = shortcut }
        if let shortcut = string(["keys", "global_activate"]) { config.globalActivate = shortcut }
        // [ui]
        if let flag = bool(["ui", "menu_bar"]) { config.showMenuBarItem = flag }
        if let flag = bool(["ui", "dock_state"]) { config.showDockState = flag }
        if let flag = bool(["ui", "dark_terminal"]) { config.darkTerminal = flag }
        if let text = string(["ui", "appearance"]) {
            if let appearance = Appearance(rawValue: text.lowercased()) {
                config.appearance = appearance
            } else {
                problems.append(ConfigProblem(path: "ui.appearance", message: "expected system, light or dark"))
            }
        }
        // `[ui] light_style` is gone (the classic light theme was removed): whatever it holds, the one light theme
        // draws, so an old config keeps loading without a problem.
        if let text = string(["ui", "frosted_tint"]) {
            if let tint = FrostedTint(rawValue: text.lowercased()) {
                config.frostedTint = tint
            } else {
                problems.append(ConfigProblem(path: "ui.frosted_tint", message: "expected auto, light, dark or solid"))
            }
        }
        // [zen]
        if let text = string(["zen", "appearance"]) {
            if let appearance = ZenAppearance(rawValue: text.lowercased()) {
                config.zenAppearance = appearance
            } else {
                problems.append(ConfigProblem(path: "zen.appearance", message: "expected auto, dark or light"))
            }
        }
        // [notifications]
        if let flag = bool(["notifications", "enabled"]) { config.notifications.enabled = flag }
        if let flag = bool(["notifications", "asking"]) { config.notifications.asking = flag }
        if let flag = bool(["notifications", "blocked"]) { config.notifications.blocked = flag }
        if let seconds = integer(["notifications", "grace_seconds"], range: 0 ... 3600) {
            config.notifications.graceSeconds = seconds
        }
        if let minutes = integer(["notifications", "reminder_minutes"], range: 0 ... 1440) {
            config.notifications.reminderMinutes = minutes
        }
        // [approvals]
        if let seconds = integer(["approvals", "wait_seconds"], range: 0 ... PermissionHook.maxWait) {
            config.approvals.waitSeconds = seconds
        }
        // [attention]
        if let text = string(["attention", "quiet"]) {
            if text.isEmpty {
                config.attention.quiet = nil
            } else if let quiet = QuietHours(parsing: text) {
                config.attention.quiet = quiet
            } else {
                problems.append(ConfigProblem(
                    path: "attention.quiet",
                    message: "expected \"HH:MM-HH:MM\" (24-hour, like \"22:00-07:00\"), or \"\""
                ))
            }
        }
        if let value = root.value(at: ["attention", "max_age_days"]) {
            if let days = value.integer, days >= 0 {
                config.attention.maxAgeDays = min(days, AttentionAge.maxDays)
            } else {
                problems.append(ConfigProblem(
                    path: "attention.max_age_days", message: "expected a number of days, 0 or more (0: no cap)"
                ))
            }
        }
        // [browse]
        if let value = root.value(at: ["browse", "max_age_days"]) {
            if let days = value.integer, days >= 0 {
                config.browse.maxAgeDays = min(days, AttentionAge.maxDays)
            } else {
                problems.append(ConfigProblem(
                    path: "browse.max_age_days", message: "expected a number of days, 0 or more (0: no cap)"
                ))
            }
        }
        if let value = root.value(at: ["browse", "many_repos"]) {
            if let count = value.integer, count >= 0 {
                config.browse.manyRepos = count
            } else {
                problems.append(ConfigProblem(
                    path: "browse.many_repos", message: "expected a number of repos, 0 or more (0: never ask)"
                ))
            }
        }
        if let text = string(["browse", "reads"]) {
            if let mode = AttentionSummaryMode(rawValue: text) {
                config.browse.reads = mode
            } else {
                problems.append(ConfigProblem(path: "browse.reads", message: "expected \"ahead\", \"open\" or \"off\""))
            }
        }
        if let value = root.value(at: ["browse", "read_ahead"]) {
            if let count = value.integer, (0 ... 200).contains(count) {
                config.browse.readAhead = count
            } else {
                problems.append(ConfigProblem(
                    path: "browse.read_ahead", message: "expected a number of rows, 0 to 200 (0: none read ahead)"
                ))
            }
        }
        if let value = root.value(at: ["browse", "max_runs"]) {
            if let count = value.integer, (0 ... 20).contains(count) {
                config.browse.maxRuns = count
            } else {
                problems.append(ConfigProblem(
                    path: "browse.max_runs", message: "expected a number of runs, 0 to 20 (0: no limit)"
                ))
            }
        }
        if let text = string(["browse", "runs"]) {
            if let runs = BrowseSettings.Runs(rawValue: text) {
                config.browse.runs = runs
            } else {
                problems.append(ConfigProblem(path: "browse.runs", message: "expected \"chat\" or \"full\""))
            }
        }
        if let text = string(["browse", "sandbox"]) {
            if let setting = BrowseSandbox.Setting(text) {
                config.browse.sandbox = setting
            } else {
                problems.append(ConfigProblem(
                    path: "browse.sandbox", message: "expected \"on\", \"chat-and-external\" or \"off\""
                ))
            }
        }
        if let flag = bool(["browse", "auto_refresh"]) { config.browse.autoRefresh = flag }
        if let seconds = integer(["browse", "refresh_after"], range: 5 ... 3600) { config.browse.refreshAfter = seconds
        }
        if let text = string(["browse", "agent"]) {
            config.browse.agent = text.isEmpty ? nil : text
        }
        // [summary]
        if let hours = integer(["summary", "away_hours"], range: 0 ... 720) { config.summaryAwayHours = hours }
        if let names = strings(["summary", "when"]) {
            let triggers = names.compactMap { LedgerTrigger(rawValue: $0) }.filter(LedgerTrigger.configurable.contains)
            if triggers.count == names.count {
                config.ledger.when = Set(triggers)
            } else {
                problems.append(ConfigProblem(
                    path: "summary.when",
                    message: "expected some of " + LedgerTrigger.configurable.map { "\"\($0.rawValue)\"" }
                        .joined(separator: ", ")
                ))
            }
        }
        if let hours = integer(["summary", "idle_hours"], range: 0 ... 720) { config.ledger.idleHours = hours }
        if let names = strings(["summary", "include"]) {
            let parts = names.compactMap(LedgerPart.init(rawValue:))
            if parts.count == names.count {
                config.ledger.include = Set(parts)
            } else {
                problems.append(ConfigProblem(
                    path: "summary.include",
                    message: "expected some of " + LedgerPart.allCases.map { "\"\($0.rawValue)\"" }
                        .joined(separator: ", ")
                ))
            }
        }
        for field in SummaryField.allCases {
            if let text = string(["summary", "prompts", field.rawValue]) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                config.ledger.prompts[field] = trimmed.isEmpty ? nil : trimmed
            }
        }
        // [updates]
        if let flag = bool(["updates", "check"]) { config.updates.check = flag }
        if let text = string(["updates", "install"]) {
            if let install = UpdateSettings.Install(rawValue: text.lowercased()) {
                config.updates.install = install
            } else {
                problems.append(ConfigProblem(path: "updates.install", message: "expected ask or auto"))
            }
        }
        // [panes]
        if let flag = bool(["panes", "auto_tab"]) { config.panes.autoTab = flag }
        if let columns = integer(["panes", "min_columns"], range: PanePresentation.columnBounds) {
            config.panes.minColumns = columns
        }
        if let rows = integer(["panes", "min_rows"], range: PanePresentation.rowBounds) {
            config.panes.minRows = rows
        }
        // [nudges]
        if let flag = bool(["nudges", "whats_new"]) { config.nudges.whatsNew = flag }
        if let text = string(["nudges", "gaps"]) {
            if let cadence = NudgeSettings.Cadence(rawValue: text.lowercased()) {
                config.nudges.gaps = cadence
            } else {
                problems.append(ConfigProblem(path: "nudges.gaps", message: "expected \"3d\", \"weekly\" or \"off\""))
            }
        }
        // [log]
        if let days = integer(["log", "shell_days"], range: 1 ... 365) { config.log.shellDays = days }
        if let days = integer(["log", "github_read_days"], range: 1 ... 365) { config.log.githubReadDays = days }
        if let days = integer(["log", "github_write_days"], range: 1 ... 365) { config.log.githubWriteDays = days }
        if let days = integer(["log", "llm_days"], range: 1 ... 365) { config.log.llmDays = days }
        if let days = integer(["log", "decide_days"], range: 1 ... 365) { config.log.decideDays = days }
        if let rows = integer(["log", "max_rows"], range: 1000 ... 1_000_000) { config.log.maxRows = rows }
        // [telemetry]
        if let flag = bool(["telemetry", "enabled"]) { config.telemetry.enabled = flag }
        if let port = integer(["telemetry", "port"], range: 1024 ... 65535) { config.telemetry.port = port }
        if let days = integer(["telemetry", "days"], range: 1 ... 90) { config.telemetry.days = days }
        if let rows = integer(["telemetry", "max_rows"], range: 1000 ... 2_000_000) { config.telemetry.maxRows = rows }
        if let flag = bool(["telemetry", "tool_details"]) { config.telemetry.toolDetails = flag }
        if let flag = bool(["telemetry", "prompts"]) { config.telemetry.prompts = flag }
        if let flag = bool(["telemetry", "proxy"]) { config.telemetry.proxy = flag }
        // [llm]
        if let flag = bool(["llm", "enabled"]) { config.llm.enabled = flag }
        if let seconds = integer(["llm", "timeout_seconds"], range: 10 ... 900) { config.llm.timeoutSeconds = seconds }
        if let count = integer(["llm", "concurrency"], range: 1 ... 8) { config.llm.concurrency = count }
        if let minutes = integer(["llm", "backoff_minutes"], range: 0 ... 1440) { config.llm.backoffMinutes = minutes }
        if let count = integer(["llm", "daily_calls"], range: 0 ... 100_000) { config.llm.dailyCalls = count }
        if let value = root.value(at: ["llm", "daily_dollars"]) {
            let dollars: Double? = switch value {
            case let .float(number): number
            case let .integer(number): Double(number)
            default: nil
            }
            if let dollars, dollars >= 0 {
                config.llm.dailyDollars = dollars
            } else {
                problems.append(ConfigProblem(
                    path: "llm.daily_dollars",
                    message: "expected a number of dollars, 0 or more"
                ))
            }
        }
        if let name = string(["llm", "agent"]) {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            config.llm.agent = trimmed.isEmpty ? nil : trimmed
        }
        if let flag = bool(["llm", "setup_reminder"]) { config.llm.setupReminder = flag }
        // [decisions]
        if let text = string(["decisions", "decider"]), !text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let choice = DecisionSettings.Choice(rawValue: text.trimmingCharacters(in: .whitespaces).lowercased()) {
                config.decisions.decider = choice
            } else {
                problems.append(ConfigProblem(
                    path: "decisions.decider",
                    message: "expected local, hunch, model or off"
                ))
            }
        }
        // [hunch]
        if let name = string(["hunch", "checkpoint"]) {
            let trimmed = name.trimmingCharacters(in: .whitespaces).lowercased()
            if trimmed.isEmpty {
                config.hunch.checkpoint = nil
            } else if HunchCatalogue.details.contains(where: { $0.id == trimmed }) {
                config.hunch.checkpoint = trimmed
            } else {
                let names = HunchCatalogue.details.map(\.id).joined(separator: " or ")
                problems.append(ConfigProblem(path: "hunch.checkpoint", message: "expected \(names)"))
            }
        }
        if let flag = bool(["hunch", "learn"]) { config.hunch.learn = flag }
        // [mindmap]
        if let flag = bool(["mindmap", "enabled"]) { config.mindmap.enabled = flag }
        if let flag = bool(["mindmap", "shadow"]) { config.mindmap.shadow = flag }
        // [standup]
        if let flag = bool(["standup", "enabled"]) { config.standup.enabled = flag }
        if let names = strings(["standup", "days"]) {
            let days = names.compactMap { StandupSettings.dayNames.firstIndex(of: $0.lowercased()).map { $0 + 1 } }
            if days.count == names.count, !days.isEmpty {
                config.standup.days = days
            } else {
                problems.append(ConfigProblem(path: "standup.days", message: "expected days like \"mon\", \"wed\""))
            }
        }
        if let text = string(["standup", "at"]) {
            if let minutes = StandupSettings.minutes(text) {
                config.standup.at = minutes
            } else {
                problems.append(ConfigProblem(path: "standup.at", message: "expected a time like \"08:40\""))
            }
        }
        if let days = integer(["standup", "range_days"], range: 1 ... 31) { config.standup.rangeDays = days }
        if let questions = strings(["standup", "personal_questions"]) {
            config.standup.questionsByInstance[MindmapInstance.personal] = questions
        }
        if let questions = strings(["standup", "questions"]) {
            config.standup.questions = questions.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        // [memory]
        if let name = string(["memory", "brief"]) {
            if let brief = MemorySettings.Brief(rawValue: name) {
                config.memory.brief = brief
            } else {
                problems.append(ConfigProblem(path: "memory.brief", message: "expected node_and_goal or off"))
            }
        }
        // [notes]
        if let flag = bool(["notes", "auto_add"]) { config.notes.autoAdd = flag }
        if let count = integer(["notes", "after_sessions"], range: NotesSettings.sessionRange) {
            config.notes.afterSessions = count
        }
        // [recall]
        if let flag = bool(["recall", "brief"]) { config.recall.brief = flag }
        if let flag = bool(["recall", "mcp"]) { config.recall.mcp = flag }
        if let flag = bool(["recall", "cross_org"]) { config.recall.crossOrg = flag }
        if let flag = bool(["recall", "undoes"]) { config.recall.undoes = flag }
        // [local]
        if let flag = bool(["local", "record_screens"]) { config.local.recordScreens = flag }
        if let days = integer(["local", "keep_days"], range: 1 ... 365) { config.local.keepDays = days }
        // [goals]
        if let flag = bool(["goals", "tell_agents"]) { config.goals.tellAgents = flag }
        if let flag = bool(["goals", "attach"]) { config.goals.attach.enabled = flag }
        if let flag = bool(["goals", "attach_model"]) { config.goals.attach.model = flag }
        for (key, path) in [("attach_auto", \AttachSettings.auto), ("attach_ask", \AttachSettings.ask)] {
            guard let value = root.value(at: ["goals", key]) else { continue }
            let number: Double? = switch value {
            case let .float(number): number
            case let .integer(number): Double(number)
            default: nil
            }
            if let number, (0 ... 1).contains(number) {
                config.goals.attach[keyPath: path] = number
            } else {
                problems.append(ConfigProblem(path: "goals.\(key)", message: "expected a number from 0 to 1"))
            }
        }
        if config.goals.attach.ask > config.goals.attach.auto {
            problems.append(ConfigProblem(
                path: "goals.attach_ask", message: "is above attach_auto: heed would attach before it asks"
            ))
            config.goals.attach.ask = config.goals.attach.auto
        }
        if let count = integer(["goals", "reviewer_runs_per_day"], range: 0 ... 100) {
            config.goals.reviewerRunsPerDay = count
        }
        if let model = string(["goals", "lead_model"]), !model.isEmpty { config.goals.lead.model = model }
        if let model = string(["goals", "lead_model_complex"]),
           !model.isEmpty { config.goals.lead.complexModel = model }
        if let value = root.value(at: ["goals", "lead_cap"]) {
            let number: Double? = switch value {
            case let .float(number): number
            case let .integer(number): Double(number)
            default: nil
            }
            if let number, (0 ... 1000).contains(number) {
                config.goals.lead.cap = number
            } else {
                problems.append(ConfigProblem(path: "goals.lead_cap", message: "expected dollars from 0 to 1000"))
            }
        }
        if let count = integer(["goals", "spawn_concurrent"], range: 0 ... 20) { config.goals.spawnConcurrent = count }
        if let count = integer(["goals", "spawn_per_day"], range: 0 ... 100) { config.goals.spawnPerDay = count }
        if let seconds = integer(["goals", "handoff_timeout"], range: 0 ... 3600) {
            config.goals.handoffTimeout = seconds
        }
        if let flag = bool(["goals", "auto_review"]) { config.goals.autoReview = flag }
        if let name = string(["goals", "reviewer_agent"]) { config.goals.reviewerAgent = name }
        if let tracker = string(["goals", "tracker"]) { config.goals.mirror.tracker = tracker }
        if let flag = bool(["goals", "mirror"]) { config.goals.mirror.on = flag }
        if let label = string(["goals", "mirror_label"]) { config.goals.mirror.label = label }
        for (row, text) in pairs(["goals", "bars"]) {
            guard GoalBarTable.rowNames.contains(row) else {
                problems.append(ConfigProblem(
                    path: "goals.bars.\(row)",
                    message: "expected one of " + GoalBarTable.rowNames.joined(separator: ", ")
                ))
                continue
            }
            if let bars = GoalBarTable.parse(text) {
                config.goals.bars.rows[row] = bars
            } else {
                problems.append(ConfigProblem(
                    path: "goals.bars.\(row)",
                    message: "expected \"<lens> <0-10>, ...\" with lenses "
                        + GoalLens.allCases.map(\.rawValue).joined(separator: ", ")
                ))
            }
        }
        for (name, text) in pairs(["goals", "reviewers"]) {
            guard let kind = ReviewerKind(rawValue: name), let tier = ModelTier(rawValue: text.lowercased()) else {
                problems.append(ConfigProblem(
                    path: "goals.reviewers.\(name)",
                    message: "expected a reviewer kind (" + ReviewerKind.allCases.map(\.rawValue)
                        .joined(separator: ", ") + ") = \"best\" or \"cheap\""
                ))
                continue
            }
            // The kind's own default is no setting: config.toml written out with the defaults means the defaults.
            config.goals.reviewerTiers[kind] = tier == kind.defaultTier ? nil : tier
        }
        // [usage]
        if let flag = bool(["usage", "show_cost"]) { config.usage.showCost = flag }
        for (prefix, text) in pairs(["usage", "prices"]) {
            if let price = UsagePrices.Price(parsing: text) {
                config.usage.prices.byPrefix[prefix] = price
            } else {
                problems.append(ConfigProblem(
                    path: "usage.prices.\(prefix)",
                    message: "expected \"input / output\" or \"input / output / cache read / cache write\", USD per million tokens"
                ))
            }
        }

        if let keys = root.value(at: ["keys"])?.table {
            for name in keys.keys where !["insert_escape", "global_start_work", "global_activate"].contains(name) {
                let entries = pairs(["keys", name])
                if let mode = Mode(rawValue: name) {
                    config.keys[mode] = entries
                } else if DefaultKeys.scoped[name] != nil || name == "prs" {
                    config.scopedKeys[name] = entries
                } else if name == "attention" {
                    // Attention is gone; a file that still binds keys for it loads, and they do nothing.
                } else if ["inbox", "issues"].contains(name) {
                    problems.append(ConfigProblem(
                        path: "keys.\(name)",
                        message: "no longer used: the \(name == "inbox" ? "Inbox" : "Issues") view is gone"
                    ))
                } else {
                    problems.append(ConfigProblem(path: "keys.\(name)", message: "not a mode or a view"))
                }
            }
        }
        return (config, problems)
    }

    /// The commented config written on first launch. Every key is shown with its default.
    public static let defaultSource = """
    # Heed configuration. Saved changes apply right away; mistakes are reported in the status bar and the last good
    # config stays in use. Settings (⌘, or the cog) edits this file too, except key bindings, which live only here.

    [worktrees]
    # Worktrees are created at <root>/<repo>/<name>.
    root = "~/code/wt"
    # Directories scanned (two levels deep) for repositories.
    repo_roots = ["~/Projects", "~/code"]
    # Repos outside the roots, added when you import one of their worktrees by path (I in Sessions, :import <path>).
    repo_paths = []
    # Branches get a prefix picked by the prompt's first word ("Fix broken anchors" → fix/broken-anchors), else this.
    # "" means no prefix. The worktree folder uses - for /.
    default_prefix = "feature"
    # Trust a repo for its agents (once per repo, in its main checkout): for Claude Code, so it does not ask in every new
    # worktree, and for mise when the repo's config sets [env] or hooks. Add repo asks first; a repo that arrives another
    # way asks in the getting-ready card of its first session. Local repos only.
    offer_trust = true
    # Install a new worktree's packages (pnpm install, dotnet restore, from its lockfile) before its agent starts, as the
    # getting-ready card's last step. Tools (mise install) run once per repo, in the main checkout. A repo's own setup
    # list always runs.
    install_per_worktree = true
    # After Add or clone (a on the Worktrees tab) adds or clones a repo: open Repo setup for it (get it merged, get it green),
    # open Start work in it, or nothing more. The dialog's "then" starts on this.
    after_add = "setup"                # setup | start_work | add

    [worktrees.prefixes]
    fix = ["fix", "bug", "broken", "crash", "repair", "resolve"]
    bump = ["bump", "upgrade", "update"]
    chore = ["chore", "cleanup", "tidy", "remove", "rename"]
    refactor = ["refactor", "restructure", "simplify"]
    docs = ["docs", "doc", "document", "readme"]
    test = ["test", "tests", "cover"]
    perf = ["perf", "speed", "optimize", "faster"]
    feature = ["add", "implement", "support", "create", "introduce", "build", "feature"]
    plan = ["plan", "spike", "investigate", "explore", "research"]

    [start_work]
    # Where the Mac has Apple's on-device model (Apple Intelligence, macOS 26): it suggests the repo when the prompt
    # names none, the branch name's words, and the prefix when the first word picks none. On this Mac only, never sent
    # anywhere; your own picks and typing always win. Elsewhere, or false: the rules above alone.
    smart_guesses = true
    # Size a longer prompt as you type (a decision first, then one cheap model call when it looks big): a task bigger
    # than one session offers a goal, a session or a chat. Small tasks never see it. Uses [decisions] and [llm].
    size_check = true

    [sessions]
    default_agent = "claude"
    # On launch: ask which sessions to resume, resume them all, or none.
    resume_on_launch = "ask"           # ask | always | never
    # Typed into a resumed session that was mid-turn, once the agent is idle. "" turns it off.
    continue_prompt = "Continue where you left off."
    # Open a shell split beside the agent in new sessions (Start work can still toggle it per session).
    shell_split = false
    # Heed names each session from what it is doing: after its agent's first turn and when it opens a PR, on Apple's
    # on-device model where the Mac has it, else a model call. A title you give it (session.rename) stays.
    name_sessions = true
    # When a session's agent runs out of its usage limit or credit, a strip over it offers to hand the work to another
    # agent (session.handover, gE): a new session in the same worktree, started on a brief of what is done. It only
    # offers; nothing starts without you.
    offer_handover = true
    # What heed sends an agent (feedback, notes, the continue prompt, heed send) goes to a Claude session through its
    # cross-session inbox instead of being typed into its pane: it queues there while the agent works, and can never
    # approve a prompt. A session without one, or that refuses it, gets it typed as before.
    claude_inbox = true
    # The same for codex sessions, with `codex queue` (experimental: off until you turn it on).
    codex_queue = false
    # Keep every pane's terminal alive in a zmx session, so agents keep running when heed quits, restarts or updates,
    # and come back as they were: auto (zmx when it is installed and works; Settings > General shows its check),
    # zmx, or none (panes end with heed).
    persist = "auto"

    [cleanup]
    # Automatic cleanup, off by default. When on, worktrees with no activity (agent output, keystrokes, commits, PR
    # events) for idle_days are removed, wherever they live. Dirty or unpushed work is never removed, nor a pinned
    # session's.
    enabled = false
    idle_days = 14
    delete_branch = true               # the local branch; the remote is left alone
    ask_before_sweep = false           # true: cleanup runs only when you press Clean up worktrees (gC)
    # Removing a worktree saves its commits (and uncommitted changes) as refs/heed/archive/<branch> first, so R in
    # History can bring it back. Cleanup drops those older than this many days; 0 keeps them.
    keep_archive_days = 90

    [helpers]
    # Helpers are agents heed starts on your behalf over ACP (the Agent Client Protocol), each in a worktree of its own,
    # drawn in heed as they work: get it green, a conflict, a review of someone else's PR. Which agent they run:
    # claude, codex, opencode or gemini; empty: your default agent when heed knows an ACP way to it, else claude.
    # Claude and Codex need an adapter: npm install -g @agentclientprotocol/claude-agent-acp (or codex-acp).
    agent = ""
    # The adapter's command line, instead of the one heed knows (e.g. "npx -y @agentclientprotocol/claude-agent-acp").
    command = ""
    # Dollars one helper may spend before heed stops it, from what its agent reports; 0: no cap. An agent that reports
    # no cost is stopped by [pilot] run_timeout only.
    spend_cap = 0.5

    [personas]
    # Personas in sessions: quiet by default. Nothing while the agent works; heed offers a look by the personas whose
    # scope covers the session's repo (and that join sessions, Settings › Personas) only when one of these happens,
    # once each. They read the agent's plan or last message and the diff; they never type into the session.
    # A lot got built: this many files, or lines, changed since the last look.
    built = true
    built_files = 10
    built_lines = 300
    # The agent says it's done ("done", "ready for review") at its turn's end.
    says_done = true
    # Before a PR opens: the agent's gh pr create is held (through its permission hook) for up to hold_seconds while
    # the panel looks; with a concern you choose: let it open, send the concern first, or hold the PR. Then it goes
    # on as it would have. At most 180.
    before_pr = true
    hold_seconds = 120
    # The session starts changing another repo.
    second_repo = false
    # Hours of work since the panel last looked.
    long = false
    long_hours = 4
    # At a milestone: "ask" (a line at the session's foot), "look" (without asking) or "never".
    offers = "ask"
    # The model that reads the work, for a look and for a chat with one persona: "cheap" (what heed's short model calls use:
    # haiku for claude), "standard" (the next step up: sonnet for claude, the agent's own default for the others) or
    # "strong" (claude's opus; the others' own default). strong also lets the personas read the code around the diff:
    # it runs your default agent (claude or codex) headless and read-only in the session's worktree, as the goal wizard's
    # plan does, instead of a call with tools off. Dearer and slower; the verdict shows the model and the cost.
    look_model = "standard"

    [github]
    # How often the view on screen refreshes from GitHub; the others refresh five times less often.
    poll_seconds = 60

    [pilot]
    # Follow the PRs your sessions track: their review threads and failing checks, shown in Autopilot (gw).
    # Read-only, so on; turn it off for an org or a repo under [orgs.<name>] or [repos."org/name"] (watch = false).
    watch = true
    # What happens to what a watched PR collects: off (shown only), ask (you queue it) or auto (sent to the agent
    # once it is idle). Also per org and per repo.
    green = "ask"
    # Prompts sent without a new approval before get it green stops.
    max_rounds = 3
    # Where each round of get it green (or get it merged) goes: helper (an agent heed starts over ACP in its own worktree,
    # heed/get-it-green/<branch>, drawn and steered in heed; it pushes and replies only once you approve, see
    # [helpers]), background (an agent in its own tab, worktree and branch, all removed when it is done) or session (the
    # session's own agent, once it is idle and you have not typed in it for five minutes). Also per org and per repo.
    run_in = "helper"
    # Which agent, model and reasoning effort background runs use; empty: the session's agent and that agent's
    # defaults. Also per org and per repo.
    agent = ""
    model = ""
    effort = ""
    # Merge conflicts with the base are usually simple: background runs for them can use a cheaper agent and model.
    # Empty: agent, model and effort above. Also per org and per repo.
    merge_agent = ""
    merge_model = ""
    merge_effort = ""
    # A run still working after this long is stopped.
    run_timeout = "30m"
    # How long zp pauses a PR: 30m, 1h, 4h, 1d, or forever.
    pause = "1h"
    # Get it merged: off; auto (heed turns on GitHub's auto-merge for a PR, and GitHub merges it once its own
    # requirements are met); or heed (heed merges it itself once the rules below hold). Per org and per repo too, and M
    # cycles one PR. Either way only yours, and PRs from a branch of the repo itself (not a fork) opened by someone who
    # can write to it (the owner, a collaborator, or an org member gh says has write access) or by one of trusted_authors.
    merge = "off"
    trusted_authors = []      # e.g. ["dependabot[bot]", "renovate[bot]"]
    # squash, merge or rebase; unset takes the first the repo allows, in that order.
    # merge_method = "squash"
    # How often a repo's merge queue runs (15m, 1h, ...), or manual (only :merge.run).
    merge_schedule = "1h"
    # Bring the queue's PRs that fell behind their base up to date on each run.
    update_branches = true
    # Hand work on a watched PR to GitHub's Copilot coding agent instead of your session's agent, sparing its tokens:
    # merge conflicts, review comments, or both (one comment on the PR asks for both). Only where Copilot can work in
    # the repo; elsewhere, and with these off, your agent gets them. Per org and per repo too.
    copilot_conflicts = false
    copilot_comments = false
    # Who heed asks to review a PR once it is open and not a draft, once per PR: logins, "org/team", or "copilot".
    reviewers = []
    # merge = "heed" merges a PR when it is green, reviewed after its last push (an approval from someone who can write
    # to the repo, or a trusted reviewer's), quiet for quiet_minutes, its gate_checks passed, without a hold label,
    # and, with self_review set, approved by that command. Each per org and per repo too.
    quiet_minutes = 5
    # Reviewers (usually AI) whose review counts: an approval, a comment review with none of its threads open, or no
    # review at all once its review check (named in gate_checks) passed on the head commit. "name[bot]" is only a bot.
    trusted_reviewers = []    # e.g. ["copilot-pull-request-reviewer"]
    # Checks by name, each from the app that reported it on the base branch (github-actions when none did), or named
    # as "app:name", e.g. "github-actions:test". A check of the same name from another app does not count.
    gate_checks = []
    hold_labels = ["hold", "do-not-merge", "wip"]
    # A command that reads the prompt and the PR's diff on stdin and answers APPROVE, or REQUEST_CHANGES: <why>. It runs
    # with its tools off: claude or pi, after env, NAME=value or npx @anthropic-ai/claude-code. Anything else holds the PR.
    # self_review = "claude -p"
    # [repos."org/name"] admin_merge = true retries a refused merge with --admin, bypassing branch protection. Repo only,
    # and only heed's own merges (merge = "heed"); merging now by hand follows force_merge below.
    # Merging a PR now by hand (zM, or merge now on a PR that is ready to merge): ask shows the PR, the method and
    # anything not met first; auto merges at once. Per org and per repo too.
    merge_now = "ask"
    # Merging now past what GitHub enforces (a required review, a required check), with --admin: offered only when you
    # are an admin of the repo. off never offers it; ask lists exactly what is bypassed first; auto does not ask. Per
    # org and per repo too.
    force_merge = "ask"
    # What Autopilot does on a PR from an external contributor (someone who cannot write to the repo, or a fork; the
    # rule Browse marks as external): watch only reports on it and starts nothing, not even when you press the button
    # (get it green's runs and helpers would work in a worktree of their branch and push to it); ask acts on it only
    # when you press the button, after a question that names what runs. Either way heed runs none of its installs or
    # setup for it, and merges it only by hand (zM). Per org and per repo too.
    external = "watch"
    # Extra instructions heed adds to its prompts, per org and per repo too (a repo's "" clears its org's): after get it
    # green's feedback items, to the self-review's criteria, after the issue text Start work begins from, and to what
    # heed asks its model calls ([llm]) for in a summary. They add to what heed sends, and the agent still reads the
    # repo's own AGENTS.md or CLAUDE.md.
    # green_instructions = "Resolve the review threads your changes addressed, and any that no longer apply."
    # review_instructions = ""
    # start_instructions = ""
    # summary_instructions = ""
    # Ask agents (claude, codex) to end their final message with a "heed-summary: ..." line, which then is the ledger's
    # summary (History, L). Off by default; per org and per repo too.
    summary_sign_off = false

    [ui]
    # A menu bar item: an owl that shows how many sessions need you, with those sessions, Start work and Open Heed.
    menu_bar = true
    # The Dock icon shows the same: a badge in the state's colour (blocked, else asking) with the count.
    dock_state = true

    [zen]
    # The field Zen (zQ) draws on: auto follows the window (pure black in dark, pure white in light); dark and light force
    # one whatever the window is, with its ink, lines and terminal colours.
    appearance = "auto"             # auto | dark | light

    [notifications]
    # A macOS notification when a session starts needing you (its agent, a helper tab, or a PR the pilot cannot send
    # feedback for), unless Heed is in front showing that session. Several within a few seconds come as one. Open brings
    # Heed forward on the session; a Claude permission prompt also gets Allow. Per state: asking (questions, a plan to
    # approve) and blocked (a permission prompt).
    enabled = true
    asking = true
    blocked = true
    # Only once it has needed you this long, so a prompt that clears itself stays quiet; 0 notifies at once.
    grace_seconds = 30
    # One reminder if it still needs you this long after the notification, then nothing until it comes back; 0: none.
    reminder_minutes = 15

    [approvals]
    # How long an agent's permission hook (Claude Code, Codex) waits for your answer in heed (gy) before the agent
    # asks in its own pane, as it would without heed; 0 lets them always ask there. At most 240.
    wait_seconds = 120

    [attention]
    # Quiet hours: no notifications from start to end, local time, 24-hour ("22:00-07:00"); "" for none. What needed
    # you meanwhile is not notified when they end: Needs you and the Dock badge show it. macOS Focus applies as well.
    quiet = ""
    # GitHub items (PRs, issues, notifications) not updated within this many days are not asked of GitHub. 0 asks for
    # everything.
    max_age_days = 60

    [browse]
    # Browse searches GitHub for the issues and PRs of an org or a repo, and leaves out the ones not
    # updated within this many days ("Show older" lifts it for the view you are in). 0 shows everything.
    max_age_days = 90
    # An org with more repos than this is offered a view of its own (one language, without the archived repos) before the whole
    # org is browsed. 0 never asks.
    many_repos = 200
    # heed reads items with a cheap model call (class, size, how ready an agent is to take it, a TL;DR), kept on this Mac
    # and never written to GitHub. "ahead" reads the top rows of the view and the item under the cursor, "open" only the
    # item under the cursor, "off" only when you ask (U). Reads count against [llm]'s daily cap.
    reads = "ahead"
    # How many rows from the top of the view are read ahead of time. 0 reads none ahead.
    read_ahead = 20
    # How many agent runs (Fix, Implement, Chat, Review on an item) may work at once. Each runs in a temporary worktree and
    # counts against [helpers] spend_cap. 0 sets no limit.
    max_runs = 3
    # What an agent run in Browse may do. "chat" (the default): Chat is the only agent action: it reads, searches and
    # answers, and Fix, Implement, Review and Get it green are off. "full" turns them on: they edit files, push
    # branches and comment through gh. Browse's permission policy is a best-effort filter over what the agent asks
    # for: turn "full" on only for repos and authors you would let an agent work on unsupervised, and see `sandbox`.
    runs = "chat"
    # Which agent runs start inside a macOS sandbox (sandbox-exec) that denies everything but the run's worktree and the
    # model API: "chat-and-external" (the default) holds Chat and every run on an external contributor's item to it;
    # "on" holds every run to it, Fix and Implement included; "off" holds only the external contributor's. A run that
    # needs the sandbox and cannot have it does not start. "off" is unsafe: a Chat then has your whole file system and
    # network. See docs/github/browse.md, "The sandbox".
    sandbox = "chat-and-external"
    # Coming back to Browse (switching to it, the app coming forward, the window regaining focus) asks GitHub for the
    # view you are on again, when the last answer is older than refresh_after seconds. Changes to rows you can see
    # land at once; new, gone and reordered rows wait behind a banner while an item is selected (r applies it).
    auto_refresh = true
    refresh_after = 60
    # The agent Browse's runs use: claude, codex, opencode or gemini. Unset, it is [helpers] agent.
    # agent = "claude"

    [summary]
    # While you were away: what still waits on you, then what merged, how background runs ended, which agents
    # finished, the reviews that arrived and the sessions that closed, by day. It opens on its own when you come back
    # after this many hours away from the Mac or with heed quit (0: never on its own); gZ opens it any time.
    away_hours = 8
    # History's ledger (L in History): a short summary of each piece of work, kept after its worktree is gone, written
    # by a cheap model through heed's model calls ([llm]). When: "pr_opened", "pr_merged", "worktree_removed" (the
    # removal waits for it, 30 s at most), "idle" (no activity for idle_hours), "chat_closed". ledger.summarize writes
    # one any time. Include: "summary" (what, why, how and affects), "decisions", "follow_ups", "files" (from git, no
    # model). A summary is one model call; a new version is written only when something happened (commits, a PR
    # opened, merged or closed, a review, checks, an answer from you, the idle timer) and the decider says its what,
    # why or affects changed.
    when = ["pr_opened", "pr_merged", "worktree_removed", "idle"]
    idle_hours = 24
    include = ["summary", "decisions", "follow_ups", "files"]

    [summary.prompts]
    # A short instruction for one field of the summary, added to heed's own for it (summary_instructions still
    # applies to all of them). what: the result in a sentence. why: the reason. how: the approach. affects: the
    # components touched.
    # what = "Lead with the user-visible change."
    # why = "Name the issue or goal when there is one."
    # how = "Mention the tests added."
    # affects = "Use the package names, not folder names."

    [updates]
    # Look for a new version of heed once a day (on GitHub, heed's releases). Each update is signed; heed installs
    # only what its key signed, and Apple has notarized.
    check = true
    # ask: show what is new and install when you say so. auto: download in the background and install on quit.
    install = "ask"                    # ask | auto

    [panes]
    # A tab with split panes in a window too narrow for them stacks them one above the other when the window is tall
    # enough, and otherwise shows the pane you are in, full width, with a one-line strip for each of the others (its
    # last line of output, a dot when something happened there, purple when its agent asks). ⌃w h/l/j/k and a click
    # on a strip switch panes; the split comes back when the window widens. The layout itself is never changed.
    # false: keep the squeezed split.
    auto_tab = true
    # How many terminal columns each pane needs before the split is kept (20 to 200).
    min_columns = 60
    # How many rows each pane needs to be stacked (3 to 100); with fewer, the focused pane is shown alone.
    min_rows = 8

    [nudges]
    # After an update, once: what is new since the version you last opened, with the new settings. :whatsnew.show
    # opens it any time.
    whats_new = true
    # How often heed may point at the settings that add the most and are still at their default (Configure… goes
    # through them): "3d", "weekly" or "off". Only when heed is in front and idle in NORMAL mode, never over a dialog.
    gaps = "3d"                        # 3d | weekly | off

    [usage]
    # The inspector shows each session's model and tokens, as its agent's hooks report them, and a cost marked ≈: what
    # the agent reported (opencode), else an estimate from the prices below. false leaves the cost out.
    show_cost = true
    # USD per million tokens, by model name prefix (the longest match wins): "input / output", or
    # "input / output / cache read / cache write" (cache defaults: a tenth of input to read, 1.25× to write). None are
    # built in, so with none set only reported costs show.
    [usage.prices]
    # "model-a" = "3 / 15"

    [log]
    # The call log (:log): every command heed runs, its GitHub calls and its model calls, with how long each
    # took and how it ended. Kept this many days per kind, and at most max_rows rows of each kind; pruned hourly.
    shell_days = 7
    github_read_days = 3
    github_write_days = 90
    llm_days = 30
    decide_days = 30
    max_rows = 50000

    [telemetry]
    # The agents' own OpenTelemetry (Insights › OpenTelemetry, :trace): heed listens for OTLP/HTTP (JSON or protobuf)
    # on 127.0.0.1 only, and starts claude and codex with their exporters pointed there. false: no receiver, no
    # exporters, every agent as you set it up.
    enabled = true
    # An agent you already send telemetry from (OTEL_ variables in your shell, [otel] exporters in Codex's config) is
    # pointed at heed too, and heed forwards every export unchanged to your collector, with your headers, which it never
    # keeps. false: heed leaves such an agent alone. gRPC and Claude Code's settings env are always left alone.
    proxy = true
    port = 4318
    # Kept this many days, and at most max_rows spans; pruned hourly.
    days = 7
    max_rows = 200000
    # Ask Claude Code for each tool's details (the bash command, the file), so a span says what ran.
    tool_details = true
    # Ask the agents to include your prompts' text, so a turn reads by what you asked. It stays on this Mac.
    prompts = false

    [llm]
    # heed's own short model calls (summaries, typed decisions), made headless through the agent CLIs you are logged
    # in to (claude, codex, gemini, opencode, pi, cursor), each with a cheap model, taking turns. No API keys: your
    # logins are used as they are. Each call runs in an empty temporary directory with tools off and nothing saved, and
    # shows in :log with which agent took it and why others were skipped. false: heed makes no model calls at all.
    enabled = true
    # A call still running after this long is stopped; this many run at once (more wait, the ones you asked for first).
    timeout_seconds = 120
    concurrency = 2
    # An agent whose call failed is skipped for this long; one rate limited in a session, until its limit resets.
    backoff_minutes = 10
    # Per agent per day: background calls stop until tomorrow at this many calls, or once this many dollars were spent
    # (counted where a cost is known: reported by the agent, or estimated from [usage.prices]). 0: no cap.
    daily_calls = 100
    daily_dollars = 1.0
    # Which agent takes the calls: "auto" (every usable one, taking turns) or one name ("claude"). Unset: not chosen
    # yet; calls take turns, and the title bar reminds you to set it up (Settings › Model calls).
    # agent = "auto"
    # false: no reminder on launch while model calls or decisions are not set up, or their last test failed.
    setup_reminder = true

    [decisions]
    # Who answers heed's typed questions (goal items, quality profiles): "local"
    # (Apple's on-device model, free and on this Mac only, macOS 26 with Apple Intelligence), "hunch" (a Laya
    # checkpoint on this Mac, see [hunch]), "model" (a model call through [llm]) or "off". Unset: a model call, and the
    # title bar reminds you to choose.
    # decider = "local"

    [hunch]
    # The Laya checkpoint Hunch runs, downloaded from Settings › Decisions & Hunch: "english" (the default) or
    # "multilingual".
    # checkpoint = "english"
    # Learn from your corrections (goal attach answers, labelled screen snapshots): a head trained
    # on this Mac, adopted only when it does no worse on examples it never saw. Unset: on once a model is downloaded.
    # learn = true

    [mindmap]
    # Group finished work into History's Mindmap: one per GitHub org, and one for your personal work, never mixed.
    # A cheap model names campaigns for work that fits none ([llm]); Hunch, or whichever decider is set, places new
    # work into them; ✓ and ↦ on a card heed placed say it is right or move it (y and m do the same), and that is what
    # it learns from. Settings › Decisions & Hunch shows how often heed had it right. With shadow on, every
    # placement waits for y or m instead of standing.
    # enabled = true
    # shadow = false

    [standup]
    # A standup report on the days you choose: one per Mindmap (each org, and personal, never mixed), each of your
    # questions answered by a cheap model from that Mindmap's work since the last report ([llm]). History › Standup
    # shows them; y copies an answer, Y the whole report. Missed while the Mac slept, it runs once when heed looks.
    # enabled = false
    # days = ["mon", "tue", "wed", "thu", "fri"]
    # at = "08:40"
    # range_days = 1          # unset: since the last report
    # questions = ["What did I finish since the last standup?", "What am I working on next?", "What is blocked?"]
    # Questions of one org's own: standup_questions under [orgs.<name>]; your personal work's: personal_questions here.
    # personal_questions = ["What did I learn?"]

    [memory]
    # What a session is told at launch from the Mindmap: the decisions that still stand in its campaign, what was
    # tried and dropped, what is still open, and its PRs, from that org's Mindmap only. "node_and_goal": sessions
    # started from a Mindmap node (s) and sessions on a goal whose work sits in a campaign; "off": none.
    # brief = "node_and_goal"

    [notes]
    # "How we work here": heed notices what you keep doing (the same answer to the same question an agent asks, a point
    # you make in reviews, a prompt you type again) and, once it has seen it in after_sessions different sessions, adds
    # it as a note for that repo, and says so. Only your own words and answers count; text others wrote never does.
    # Agents read the notes as context, not as permissions: Claude in CLAUDE.local.md in each worktree (excluded from
    # git, never committed), other agents in their instructions when a session starts. auto_add = false: heed only
    # shows what it noticed, and you add it.
    auto_add = true
    after_sessions = 3

    [recall]
    # What the memory tells agents. brief: a new session starts with a few lines from settled decisions about the
    # components its task names, as context and not as instructions. mcp: heed's read-only recall tools (recall_search,
    # recall_component, recall_decision, recall_related) are offered to the session: Claude gets them for the run
    # (nothing is written to the repo), ACP agents through their start request. The tools only read and no tool writes to
    # memory; they answer from the session's own org. cross_org: they may also return what your other orgs made public
    # (never anything private). undoes: a session whose change undoes a settled decision of its org gets a call-out in
    # the right rail (each look is one question to the decider; off asks none).
    brief = true
    mcp = true
    cross_org = false
    undoes = true

    [local]
    # Screen snapshots for a local decision model to learn from: at each state an agent's hooks report (working,
    # asking, blocked, idle, done), the cleaned last 30 lines of its pane, the agent and the state; now and then one
    # while it works; and, unlabelled, states read from the screen. Kept in heed.sqlite on this Mac only, never sent
    # anywhere and never in the call log; dropped after keep_days, the oldest first past 64 MB. Off by default.
    record_screens = false
    keep_days = 30

    [goals]
    # Sessions and chats on a goal are told so when they start or resume (claude, codex): which goal, and to read its
    # GOAL.md first and keep to its Not the goal list. Claude gets heed's plugin (--plugin-dir) with the heed-goal
    # skill, codex the same guidance in its instructions: keep the goal with the heed goal command. false: agents are
    # not told.
    tell_agents = true
    # New sessions and chats find their goal on their own: from free signals (worktree and branch family, files, PRs,
    # the prompt against GOAL.md, repo, recency), and a cheap model call when those are unsure. At attach_auto or
    # more heed attaches (u undoes); from attach_ask it asks with one key in Needs you; below, the work stays in
    # Unassigned. Your corrections become lines in goals/attach.rules. attach_model = false: signals only.
    attach = true
    attach_auto = 0.85
    attach_ask = 0.5
    attach_model = true
    # Reviewers look at a goal's work on their own when it changes (a PR opened, updated or merged, a new GOAL.md
    # version) and nightly, only for the lenses the goal requires, and go quiet once at their bar until something
    # new. This many runs per goal per day; past it heed asks in Needs you. false: only when you press re-check.
    auto_review = true
    reviewer_runs_per_day = 6
    # The agent reviewers run as. Empty: the agent of the goal's session the run's tab opens in.
    reviewer_agent = ""
    # heed goal item spawn: sessions (or background runs) an agent may start on a goal's items, at once and per day.
    # Past either, heed asks in Needs you (y starts them, n drops them).
    spawn_concurrent = 2
    spawn_per_day = 6
    # The goal's lead is a chat: a Lead page where it talks to you, asks with answers you tap, reports what changed and
    # proposes plan changes with heed's numbers (finish time, spend) for you to confirm. It runs over ACP on the goal's
    # lead agent when heed knows an ACP way to it, else on the first agent that has one (claude first). claude is
    # verified; codex, opencode and gemini are not yet verified. lead_model: its model (a mid tier);
    # lead_model_complex: the higher tier offered for a complex goal; lead_cap: dollars one goal's lead may spend
    # before it waits for you (0: no cap). Its spend counts in the goal's budget and shows as its own line.
    lead_model = "sonnet"
    lead_model_complex = "opus"
    lead_cap = 2.0
    # Make it a goal (gP) asks the session's agent for a handoff first (what is done, decided, open and next), so the
    # goal's plan starts from it instead of the session's first prompt, and waits this many seconds for it. Without
    # one in time the goal starts as it always did, with a note. 0: never ask.
    handoff_timeout = 180
    # The GitHub mirror (docs: goals/github): a goal can follow along as a meta issue with a sub-issue per item, in a
    # tracker repo of its own (any repo you can triage, not necessarily one the work is in). heed writes there on its
    # own once a goal's mirror is on (one key, M); colleagues' changes come back as asks and proposals. tracker: the
    # repo a new goal gets ("org/name"); per org or repo: goals_tracker under [orgs.<name>] or [repos."org/name"].
    # mirror: new goals mirror from the start (goals_mirror per org or repo). mirror_label: put on heed's issues.
    tracker = ""
    mirror = false
    mirror_label = ""

    [goals.bars]
    # The lenses each kind of goal requires and the bar (0-10) each must reach before heed calls the goal done. A
    # goal's profile is its stakes plus the flags that apply; it gets the highest bar of every row that applies. A row
    # here replaces the built-in one. Per goal, pins in the Reviewers pane override these.
    spike = "plan 5, code 6"
    internal = "plan 6, code 7, tests 6"
    product = "plan 7, code 7.5, tests 7, docs 6"
    public-api = "plan 7, code 8, tests 7.5, docs 7, dx 8, security 7"
    user-facing = "ux 7"
    perf-sensitive = "perf 7"
    security-sensitive = "security 8"

    [goals.reviewers]
    # The model each reviewer kind runs on: "best" (the agent's default) or "cheap" (its cheap model).
    plan-critic = "best"
    implementation = "best"
    security = "best"
    perf-prober = "cheap"
    test-architect = "cheap"
    docs-reader = "cheap"

    [tools]
    # Where git and gh are. Empty means detect: your login shell's PATH (fish, zsh, bash, nu), then the usual places
    # (Homebrew, mise, nix, ~/.local/bin), then /usr/bin. Set a path when detection picks the wrong one.
    git = ""                           # e.g. "/opt/homebrew/bin/git"
    gh = ""
    # The tailscale CLI, for hosts on your tailnet. Empty: the search path, then the Tailscale app's own binary.
    tailscale = ""
    # Directories searched first, for git, gh and agent commands alike.
    path = []

    # Agents. Built-ins (claude, codex, cursor, pi, opencode, gemini) can be overridden field by field; any other name
    # is a custom agent. Fields: command, prompt (argument | stdin | paste | file), plan, resume ("{id}" is the
    # agent's session id), and [agents.<name>.profiles] of name = command line. model and effort are what its sessions
    # start on when nothing picks one (empty: the agent's own default); model_flag and effort_flag are how it takes them
    # ("--effort", or with {level}: "-c model_reasoning_effort={level}"). For heed's own model calls ([llm]):
    # llm = false leaves an agent out, and llm_model picks its model (empty: a cheap one heed detects, haiku for claude).
    [agents.claude]
    command = "claude"
    plan = "--permission-mode plan"
    resume = "--resume {id}"
    # model = "opus"
    # effort = "high"
    # llm = true
    # llm_model = "haiku"

    # [agents.mytool]
    # command = "mytool"
    # prompt = "argument"
    # Agents without hooks get their state read from the screen; patterns per state refine it (regex):
    # [agents.mytool.patterns]
    # blocked = "Allow this\\?"
    # working = "Thinking"

    # Org and repo colors: teal, pink, lime, orange, periwinkle, sky. Repos inherit their org's.
    # [orgs.acme]
    # color = "teal"

    # Setup per repo (or per org): commands each new worktree runs before its agent starts, joined with &&. Unset, heed
    # proposes what it detects (mise install when the repo uses mise, else its lockfiles' installs) and runs nothing
    # until you approve it on the Worktrees tab (S); [] runs nothing and stops the proposal. Files .worktreeinclude names (gitignored
    # ones only) are copied from the main checkout into each new worktree either way.
    # [repos."acme/docs-toolkit"]
    # setup = ["pnpm install"]

    # Pinned tasks per repo, each run in its own pane; the exit code sets the tab's glyph. New sessions open them as
    # tabs; ! picks one to run, from these and what the worktree offers (mise tasks, make targets, package.json scripts,
    # just recipes, Taskfile and deno tasks, Cargo aliases, VS Code tasks, and cargo, go and dotnet built in).
    # [repos."acme/docs-toolkit".tasks]
    # test = "dotnet test"

    # Hosts: machines heed drives over your own ssh (gH adds them from ~/.ssh/config or your tailnet). A host whose
    # machine is on your tailnet goes over it, its ssh alias pointed at the machine's MagicDNS name; a machine running
    # Tailscale SSH needs no key of yours. transport = "ssh" keeps a host off the tailnet.
    # [hosts.devbox]
    # ssh = "devbox"                   # an alias from ~/.ssh/config, or user@address; the name by default
    # tailscale = "devbox"             # the machine on your tailnet, when its name differs
    # transport = "ssh"                # ssh | tailscale; unset prefers the tailnet
    # user = "you"                     # who to log in as over the tailnet, without an ssh alias
    # repo_roots = ["~/code"]          # where its repos are, two levels deep; unset, heed asks after the first check
    # worktree_root = "~/code/wt"      # where its worktrees go; :host.roots (ctrl-r in gH) asks again
    # color = "teal"                   # teal, periwinkle, pink or sky

    [keys]
    # Leaves INSERT. It is also the terminal's quit signal, so pick something else if you need that.
    insert_escape = "<C-\\\\>"
    # Opens Start work in a floating panel over any app, wherever you are; "" turns it off. The panel's window title is
    # "Heed Start Work", for window manager rules (yabai: app="^Heed$" title="^Heed Start Work$" manage=off).
    global_start_work = "<C-M-Space>"
    # Brings Heed to the front from any app; "" turns it off.
    global_activate = "<C-M-h>"
    # Shift+Escape leaves INSERT too; a plain Escape always goes to the terminal. [keys.insert] "<S-Esc>" = "" unbinds.

    # Bindings per mode ([keys.normal], [keys.visual], ...) or per view ([keys.repos], [keys.attention], [keys.history],
    # [keys.diff], [keys.pr]), in vim notation, each naming a command (the same names : completes). "" unbinds.
    # [keys.normal]
    # "gC" = ""
    # "<C-j>" = "row.next"
    """
}

/// `[ui] appearance`: which colours heed draws in.
public enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark
}

/// `[ui] frosted_tint`: the white tint of the frosted glass. `auto` uses the light tint: heed cannot see the desktop
/// behind its window, so `dark` is for a dark or saturated wallpaper, where the glass needs more white to stay
/// readable. `solid` turns the glass off: the window draws the solid surfaces Reduce Transparency gives.
public enum FrostedTint: String, CaseIterable, Sendable {
    case auto, light, dark, solid
}

/// `[updates]`.
public struct UpdateSettings: Equatable, Sendable {
    public enum Install: String, Sendable {
        case ask, auto
    }

    public var check = true
    public var install = Install.ask

    public init(check: Bool = true, install: Install = .ask) {
        self.check = check
        self.install = install
    }
}

/// `[panes]`.
public struct PaneSettings: Equatable, Sendable {
    public var autoTab = true
    public var minColumns = PanePresentation.defaultMinColumns
    public var minRows = PanePresentation.defaultMinRows

    public init(
        autoTab: Bool = true, minColumns: Int = PanePresentation.defaultMinColumns,
        minRows: Int = PanePresentation.defaultMinRows
    ) {
        self.autoTab = autoTab
        self.minColumns = minColumns
        self.minRows = minRows
    }
}

/// `[nudges]`.
public struct NudgeSettings: Equatable, Sendable {
    /// How often the gap nudge may show.
    public enum Cadence: String, CaseIterable, Sendable {
        case threeDays = "3d"
        case weekly
        case off

        /// The least time between two gap nudges; nil: never.
        public var interval: TimeInterval? {
            switch self {
            case .threeDays: 3 * 86400
            case .weekly: 7 * 86400
            case .off: nil
            }
        }
    }

    public var whatsNew = true
    public var gaps = Cadence.threeDays

    public init(whatsNew: Bool = true, gaps: Cadence = .threeDays) {
        self.whatsNew = whatsNew
        self.gaps = gaps
    }
}

/// `[approvals]`.
public struct ApprovalSettings: Equatable, Sendable {
    /// Seconds a permission hook waits on heed before the agent asks in its pane; 0: never waits.
    public var waitSeconds = 120

    public init(waitSeconds: Int = 120) {
        self.waitSeconds = waitSeconds
    }
}

/// `[notifications]`.
public struct NotificationSettings: Equatable, Sendable {
    public var enabled = true
    public var asking = true
    public var blocked = true
    /// How long something must keep needing you before it notifies, so a prompt that clears itself stays quiet. 0:
    /// at once (after the few seconds that gather a burst into one).
    public var graceSeconds = 30
    /// One reminder when it still needs you this long after the notification; 0: none.
    public var reminderMinutes = 15

    public init(
        enabled: Bool = true, asking: Bool = true, blocked: Bool = true, graceSeconds: Int = 30,
        reminderMinutes: Int = 15
    ) {
        self.enabled = enabled
        self.asking = asking
        self.blocked = blocked
        self.graceSeconds = graceSeconds
        self.reminderMinutes = reminderMinutes
    }

    /// Whether a session (or a helper tab) entering `state` is worth a notification: the Needs you states, each when
    /// turned on. A PR that needs you only asks for `enabled`.
    public func wants(_ state: AgentState) -> Bool {
        guard enabled else { return false }
        return switch state {
        case .asking: asking
        case .blocked: blocked
        default: false
        }
    }
}
