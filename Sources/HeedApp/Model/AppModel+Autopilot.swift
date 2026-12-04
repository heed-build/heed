import Foundation
import HeedCore

/// Autopilot (`gw`): what heed can do on its own (Can do), where it is on (Where), what it is doing (Now, the view
/// that was Watch) and what it did (Done). The counting is `HeedCore`'s (`AutopilotCoverage`, `AutopilotDone`,
/// `AutopilotNudges`, `AutopilotNow`); this gathers its inputs from the domain and runs the keys.
extension AppModel {
    // MARK: What it reads

    /// Every repo heed knows, once each (a repo on several machines is one), by name.
    var autopilotRepos: [Repo] {
        autopilotMemos.repos.read {
            var seen: Set<String> = []
            return repos.map(\.repo).filter { seen.insert($0.slug).inserted }.sorted { $0.name < $1.name }
        }
    }

    /// What heed has seen of each repo on GitHub: whether it allows auto-merge, whether Copilot can work there. Built
    /// in
    /// one pass and kept until the repos, the PR details or Copilot's answers change.
    var autopilotFacts: [String: AutopilotRepoFacts] {
        autopilotMemos.facts.read {
            let perf = Perf.begin("autopilot.facts")
            defer { perf.end() }
            return AutopilotRepoFacts.build(
                repos: autopilotRepos,
                autoMerge: pullDetails.values.lazy.map { (repo: $0.ref.repo, allows: $0.repoAllowsAutoMerge) },
                copilot: { copilotAvailable($0) }
            )
        }
    }

    func autopilotCell(_ capability: Capability, repo: Repo) -> AutopilotCell {
        AutopilotCoverage.cell(
            capability, repo: repo, config: config, facts: autopilotFacts[repo.slug] ?? AutopilotRepoFacts()
        )
    }

    func autopilotSummary(_ capability: Capability) -> AutopilotCoverage.Summary {
        AutopilotCoverage.summary(capability, repos: autopilotRepos, config: config, facts: autopilotFacts)
    }

    /// What Done tells, from what heed recorded.
    var autopilotRecord: AutopilotRecord {
        var titles: [String: String] = [:]
        for pull in github.pulls {
            titles[pull.ref.description] = pull.title
        }
        for (key, detail) in pullDetails where titles[key] == nil {
            titles[key] = detail.title.display
        }
        let goalTitles = Dictionary(goals.snapshot.goals.map { ($0.id, $0.title) }) { first, _ in first }
        return AutopilotRecord(
            pilotLog: pilotLog, titles: titles, summaries: AutopilotSummary.written(ledger.recent),
            attach: goals.attach.decisions,
            goalTitles: goalTitles, sessions: sessions, continuePrompt: settings.continuePrompt
        )
    }

    /// Everything heed did, newest first.
    var autopilotEntries: [AutopilotEntry] {
        autopilotMemos.entries.read {
            let perf = Perf.begin("autopilot.done")
            defer { perf.end() }
            return AutopilotDone.entries(autopilotRecord)
        }
    }

    /// The last seven days of it.
    var autopilotWeek: [AutopilotEntry] { AutopilotDone.thisWeek(autopilotEntries, now: Clock.now) }

    /// Done's lines: the week narrowed by its rail, by day.
    var autopilotDays: [AutopilotDone.Day] {
        AutopilotDone.days(
            autopilotWeek, capability: autopilotBrowser.doneCapability, repo: autopilotBrowser.doneRepo, now: Clock.now
        )
    }

    var autopilotDoneLines: [AutopilotEntry] { autopilotDays.flatMap(\.entries) }

    var autopilotDoneSelected: AutopilotEntry? {
        let lines = autopilotDoneLines
        return lines.indices.contains(autopilotBrowser.doneCursor) ? lines[autopilotBrowser.doneCursor] : nil
    }

    /// What heed sees that a capability would help with.
    var autopilotSignals: AutopilotSignals {
        var signals = AutopilotSignals(sentByYou: AutopilotDone.sentByYou(pilotLog, now: Clock.now))
        for ref in Set(sessions.flatMap(\.trackedPRs)) where isOpen(ref) {
            let slug = ref.repo.slug
            let status = pilotStatus(for: ref)
            let effective = pilot(for: ref)
            if status == .green, effective.merge == .off { signals.greenWaiting[slug, default: 0] += 1 }
            if status == .unwatched { signals.unwatched[slug, default: 0] += 1 }
            if pullDetails[ref.description]?.mergeable == "CONFLICTING" { signals.conflicting[slug, default: 0] += 1 }
            let ready = pullDetails[ref.description]?.isDraft.map { !$0 } ?? (github.pull(ref)?.isDraft == false)
            if ready, feedback[ref.description]?.reviewersRequested.isEmpty ?? true {
                signals.unreviewed[slug, default: 0] += 1
            }
        }
        for removal in sweepPlanIfOn.removals {
            signals.removable[removal.worktree.repo.slug, default: 0] += 1
        }
        signals.openAsks = goals.attach.asks.count
        return signals
    }

    var autopilotNudges: [AutopilotNudge] {
        autopilotMemos.nudges.read {
            let perf = Perf.begin("autopilot.nudges")
            defer { perf.end() }
            return AutopilotNudges.all(
                repos: autopilotRepos, config: config, facts: autopilotFacts, signals: autopilotSignals
            )
        }
    }

    var autopilotTabCounts: AutopilotTabs.Counts {
        let rows = allPilotRows
        return AutopilotTabs.Counts(
            off: AutopilotCoverage.offCount(repos: autopilotRepos, config: config, facts: autopilotFacts),
            now: AutopilotNow.activeCount(rows.map(autopilotPull)), done: autopilotWeek.count
        )
    }

    /// `6 worktrees · 3 PRs`, under a repo in Where.
    func autopilotRepoLine(_ repo: Repo) -> String {
        let worktrees = worktrees.count { $0.repo == repo && !$0.isMain }
        let pulls = Set(sessions.flatMap(\.trackedPRs)).count { $0.repo == repo && isOpen($0) }
        return "\(worktrees) worktree\(worktrees == 1 ? "" : "s") · \(pulls) PR\(pulls == 1 ? "" : "s")"
    }

    // MARK: The tab in Browse

    /// What the rail's Autopilot queries hold: Running now and Stalled over the PRs heed follows, Done over the week.
    /// Read from the cached domain, as the tab counts are.
    struct AutopilotRailCounts: Equatable {
        var running = 0
        var stalled = 0
        var done = 0
    }

    var autopilotRailCounts: AutopilotRailCounts {
        let pulls = allPilotRows.map(autopilotPull)
        return AutopilotRailCounts(
            running: AutopilotNow.count(.running, pulls), stalled: AutopilotNow.count(.stalled, pulls),
            done: autopilotWeek.count
        )
    }

    /// The repo Browse is on, when it is one heed knows: what the tab shows rows for.
    var autopilotRepoShown: Repo? {
        guard case let .repo(repo)? = browse.scope else { return nil }
        return autopilotRepos.first { $0.slug == repo.slug } ?? repo
    }

    /// The repo's rows: a capability each, with its level, its week and whether it overrides.
    func autopilotRows(of repo: Repo) -> [AutopilotRepoTab.Row] {
        AutopilotRepoTab.rows(
            repo: repo, config: config, facts: autopilotFacts[repo.slug] ?? AutopilotRepoFacts(), week: autopilotWeek
        )
    }

    /// What `gw` opens: the tab of the repo Browse is on, or Where at the wider scopes.
    private func openAutopilotTab() {
        browse.configure(config.browse, viewer: github.viewer)
        refreshBrowseCheckouts()
        view = autopilotRepoShown == nil ? .autopilotWhere : .autopilotRepo
        browse.reading = false
    }

    /// A Browse query of Autopilot's (the rail's Running now, Stalled, Done this week).
    func openAutopilotQuery(_ facet: AutopilotNow.Facet?) {
        browse.configure(config.browse, viewer: github.viewer)
        refreshBrowseCheckouts()
        autopilotBrowser.nowFacet = facet
        itemCursor[.watch] = 0
        view = .watch
        browse.reading = false
    }

    /// A click on a PR heed works on: Running now (or Stalled) with it under the cursor.
    func openAutopilotRun(_ ref: PullRef) {
        let stalled = allPilotRows.first { $0.ref == ref }
            .map { AutopilotNow.Facet.stalled.matches(autopilotPull($0)) } == true
        openAutopilotQuery(stalled ? .stalled : .running)
        if let index = pilotRows.firstIndex(where: { $0.ref == ref }) { itemCursor[.watch] = index }
    }

    // MARK: Clicks

    func clickAutopilotCard(_ capability: Capability) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        autopilotBrowser.pick(capability)
    }

    /// A click on a Where cell: the cell is where the cursor goes, and the capability there moves to its next level
    /// (the Default row sets what every repo inherits).
    func clickAutopilotCell(row: Int, column: Int) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        autopilotBrowser.setCell(row: row, column: column, rows: autopilotRowCount)
        let repo = row > 0 && autopilotRepos.indices.contains(row - 1) ? autopilotRepos[row - 1] : nil
        let capability = AutopilotBrowser.whereColumns[min(column, AutopilotBrowser.whereColumns.count - 1)]
        cycleAutopilot(capability, repo: capability.scope == .perRepo ? repo : nil)
    }

    /// A click on a level of a repo's row: the cursor goes there and the capability takes that level.
    func clickAutopilotLevel(_ capability: Capability, _ choice: AutopilotSwitch.Choice) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        if let index = AutopilotRepoTab.capabilities.firstIndex(of: capability) {
            autopilotBrowser.setRepoRow(index)
        }
        setAutopilot(capability, choice, repo: autopilotRepoShown)
    }

    /// A click on a row of a repo's tab: the cursor goes there.
    func clickAutopilotRow(_ capability: Capability) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        if let index = AutopilotRepoTab.capabilities.firstIndex(of: capability) {
            autopilotBrowser.setRepoRow(index)
        }
    }

    /// The next level of a capability, where it is (`repo`, or the default for every repo when nil).
    private func cycleAutopilot(_ capability: Capability, repo: Repo?) {
        let cell = repo.map { autopilotCell(capability, repo: $0) }
            ?? AutopilotCoverage.global(capability, config: config)
        let current = AutopilotRepoTab.level(of: cell, capability)
        setAutopilot(capability, AutopilotRepoTab.next(after: current, capability), repo: repo)
    }

    // MARK: Keys

    /// The capability under the cursor: Can do's picked card, Where's column.
    var autopilotCapability: Capability {
        switch view {
        case .autopilotWhere: autopilotBrowser.whereCapability
        case .autopilotRepo: autopilotBrowser.repoCapability
        default: autopilotBrowser.capability
        }
    }

    /// Where's rows: the Default for every repo, then each repo.
    var autopilotRowCount: Int { autopilotRepos.count + 1 }

    /// Where's repo under the cursor; nil on the Default row.
    var autopilotWhereRepo: Repo? {
        let repos = autopilotRepos
        let index = autopilotBrowser.row - 1
        return repos.indices.contains(index) ? repos[index] : nil
    }

    /// The repo `y` turns a per-repo capability on in from Can do: the strongest nudge's, else the first repo where it
    /// is off.
    func autopilotHere(_ capability: Capability) -> Repo? {
        guard capability.scope == .perRepo else { return nil }
        let repos = autopilotRepos
        if let slug = AutopilotNudges.best(capability, in: autopilotNudges)?.repo,
           let repo = repos.first(where: { $0.slug == slug }),
           autopilotCell(capability, repo: repo).state != .on
        {
            return repo
        }
        return repos.first { autopilotCell(capability, repo: $0).state == .off }
            ?? repos.first { autopilotCell(capability, repo: $0).state == .ask }
    }

    func performAutopilot(_ command: CommandInvocation) {
        let browser = autopilotBrowser
        switch command.name {
        case "view.autopilot", "view.watch":
            if let name = command.arguments.first, let capability = Capability(rawValue: name) {
                browser.pick(capability)
                if let index = AutopilotRepoTab.capabilities.firstIndex(of: capability) { browser.setRepoRow(index) }
            }
            openAutopilotTab()
        case "autopilot.cando":
            if let name = command.arguments.first, let capability = Capability(rawValue: name) {
                browser.pick(capability)
            } else if view == .autopilotWhere {
                browser.pick(browser.whereCapability)
            } else if view == .autopilotRepo {
                browser.pick(browser.repoCapability)
            }
            browse.configure(config.browse, viewer: github.viewer)
            view = .autopilot
        case "autopilot.where":
            if view == .autopilot { browser.pick(browser.capability) }
            browse.configure(config.browse, viewer: github.viewer)
            // Where is the tab at the widest scope: every checkout.
            if autopilotRepoShown != nil || browse.scope != nil { browse.go(to: nil) }
            view = .autopilotWhere
        case "autopilot.now": openAutopilotQuery(.running)
        case "autopilot.stalled": openAutopilotQuery(.stalled)
        case "autopilot.done":
            // `all` (the rail's Done this week) starts the week again, unnarrowed.
            if command.arguments.first == "all" { browser.doneRepo = nil }
            if let name = command.arguments.first { browser.doneCapability = Capability(rawValue: name) }
            browser.setDoneCursor(0, count: autopilotDoneLines.count)
            browse.configure(config.browse, viewer: github.viewer)
            view = .autopilotDone
            browse.reading = false
        case "autopilot.move":
            let direction = command.arguments.first ?? "j"
            for _ in 0 ..< max(command.count ?? 1, 1) {
                if view == .autopilotWhere {
                    browser.moveCell(direction, rows: autopilotRowCount)
                } else if view == .autopilotRepo {
                    browser.moveRepoRow(direction)
                } else {
                    browser.moveCard(direction)
                }
            }
        case "autopilot.on", "autopilot.ask", "autopilot.off":
            let choice: AutopilotSwitch.Choice = command.name == "autopilot.on" ? .on
                : command.name == "autopilot.ask" ? .ask : .off
            switchAutopilot(choice, arguments: command.arguments)
        case "autopilot.everywhere": switchAutopilotEverywhere()
        case "autopilot.open": openAutopilot()
        case "autopilot.settings":
            perform(CommandInvocation(name: "settings.open", arguments: [autopilotCapability.settingsPage]))
        case "autopilot.what":
            let all = Capability.allCases
            if let name = command.arguments.first {
                browser.doneCapability = Capability(rawValue: name)
            } else if let current = browser.doneCapability, let index = all.firstIndex(of: current) {
                browser.doneCapability = index + 1 < all.count ? all[index + 1] : nil
            } else {
                browser.doneCapability = all.first
            }
            browser.setDoneCursor(0, count: autopilotDoneLines.count)
            flash = "Done: \(browser.doneCapability?.title ?? "everything")"
        case "autopilot.repo":
            let repos = AutopilotDone.repoCounts(autopilotWeek).keys.sorted()
            if let name = command.arguments.first {
                browser.doneRepo = repos.first { $0 == name || $0.hasSuffix("/\(name)") }
            } else if let current = browser.doneRepo, let index = repos.firstIndex(of: current) {
                browser.doneRepo = index + 1 < repos.count ? repos[index + 1] : nil
            } else {
                browser.doneRepo = repos.first
            }
            browser.setDoneCursor(0, count: autopilotDoneLines.count)
            flash = "Done: \(browser.doneRepo ?? "every repo")"
        default: break
        }
    }

    /// `y` `a` `x`: on Where the cell under the cursor (the Default row sets every repo's default); on a repo's tab the
    /// row under the cursor; on Can do the picked card, in the repo its nudge names (else the first where it is off)
    /// for a per-repo one.
    private func switchAutopilot(_ choice: AutopilotSwitch.Choice, arguments: [String]) {
        let capability = arguments.first.flatMap(Capability.init(rawValue:)) ?? autopilotCapability
        // On Can do a per-repo one is turned on where it would help; off and ask first are per repo, on Where.
        if view == .autopilot, choice != .on, capability.scope == .perRepo, arguments.count < 2 {
            return flash = "\(capability.title) is set per repo: \(keyText(for: "autopilot.where", in: "autopilot")) "
                + "shows each repo, where a x set it"
        }
        let named = arguments.dropFirst().first.flatMap { name in
            autopilotRepos.first { $0.slug == name || $0.name == name }
        }
        guard capability.scope == .perRepo else { return setAutopilot(capability, choice, repo: nil) }
        switch view {
        case .autopilotWhere: setAutopilot(capability, choice, repo: named ?? autopilotWhereRepo)
        case .autopilotRepo: setAutopilot(capability, choice, repo: named ?? autopilotRepoShown)
        default:
            guard let repo = named ?? autopilotHere(capability) else {
                return flash = choice == .on ? "\(capability.title) is on in every repo" : "no repo to change"
            }
            setAutopilot(capability, choice, repo: repo)
        }
    }

    /// Writes one capability's level in `repo` (nil: the default every repo inherits, or the one setting of a
    /// capability that is set once) to config.toml and says what changed.
    func setAutopilot(_ capability: Capability, _ choice: AutopilotSwitch.Choice, repo: Repo?) {
        do {
            let writes = try AutopilotSwitch.writes(
                capability, choice, repo: capability.scope == .perRepo ? repo : nil, config: config,
                facts: repo.flatMap { autopilotFacts[$0.slug] } ?? AutopilotRepoFacts()
            )
            writeAutopilot(writes)
            let word = choice == .on ? "on" : choice == .ask ? "asks first" : "off"
            let place = capability.scope == .perRepo ? repo.map { " in \($0.name)" } ?? " by default" : ""
            flash = "\(capability.title) \(word)" + place
        } catch let AutopilotSwitch.Refusal.noChoice(why) {
            flash = why
        } catch {}
    }

    private func switchAutopilotEverywhere() {
        let capability = autopilotCapability
        do {
            try writeAutopilot(AutopilotSwitch.everywhere(capability, config: config, facts: autopilotFacts))
            flash = capability.scope == .perRepo ? "\(capability.title) on in every repo" : "\(capability.title) on"
        } catch let AutopilotSwitch.Refusal.noChoice(why) {
            flash = why
        } catch {}
    }

    /// `↩`: Can do shows what the card did; Where opens the repo's tab; Now reads the PR; Done opens its PR or
    /// session.
    private func openAutopilot() {
        switch view {
        case .autopilot:
            perform(CommandInvocation(name: "autopilot.done", arguments: [autopilotBrowser.capability.rawValue]))
        case .autopilotWhere:
            guard let repo = autopilotWhereRepo else { return }
            browse.go(to: .repo(repo))
            view = .autopilotRepo
        case .autopilotRepo:
            // What the row did here this week: Done, narrowed to the capability and the repo.
            let capability = autopilotBrowser.repoCapability
            autopilotBrowser.doneRepo = autopilotRepoShown?.slug
            perform(CommandInvocation(name: "autopilot.done", arguments: [capability.rawValue]))
        case .watch:
            perform(CommandInvocation(name: "open.reader"))
        case .autopilotDone:
            guard let entry = autopilotDoneSelected else { return }
            if entry.ref != nil {
                perform(CommandInvocation(name: "open.reader"))
            } else if let id = entry.session, sessions.contains(where: { $0.id == id }) {
                view = .sessions
                select(sessionID: id)
            } else if entry.capability == .goals {
                perform(CommandInvocation(name: "view.goals"))
            } else if entry.capability == .summaries {
                perform(CommandInvocation(name: "history.ledger"))
            }
        default: break
        }
    }
}
