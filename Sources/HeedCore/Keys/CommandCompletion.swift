/// One thing `:` offers for the line typed so far: a command, a short form, or an argument once a space is typed.
public struct CommandCompletion: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case command, alias, argument }

    public let kind: Kind
    /// The line once this is taken: `view.watch`, `view watch`, `session.open Fix the docs`.
    public let line: String
    /// What the list shows: the command or short form, or the argument.
    public let label: String
    /// The argument placeholder (`<n>`), shown after a command or short form.
    public let arguments: String?
    /// What it does; for a short form, what it runs.
    public let summary: String
}

/// What arguments can be offered right now: the parts of the world `:` completes over.
public struct CompletionContext: Sendable {
    /// Session titles, in sidebar order.
    public var sessions: [String] = []
    /// Pinned sessions' titles, in pin order: `'1` is the first.
    public var pins: [String] = []
    /// The current session's tab titles.
    public var tabs: [String] = []
    public var hosts: [String] = []
    public var agents: [String] = []
    /// The current session's agent, which `agent.switch` does not offer.
    public var currentAgent: String?
    /// Each agent's models and efforts, which `agent.switch` offers after the agent.
    public var catalogs: [String: AgentModelCatalog] = [:]
    /// Repos with a merge queue (`owner/name`).
    public var mergeRepos: [String] = []
    /// The current session's tracked PRs and linked issues, as URLs.
    public var pulls: [String] = []
    public var issues: [String] = []
    /// What the timeline's repo and where filters can narrow to: repo names, `local` and hosts.
    public var timelineRepos: [String] = []
    public var timelinePlaces: [String] = []
    /// Every caller the call log has a row from (`log.callers`, `log.see`).
    public var logCallers: [String] = []
    /// Goals that are not archived, by slug, with their titles (`goal.attach`).
    public var goals: [(id: String, title: String)] = []
    /// The selected goal's GOAL.md versions, newest first, with what changed (`goal.restore`).
    public var goalVersions: [(number: Int, note: String)] = []

    public init() {}
}

public enum CommandCompletions {
    /// `:settings.open <page>`: every page, then the names earlier Settings sections had (they open the page their
    /// settings are on now).
    public static let settingsSections = SettingsPage.allCases.map(\.commandName)
        + ["colors", "cleanup", "inference"]

    /// `:settings.find <words>`: every setting's name, once, with where it is (`Notifications › Sessions`).
    public static let settingsLabels: [(String, String)] = SettingsCatalog.entries.reduce(into: []) { found, entry in
        let label = entry.label.lowercased()
        guard !found.contains(where: { $0.0 == label }) else { return }
        found.append((
            label,
            ([entry.page.title] + [entry.tab?.title, entry.section].compactMap(\.self))
                .reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }.joined(separator: " › ")
        ))
    }

    /// `:pilot.pause <duration>`, the durations offered (any `<n>m|h|d` works).
    public static let pauseDurations: [(String, String)] = [
        ("30m", "half an hour"), ("1h", "an hour"), ("4h", "four hours"), ("1d", "a day"),
        ("forever", "until resumed"), ("off", "resume now"),
    ]

    /// Every command `:` offers (those that only work as COMMAND's own keys left out), built once: the list for the
    /// empty line is all of them, and each keystroke filters this instead of building 700 rows again.
    static let commandRows: [CommandCompletion] = Commands.all.filter { !Commands.keyOnly.contains($0.name) }
        .map { spec in
            CommandCompletion(
                kind: .command, line: spec.name + (spec.arguments == nil ? "" : " "), label: spec.name,
                arguments: spec.arguments, summary: spec.summary
            )
        }

    /// Every short form, built once.
    static let aliasRows: [CommandCompletion] = CommandAliases.listed.map { alias in
        CommandCompletion(
            kind: .alias, line: alias.name + (alias.arguments == nil ? "" : " "), label: alias.name,
            arguments: alias.arguments, summary: "→ :\(alias.runs)"
        )
    }

    /// Everything `:` offers for `line`. Before a space: every command and short form starting with it (commands that
    /// only work as COMMAND's own keys left out). After one: the arguments the command takes that start with (or, for
    /// words such as session titles, contain) what follows.
    public static func candidates(
        _ line: String,
        _ context: CompletionContext = CompletionContext()
    ) -> [CommandCompletion] {
        guard let space = line.firstIndex(of: " ") else {
            return commandRows.filter { $0.label.hasPrefix(line) } + aliasRows.filter { $0.label.hasPrefix(line) }
        }
        let name = String(line[..<space])
        let typed = String(line[line.index(after: space)...])
        let words = name == "agent.switch"
            ? Handoff.completions(
                typed,
                agents: context.agents,
                current: context.currentAgent,
                catalogs: context.catalogs
            )
            : arguments(for: name, context)
        let key = typed.lowercased()
        let starting = words.filter { $0.value.lowercased().hasPrefix(key) }
        let containing = words.filter { !$0.value.lowercased().hasPrefix(key) && $0.value.lowercased().contains(key) }
        return (starting + containing).map { value, summary in
            CommandCompletion(kind: .argument, line: "\(name) \(value)", label: value, arguments: nil, summary: summary)
        }
    }

    /// The arguments a command (or short form) takes, with a word on each. Free text (paths, URLs, prompts) has none.
    public static func arguments(for name: String, _ context: CompletionContext) -> [(value: String, summary: String)] {
        switch name {
        case "view": CommandAliases.views.map { ($0, Commands.spec("view.\($0)")?.summary ?? "") }
        case "session.open": context.sessions.map { ($0, "") }
        case "sessions.group": SessionsView.Grouping.allCases.map { ($0.rawValue, "group by \($0.title)") }
        case "sessions.sort": SessionsView.Sort.menu.map { (
                $0.menuTitle.lowercased(),
                "sort by \($0.menuTitle.lowercased())"
            ) }
        case "sessions.rows": SessionsView.Rows.allCases.map { ($0.rawValue, "\($0.title.lowercased()) rows") }
        case "goals.group": GoalsListView.Grouping.allCases.map { ($0.rawValue, "group by \($0.title.lowercased())") }
        case "goals.sort": GoalsListView.Sort.allCases.map { ($0.rawValue, "sort by \($0.title.lowercased())") }
        case "goals.show": GoalsListView.Show.allCases.map { ($0.rawValue, $0.title.lowercased()) }
        case "goals.rows": GoalsListView.Rows.allCases.map { ($0.rawValue, "\($0.title.lowercased()) rows") }
        case "sessions.menu":
            SessionsView.Control.allCases.map { ($0.rawValue, $0.title.lowercased()) } + [("filter", "filter")]
        case "pin.jump": context.pins.enumerated().map { ("\($0.offset + 1)", $0.element) }
        case "tab.go": context.tabs.enumerated().map { ("\($0.offset + 1)", $0.element) }
        case "host.filter", "host.roots": context.hosts.map { ($0, "") }
        case "agent": context.agents.map { ($0, "start work with \($0)") }
        case "agent.switch": Handoff.candidates(agents: context.agents, current: context.currentAgent)
            .map { ($0, "hand the session to \($0)") }
        case "handover", "session.handover", "session.handover.preview", "session.handover.copy":
            Handoff.candidates(agents: context.agents, current: context.currentAgent)
                .map { ($0, "hand the session's work to \($0)") }
        case "swarm.task.swap": context.agents.map { ($0, "hand the task to \($0)") }
        case "swarm.task.host": [("local", "this Mac"), ("-", "where the swarm runs")]
            + context.hosts.map { ($0, "run it on @\($0)") }
        case "swarm.host": [("local", "this Mac")] + context.hosts.map { ($0, "run it on @\($0)") }
        case "swarm.merge": SwarmSettings.Merge.allCases.map { merge in
                (merge.rawValue, merge == .repo ? "as each PR's repo says" : "get it merged \(merge.rawValue)")
            }
        case "settings.open": settingsSections.map { ($0, SettingsPage.named($0)?.title ?? "") }
            + OverrideTab.allCases.map { ("colors \($0.rawValue)", "Orgs & repos › \($0.title)") }
            + OverrideTab.allCases.map { ("orgs \($0.rawValue)", "Orgs & repos › \($0.title)") }
            + SettingsPage.pilot.tabs.map { ("pilot \($0.commandName)", "Autopilot › \($0.title)") }
            + SettingsPage.agents.tabs.map { ("agents \($0.commandName)", "Agents › \($0.title)") }
        case "settings.find": settingsLabels
        case "pilot.pause": pauseDurations.map { ($0.0, $0.1) }
        case "merge.run": context.mergeRepos.map { ($0, "") } + [("all", "every queue")]
        case "merge.queue": context.mergeRepos.map { ($0, "") }
        case "pr.untrack": context.pulls.map { ($0, "") }
        case "issue.remove": context.issues.map { ($0, "") }
        case "tutor": ([Tutor.tour] + Tutor.viewLessons).map { ($0.id, $0.title) }
        case "tutor.hide": [("all", "every lesson's reminder")]
        case "inference.hide": [("always", "never remind me ([llm] setup_reminder = false)")]
        case "nudges.hide": [("always", "never remind me ([nudges] gaps = \"off\")")]
        case "hunch.download", "hunch.cancel", "hunch.delete":
            HunchCatalogue.details.map { ($0.id, "\($0.details.title), \($0.details.languages)") }
        case "log.kind": CallKind.all.map { ($0.rawValue, "") }
        case "log.callers": context.logCallers.map { ($0, "") } + [("all", "every caller")]
        case "log.see": context.logCallers.map { ($0, "") }
        case "dashboard.range": [("7", "a week"), ("28", "four weeks"), ("84", "twelve weeks")]
        case "timeline.kind": TimelineItem.Kind.allCases.map { ($0.rawValue, "") } + [("all", "every kind")]
        case "timeline.repo": context.timelineRepos.map { ($0, "") } + [("all", "every repo")]
        case "timeline.where": context.timelinePlaces.map { ($0, "") } + [("all", "everywhere")]
        case "goal.attach": context.goals.map { ($0.id, $0.title) }
        case "goal.restore": context.goalVersions.map { ("\($0.number)", $0.note) }
        case "wt": [("clean", "→ :cleanup.run")]
        default: []
        }
    }
}
