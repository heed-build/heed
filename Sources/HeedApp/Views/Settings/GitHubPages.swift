import HeedCore
import SwiftUI

// Settings › GitHub: GitHub and Autopilot (Orgs & repos has its own file).

struct GitHubPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsCard(title: "GitHub") {
            SettingRow("github.poll_seconds", unit: "s") {
                NumberField(
                    path: ["github", "poll_seconds"], value: model.config.githubPollSeconds, unit: "s",
                    range: 15 ... 3600, step: 15
                )
            }
            SettingRow("attention.max_age_days", unit: "days") {
                NumberField(
                    path: ["attention", "max_age_days"], value: model.config.attention.maxAgeDays, unit: "days",
                    range: 0 ... AttentionAge.maxDays, step: 30
                )
            }
        }
        SettingsCard(title: "Browse") {
            SettingRow("browse.max_age_days", unit: "days") {
                NumberField(
                    path: ["browse", "max_age_days"], value: model.config.browse.maxAgeDays, unit: "days",
                    range: 0 ... AttentionAge.maxDays, step: 30
                )
            }
            SettingRow("browse.reads") {
                SegmentedChoice(
                    path: ["browse", "reads"], value: model.config.browse.reads,
                    options: [(.ahead, "Ahead"), (.open, "On open"), (.off, "Off")], name: \.rawValue
                )
            }
            SettingRow("browse.read_ahead", unit: "rows") {
                NumberField(
                    path: ["browse", "read_ahead"], value: model.config.browse.readAhead, unit: "rows",
                    range: 0 ... 200, step: 10
                )
            }
            SettingRow("browse.max_runs", unit: "runs") {
                NumberField(
                    path: ["browse", "max_runs"], value: model.config.browse.maxRuns, unit: "runs", range: 0 ... 20,
                    step: 1
                )
            }
            SettingRow("browse.runs") {
                SegmentedChoice(
                    path: ["browse", "runs"], value: model.config.browse.runs,
                    options: [(.chat, "Chat only"), (.full, "Full")], name: \.rawValue
                )
            }
            SettingRow("browse.auto_refresh") {
                ConfigSwitch(path: ["browse", "auto_refresh"], isOn: model.config.browse.autoRefresh)
            }
            SettingRow("browse.refresh_after", unit: "s") {
                NumberField(
                    path: ["browse", "refresh_after"], value: model.config.browse.refreshAfter, unit: "s",
                    range: 5 ... 3600, step: 15
                )
            }
            SettingRow("browse.agent") {
                ConfigTextField(
                    path: ["browse", "agent"], value: model.config.browse.agent ?? "", placeholder: "claude",
                    emptyUnsets: true
                )
            }
            SettingRow("browse.many_repos", unit: "repos") {
                NumberField(
                    path: ["browse", "many_repos"], value: model.config.browse.manyRepos, unit: "repos",
                    range: 0 ... 100_000, step: 50
                )
            }
        }
    }
}

/// `[pilot]`: the defaults every PR starts from, on the tabs Orgs & repos has (Get it green, with watching; Get it
/// merged; Reviews; Instructions), each with its count of modified settings.
struct PilotPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tab = PilotTabs.current(model)
        switch tab {
        case .merged: PilotMerged(pilot: model.config.pilot.defaults)
        case .reviews: PilotReviews(pilot: model.config.pilot.defaults)
        case .instructions: PilotInstructions(pilot: model.config.pilot.defaults)
        default: PilotGreen(pilot: model.config.pilot.defaults)
        }
        let orgs = model.config.pilot.orgs.count, repos = model.config.pilot.repos.count
        if !model.settingsFilter.onlyModified {
            footer(orgs: orgs, repos: repos, tab: tab)
        }
    }

    private func footer(orgs: Int, repos: Int, tab: SettingsTab) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            overrides(orgs: orgs, repos: repos, tab: tab)
            // The defaults live here; what each repo does is its Autopilot tab in Browse.
            HStack(spacing: 6) {
                Text("These are the defaults. What heed does in each repo is its Autopilot tab in Browse.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Text("Open Autopilot").font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.busy)
                    .contentShape(Rectangle())
                    .tap { model.perform(CommandInvocation(name: "view.autopilot")) }
            }
        }
    }

    private func overrides(orgs: Int, repos: Int, tab: SettingsTab) -> some View {
        HStack(spacing: 6) {
            Text(orgs + repos == 0
                ? "No org or repo overrides these."
                : "\(orgs) org\(orgs == 1 ? "" : "s") and \(repos) repo\(repos == 1 ? "" : "s") override these.")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            // On the same tab of Orgs & repos.
            PageLink(page: .orgsAndRepos) {
                model.orgRepoTab = switch tab {
                case .merged: .merged
                case .reviews: .reviews
                case .instructions: .instructions
                default: .green
                }
            }
        }
    }
}

/// Search's matches on Autopilot: each tab holding one, its cards with only the matching rows, under `Autopilot ›
/// Reviews`.
struct PilotSearchResults: View {
    @Environment(AppModel.self) private var model
    let search: SettingsSearch

    var body: some View {
        let pilot = model.config.pilot.defaults
        let tabs = SettingsPage.pilot.tabs.filter { tab in search.matches(on: .pilot).contains { $0.entry.tab == tab } }
        ForEach(tabs, id: \.self) { tab in
            Group {
                switch tab {
                case .merged: PilotMerged(pilot: pilot)
                case .reviews: PilotReviews(pilot: pilot)
                case .instructions: PilotInstructions(pilot: pilot)
                default: PilotGreen(pilot: pilot)
                }
            }
            .environment(\.settingsCrumbs, SettingsPage.pilot.path() + [tab.title])
        }
    }
}

/// The agents a run may use, by name; the empty tag is the key unset.
@MainActor private func agentOptions(_ model: AppModel, none: String) -> [(String, String)] {
    [("", none)] + model.settings.agents.map { ($0.name, $0.name) }
}

private struct PilotGreen: View {
    @Environment(AppModel.self) private var model
    let pilot: PilotSettings

    /// What the level does, and that the button does not wait for it.
    static let levelDetail = "Auto sends review comments and failing checks to the PR's agent once it is idle, and "
        + "checks again after each push. Ask waits for you to queue them; Off only shows them. The Make it green "
        + "button always works, whatever this says."

    var body: some View {
        PilotCoverageStrip(setting: .green)
        SettingsCard(title: "Watching") {
            SettingRow("pilot.watch") {
                ConfigSwitch(path: ["pilot", "watch"], isOn: pilot.watch)
            }
        }
        SettingsCard(title: "Get it green") {
            SettingRow("pilot.green", label: "Level", detail: Self.levelDetail) {
                SegmentedChoice(
                    path: ["pilot", "green"], value: pilot.green,
                    options: AutoFeed.allCases.map { ($0, $0.levelTitle) },
                    name: \.configName, glyph: { PullActions.glyph(green: $0).symbol }
                )
            }
            PilotRepoLevels(setting: .green)
            SettingRow("pilot.max_rounds", unit: "rounds") {
                NumberField(path: ["pilot", "max_rounds"], value: pilot.maxRounds, unit: "rounds", range: 1 ... 20)
            }
            SettingRow("pilot.run_in") {
                SegmentedChoice(
                    path: ["pilot", "run_in"], value: pilot.runIn, options: RunIn.allCases.map { ($0, $0.rawValue) },
                    name: \.configName, width: 270
                )
            }
            SettingRow("pilot.agent", defaultText: "the session's agent") {
                MenuChoice(
                    path: ["pilot", "agent"], value: pilot.agent ?? "",
                    options: agentOptions(model, none: "The session's agent"), width: 180
                )
            }
            SettingRow("pilot.model", "pilot.effort", label: "Run model and effort", defaultText: "the agent's own") {
                ConfigModelPicker(
                    agent: pilot.agent ?? model.settings.defaultAgent, modelPath: ["pilot", "model"],
                    modelValue: pilot.model, effortPath: ["pilot", "effort"], effortValue: pilot.effort
                )
            }
            SettingRow("pilot.run_timeout") {
                DurationPicker(
                    path: ["pilot", "run_timeout"], options: ["15m", "30m", "1h", "2h"],
                    current: PilotDuration.text(pilot.runTimeout)
                )
            }
            SettingRow("pilot.pause") {
                DurationPicker(
                    path: ["pilot", "pause"], options: ["30m", "1h", "4h", "1d", "forever"],
                    current: pilot.pause.map(PilotDuration.text) ?? "forever"
                )
            }
        }
        SettingsCard(title: "Helpers") {
            SettingRow("helpers.agent", defaultText: "your default agent") {
                MenuChoice(
                    path: ["helpers", "agent"], value: model.config.helpers.agent ?? "",
                    options: [("", "Your default agent")] + ACPAgents.known.map { ($0.agent, $0.agent) }, width: 180
                )
            }
            SettingRow("helpers.command", defaultText: "the adapter heed knows") {
                ConfigTextField(
                    path: ["helpers", "command"], value: model.config.helpers.command ?? "",
                    placeholder: "claude-agent-acp", emptyUnsets: true
                )
            }
            SettingRow("helpers.spend_cap", defaultText: "$\(DollarsField.text(HelperSettings().spendCap))") {
                DollarsField(path: ["helpers", "spend_cap"], value: model.config.helpers.spendCap)
            }
        }
        SettingsCard(title: "Merge conflicts") {
            SettingRow("pilot.merge_agent", defaultText: "the run agent") {
                MenuChoice(
                    path: ["pilot", "merge_agent"], value: pilot.mergeAgent ?? "",
                    options: agentOptions(model, none: "The run agent"), width: 180
                )
            }
            SettingRow(
                "pilot.merge_model", "pilot.merge_effort", label: "Conflict model and effort",
                defaultText: "the run model and effort"
            ) {
                let ownAgent = pilot.mergeAgent != nil
                ConfigModelPicker(
                    agent: pilot.mergeAgent ?? pilot.agent ?? model.settings.defaultAgent,
                    modelPath: ["pilot", "merge_model"], modelValue: pilot.mergeModel,
                    effortPath: ["pilot", "merge_effort"], effortValue: pilot.mergeEffort,
                    defaultLabel: ownAgent ? nil : "the run model",
                    effortDefaultLabel: ownAgent ? nil : "the run effort"
                )
            }
        }
    }
}

private struct PilotMerged: View {
    @Environment(AppModel.self) private var model
    let pilot: PilotSettings

    /// What the level does, and that the button does not wait for it.
    static let levelDetail = "Auto turns on GitHub's auto-merge once nothing fails; Heed merges itself once its rules "
        + "hold. Off leaves it to you: the Get it merged button always merges now, whatever this says."

    var body: some View {
        PilotCoverageStrip(setting: .merge)
        SettingsCard(title: "Get it merged") {
            SettingRow("pilot.merge", label: "Level", detail: Self.levelDetail) {
                SegmentedChoice(
                    path: ["pilot", "merge"], value: pilot.merge,
                    options: MergeMode.allCases.map { ($0, $0.levelTitle) },
                    name: \.configName, glyph: { PullActions.glyph(merge: $0).symbol }
                )
            }
            PilotRepoLevels(setting: .merge)
            SettingRow("pilot.merge_method", defaultText: "the first the repo allows") {
                MenuChoice(
                    path: ["pilot", "merge_method"], value: pilot.mergeMethod ?? "",
                    options: [("", "default"), ("squash", "squash"), ("merge", "merge"), ("rebase", "rebase")],
                    width: 140
                )
            }
            SettingRow("pilot.update_branches") {
                ConfigSwitch(path: ["pilot", "update_branches"], isOn: pilot.updateBranches)
            }
            SettingRow("pilot.merge_schedule") {
                DurationPicker(
                    path: ["pilot", "merge_schedule"], options: ["15m", "30m", "1h", "4h", "manual"],
                    current: pilot.mergeSchedule.map(PilotDuration.text) ?? "manual"
                )
            }
        }
        SettingsCard(title: "Before heed merges") {
            SettingRow("pilot.quiet_minutes", unit: "min") {
                NumberField(
                    path: ["pilot", "quiet_minutes"], value: pilot.quietMinutes, unit: "min", range: 0 ... 1440
                )
            }
            SettingRow("pilot.gate_checks") {
                ListField(path: ["pilot", "gate_checks"], values: pilot.gateChecks)
            }
            SettingRow("pilot.hold_labels") {
                ListField(path: ["pilot", "hold_labels"], values: pilot.holdLabels)
            }
        }
        SettingsCard(title: "Merging by hand") {
            SettingRow("pilot.merge_now") {
                SegmentedChoice(
                    path: ["pilot", "merge_now"], value: pilot.mergeNow,
                    options: MergeNowConfirm.allCases.map { ($0, $0.rawValue) }, name: \.rawValue, width: 140
                )
            }
            SettingRow("pilot.force_merge") {
                SegmentedChoice(
                    path: ["pilot", "force_merge"], value: pilot.forceMerge,
                    options: ForceMerge.allCases.map { ($0, $0.rawValue) }, name: \.rawValue, width: 180
                )
            }
        }
    }
}

private struct PilotReviews: View {
    @Environment(AppModel.self) private var model
    let pilot: PilotSettings

    var body: some View {
        SettingsCard(title: "External contributors") {
            SettingRow("pilot.external") {
                SegmentedChoice(
                    path: ["pilot", "external"], value: pilot.external,
                    options: AutopilotExternal.Policy.allCases.map { ($0, $0.rawValue) }, name: \.rawValue, width: 140
                )
            }
        }
        SettingsCard(title: "Reviewers") {
            SettingRow("pilot.reviewers") {
                ListField(path: ["pilot", "reviewers"], values: pilot.reviewers)
            }
            SettingRow("pilot.trusted_reviewers") {
                ListField(path: ["pilot", "trusted_reviewers"], values: pilot.trustedReviewers)
            }
            SettingRow("pilot.self_review", defaultText: "none") {
                ConfigTextField(path: ["pilot", "self_review"], value: pilot.selfReview ?? "", emptyUnsets: true)
            }
        }
        SettingsCard(title: "Copilot") {
            SettingRow("pilot.copilot_comments") {
                ConfigSwitch(path: ["pilot", "copilot_comments"], isOn: pilot.copilotComments)
            }
            SettingRow("pilot.copilot_conflicts") {
                ConfigSwitch(path: ["pilot", "copilot_conflicts"], isOn: pilot.copilotConflicts)
            }
        }
    }
}

private struct PilotInstructions: View {
    @Environment(AppModel.self) private var model
    let pilot: PilotSettings

    var body: some View {
        SettingsCard(
            title: "Extra instructions",
            note: "Added to what heed sends, never replacing it. Per org and per repo too, under Orgs & repos. The "
                + "agent still reads the repo's own AGENTS.md or CLAUDE.md."
        ) {
            SettingRow("pilot.green_instructions", defaultText: "none", stacked: true) {
                InstructionsField(path: ["pilot", "green_instructions"], value: pilot.greenInstructions)
            }
            SettingRow("pilot.review_instructions", defaultText: "none", stacked: true) {
                InstructionsField(path: ["pilot", "review_instructions"], value: pilot.reviewInstructions)
            }
            SettingRow("pilot.start_instructions", defaultText: "none", stacked: true) {
                InstructionsField(path: ["pilot", "start_instructions"], value: pilot.startInstructions)
            }
            SettingRow("pilot.summary_instructions", defaultText: "none", stacked: true) {
                InstructionsField(path: ["pilot", "summary_instructions"], value: pilot.summaryInstructions)
            }
            SettingRow("pilot.summary_sign_off") {
                ConfigSwitch(path: ["pilot", "summary_sign_off"], isOn: pilot.summarySignOff)
            }
        }
    }
}

/// Autopilot's tabs, as the header's segmented control: each with the number of its modified settings.
struct PilotTabs: View {
    @Environment(AppModel.self) private var model

    /// The tab shown: the one chosen, unless Only modified keeps only others.
    static func current(_ model: AppModel) -> SettingsTab {
        let counts = SettingsCatalog.counts(in: model.config, problems: model.configProblems)
        let chosen = SettingsPage.pilot.tabs.contains(model.pilotTab) ? model.pilotTab : .green
        return model.settingsFilter.tabs(SettingsPage.pilot.tabs, current: chosen) {
            counts.isChanged(.tab(.pilot, .global, $0))
        }.current
    }

    var body: some View {
        let counts = SettingsCatalog.counts(in: model.config, problems: model.configProblems)
        let chosen = SettingsPage.pilot.tabs.contains(model.pilotTab) ? model.pilotTab : .green
        let (tabs, current) = model.settingsFilter.tabs(SettingsPage.pilot.tabs, current: chosen) {
            counts.isChanged(.tab(.pilot, .global, $0))
        }
        SegmentedTabs(
            items: tabs.map { tab in
                ButtonGroupItem(
                    id: tab.rawValue, title: tab.pillTitle,
                    count: model.settingsFilter.onlyModified ? counts.modified(.tab(.pilot, .global, tab)) : 0,
                    help: "\(tab.title) (⌘\(SettingsPage.pilot.tabs.firstIndex(of: tab).map { $0 + 1 } ?? 1))"
                )
            },
            selection: current.rawValue
        ) { id in
            if let tab = SettingsTab(rawValue: id) { model.pilotTab = tab }
        }
        .background {
            // ⌘1 to ⌘4, as the strip had them.
            ForEach(Array(SettingsPage.pilot.tabs.enumerated()), id: \.element) { index, tab in
                Button("") { model.pilotTab = tab }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .opacity(0).allowsHitTesting(false)
            }
        }
    }
}

/// Where Get it green or Get it merged is on: a strip with a bolt, the headline, and each repo with the level it
/// resolves to (green when heed does it on its own, amber for Ask, quiet for Off).
struct PilotCoverageStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.settingsSearch) private var search
    let setting: PullActions.Setting

    var body: some View {
        if search == nil, !model.settingsFilter.onlyModified {
            let coverage = PilotCoverage(setting: setting, repos: model.repos.map(\.repo), rules: model.config.pilot)
            if !coverage.entries.isEmpty {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "bolt.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.busy)
                    Text(coverage.headline).font(Theme.ui(13.5, weight: .medium)).foregroundStyle(Theme.fg)
                    Spacer(minLength: 12)
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(coverage.entries, id: \.repo) { entry in
                            CalmChip(text: Self.text(entry), tint: Self.tint(entry.level))
                        }
                    }
                    .frame(maxWidth: 560, alignment: .trailing)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .settingsCard()
            }
        }
    }

    private static func text(_ entry: PilotCoverage.Entry) -> String {
        switch entry.level {
        case .on: entry.repo
        case .ask: "\(entry.repo) · ask"
        case .off: "\(entry.repo) · off"
        }
    }

    private static func tint(_ level: AutopilotSwitch.Choice) -> Color? {
        switch level {
        case .on: Theme.done
        case .ask: Theme.block
        case .off: nil
        }
    }
}

/// The repos and orgs that set this level themselves: a row each with the violet chip, and ↺ to go back to the default.
struct PilotRepoLevels: View {
    @Environment(AppModel.self) private var model
    let setting: PullActions.Setting

    private var key: String { setting == .green ? "green" : "merge" }

    var body: some View {
        let rules = model.config.pilot
        ForEach(overrides(rules.orgs).map { (SettingTarget.org($0.0), $0.0, $0.1) }, id: \.1) { target, name, level in
            row(target: target, name: name, level: level)
        }
        ForEach(overrides(rules.repos).map { (SettingTarget.repo($0.0), $0.0, $0.1) }, id: \.1) { target, name, level in
            row(target: target, name: name, level: level)
        }
    }

    private func overrides(_ table: [String: PilotOverrides]) -> [(String, AutopilotSwitch.Choice)] {
        table.keys.sorted().compactMap { name in
            guard let own = table[name] else { return nil }
            switch setting {
            case .green: return own.green.map { (name, PullActions.level(.green, green: $0, merge: .off)) }
            case .merge: return own.merge.map { (name, PullActions.level(.merge, green: .off, merge: $0)) }
            }
        }
    }

    @ViewBuilder private func row(target: SettingTarget, name: String, level _: AutopilotSwitch.Choice) -> some View {
        let rules = model.config.pilot
        let prefix = target.table
        SettingRow(
            "override.\(key)", target: target, label: name,
            detail: target.isOrg ? "This org overrides the default." : "This repo overrides the default."
        ) {
            if setting == .green {
                let feed = (target.isOrg ? rules.orgs[name]?.green : rules.repos[name]?.green) ?? .off
                SegmentedChoice(
                    path: prefix + ["green"], value: feed, options: AutoFeed.allCases.map { ($0, $0.levelTitle) },
                    name: \.configName, glyph: { PullActions.glyph(green: $0).symbol }
                )
            } else {
                let mode = (target.isOrg ? rules.orgs[name]?.merge : rules.repos[name]?.merge) ?? .off
                SegmentedChoice(
                    path: prefix + ["merge"], value: mode, options: MergeMode.allCases.map { ($0, $0.levelTitle) },
                    name: \.configName, glyph: { PullActions.glyph(merge: $0).symbol }
                )
            }
        }
    }
}

private extension SettingTarget {
    var isOrg: Bool { if case .org = self { true } else { false } }
}
