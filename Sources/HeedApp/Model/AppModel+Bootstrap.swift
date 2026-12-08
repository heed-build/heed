import AppKit
import HeedCore

/// A session that starts on a repo that is not cloned yet. Start work does not wait for the clone: the session exists
/// at once, its getting-ready card begins with Clone and Worktree steps (`BootstrapJob`), and the agent starts, as
/// after any first run, when the steps end. The decisions are in HeedCore (`BootstrapPlanner`, `ToolchainPlan`,
/// `CloneRunner`); this is the glue that puts them on the card.
extension AppModel {
    // MARK: Start

    /// The session, made before any of its repos or worktrees exist: its one pane stands in a folder that is there,
    /// the card on it, and the steps run behind. In a fixture or the tutor the steps are fake and do no IO.
    func startWithClones(_ plan: StartWorkPlan) {
        let fake = isFixture || tutor != nil
        let directory = fake ? NSHomeDirectory() : BootstrapPlanner.safeDirectory(
            for: plan.clones, exists: { FileManager.default.fileExists(atPath: $0) }
        )
        let typed = plan.prompt
        let (pending, paneID) = StartWork.pendingChanges(plan, directory: directory, now: Date())
        var changes = pending
        adoptPromptLinks(typed, in: &changes)
        commit(changes)
        recordStartOutcome()
        startWork = nil
        view = .sessions
        select(sessionID: plan.sessionID)
        if let session = sessions.first(where: { $0.id == plan.sessionID }) { personaStarted(session) }
        focusPane(paneID)
        guard let first = plan.repos.first else { return }
        let steps = BootstrapPlanner.steps(
            specs: plan.clones, repos: plan.repos.map(\.repo), branch: plan.name
        )
        toolchainRuns[paneID] = ToolchainRun(
            sessionID: plan.sessionID, paneID: paneID, repo: first.repo, branch: plan.name,
            agent: plan.agent?.name ?? "shell", main: first.path, worktree: directory,
            plan: ToolchainPlan(steps: steps), phase: .running
        )
        toolchainStart[paneID] = plan
        updateScope()
        let model = self
        let commands: BootstrapJob.Commands = fake
            ? .fake(settings: settings) : .live(settings: settings, hosts: config.hosts)
        let job = BootstrapJob(start: plan, plan: ToolchainPlan(steps: steps), commands: commands) { snapshot in
            Task { @MainActor in model.bootstrapChanged(paneID, snapshot) }
        }
        bootstrapJobs[paneID] = job
        flash = "started \(plan.name): cloning \(plan.clones.map(\.repo.slug).joined(separator: ", ")) first"
        Task { await job.run() }
    }

    /// The PRs and issues the prompt names belong to the new session.
    func adoptPromptLinks(_ typed: String, in changes: inout [DomainChange]) {
        guard let index = changes.firstIndex(where: { if case .sessionUpserted = $0 { true } else { false } }),
              case var .sessionUpserted(session) = changes[index]
        else { return }
        let taken = Set(PromptLink.links(in: typed).compactMap { link -> PullRef? in
            guard case let .pull(pull) = link.ref else { return nil }
            return PullOwnership.isTaken(
                pull, besides: session, in: sessions, pull: github.pull(pull), worktrees: worktrees
            ) ? pull : nil
        })
        PromptLink.adopt(typed, into: &session, taken: taken)
        changes[index] = .sessionUpserted(session)
    }

    // MARK: The steps move

    /// A step of the job changed: the card shows it, a clone that arrived joins Repos, and when the last worktree is
    /// made the session finishes.
    private func bootstrapChanged(_ paneID: String, _ snapshot: BootstrapJob.Snapshot) {
        guard var run = toolchainRuns[paneID], snapshot.sequence > (bootstrapSequence[paneID] ?? 0) else { return }
        bootstrapSequence[paneID] = snapshot.sequence
        let before = run.plan
        run.plan = run.plan.replacingBootstrap(with: snapshot.plan)
        run.lastProgress = Date()
        toolchainRuns[paneID] = run
        updateScope()
        if !(isFixture || tutor != nil) {
            for record in snapshot.arrived {
                Task { _ = await adoptRepo(at: record.path) }
            }
        }
        for step in run.plan.bootstrapSteps where step.state.isFailed && before.state(step.id)?.isFailed != true {
            post("\(run.repo.name): \(step.title)", severity: .warn, source: "toolchain")
        }
        if snapshot.plan.bootstrapComplete, bootstrapFinishing.insert(paneID).inserted { finishBootstrap(paneID) }
    }

    /// Every clone and worktree is there: the session's panes, worktrees and setup are made as for any session, the
    /// pane that held the card keeps its id (its directory moves to the worktree), and the toolchain's steps follow
    /// on the same card, then the agent.
    private func finishBootstrap(_ paneID: String) {
        guard let job = bootstrapJobs[paneID], var start = toolchainStart[paneID],
              let run = toolchainRuns[paneID] else { return }
        let fake = isFixture || tutor != nil
        let hosts = config.hosts
        Task {
            let records = await job.repoRecords
            let worktrees = await job.worktrees
            start.repos = records
            start.clones = []
            do {
                let toolchain = fake ? nil : await prepareToolchain(for: start)
                var runSettings = settings
                if toolchain != nil, let record = start.repos.first { runSettings.setup.repos[record.repo.slug] = [] }
                var changes: [DomainChange] = if fake {
                    fakeFinalChanges(start, worktrees: worktrees, agentPane: paneID, hosts: hosts)
                } else {
                    try await StartWork.changes(
                        for: start, worktrees: worktrees, settings: runSettings, now: Date(), agentPane: paneID
                    )
                }
                // The session is the one already on screen: it gains its worktrees, nothing else of it is replaced.
                if let index = changes.firstIndex(where: { if case .sessionUpserted = $0 { true } else { false } }),
                   case let .sessionUpserted(made) = changes[index],
                   var existing = sessions.first(where: { $0.id == start.sessionID })
                {
                    existing.worktreePaths = made.worktreePaths
                    existing.activity = made.activity
                    existing.record("worktree ready")
                    changes[index] = .sessionUpserted(existing)
                }
                await deliverHowWeWork(forNew: changes, plan: start)
                if start.promotion != nil { rememberHeedTyped(start.prompt, forNew: changes) }
                for case let .layoutChanged(_, layout) in changes {
                    for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                        if toolchain != nil, pane.role == .agent { continue }
                        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                    }
                }
                commit(changes)
                bootstrapJobs[paneID] = nil
                bootstrapSequence[paneID] = nil
                bootstrapFinishing.remove(paneID)
                guard var card = toolchainRuns[paneID] else { return }
                toolchainStart[paneID] = StartWork.told(of: worktrees, in: start)
                if let toolchain, let record = records.first {
                    card.main = record.path
                    card.worktree = worktrees.first?.path ?? card.worktree
                    card.plan.steps = card.plan.bootstrapSteps + toolchain.steps
                    card.plan.claude = toolchain.claude
                    card.plan.mise = toolchain.mise
                    card.plan.asksTrust = toolchain.asksTrust
                    card.plan.preview = toolchain.preview
                    card.plan.fingerprint = toolchain.fingerprint
                    card.plan.external = toolchain.external
                    card.plan.heldSteps = toolchain.heldSteps
                    card.phase = toolchain.asksTrust ? .asking : .running
                    card.lastProgress = Date()
                    toolchainRuns[paneID] = card
                    updateScope()
                    if toolchain.external != nil {
                        holdToolchain(paneID)
                    } else if !toolchain.asksTrust { runToolchain(paneID, trust: true) }
                } else {
                    toolchainRuns[paneID] = nil
                    toolchainStart[paneID] = nil
                    updateScope()
                    enterToolchainInsert(card)
                }
                proposeSetup(for: start.repos)
                if let promotion = start.promotion { finishPromotion(promotion, into: start) }
                flash = "\(start.name): ready in \(Paths.abbreviate(worktrees.first?.path ?? ""))"
            } catch {
                // The worktree could not be made after all: the step says so, with Retry.
                bootstrapFinishing.remove(paneID)
                var card = run
                card.plan.set(.worktree(start.repos.first?.repo.slug ?? ""), .failed(ToolchainFailure(
                    command: "git worktree add -b \(start.name)", reason: "\(error)"
                )))
                toolchainRuns[paneID] = card
                updateScope()
            }
        }
    }

    /// The fixture's and the tutor's last step: the session's layout in worktrees that were never made.
    private func fakeFinalChanges(
        _ plan: StartWorkPlan, worktrees made: [Worktree], agentPane: String, hosts _: [String: HostConfig]
    ) -> [DomainChange] {
        guard var session = sessions.first(where: { $0.id == plan.sessionID }) else { return [] }
        session.worktreePaths = made.map(\.path)
        let layout = StartWork.layout(for: plan, session: session, worktrees: made, agentPane: agentPane)
        return [.sessionUpserted(session), .layoutChanged(session: session.id, layout)]
    }

    // MARK: The card's buttons

    /// The bootstrap job a card waits on, with its failed step.
    private func bootstrapCard(_ run: ToolchainRun) -> (job: BootstrapJob, failed: [ToolchainStepID])? {
        guard let job = bootstrapJobs[run.paneID] else { return nil }
        return (job, run.plan.bootstrapSteps.filter { $0.state.isFailed }.map(\.id))
    }

    /// Retry on a failed clone or worktree: the step goes again, the others carry on.
    func retryBootstrap(_ run: ToolchainRun) -> Bool {
        guard let (job, failed) = bootstrapCard(run), !failed.isEmpty else { return false }
        Task { for id in failed {
            await job.retry(id)
        } }
        return true
    }

    /// `e` and Change folder…: a failed clone goes into another folder, picked on the Mac's own panel.
    func chooseCloneFolder(_ run: ToolchainRun) {
        guard let (job, failed) = bootstrapCard(run), let id = failed.first(where: {
            if case .clone = $0 { true } else { false }
        }) else { return flash = "no failed clone to place elsewhere" }
        guard !(isFixture || tutor != nil) else { return flash = "fixture: no IO" }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Clone here"
        if case let .clone(slug) = id { panel.message = "Clone \(slug) into which folder?" }
        panel.directoryURL = URL(fileURLWithPath: Paths.expand(cloneRoot(.local)))
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { await job.change(id, toFolder: url.path) }
        }
    }

    /// `C` and Cancel session: what runs stops (git too), the clone folders heed started and the worktrees it made go,
    /// and the session with them. A folder that was there before, and a repo that was cloned and is a good one, stay.
    func cancelBootstrapSession(_ run: ToolchainRun) {
        guard let job = bootstrapJobs[run.paneID] else { return flash = "nothing is being cloned" }
        let paneID = run.paneID
        flash = "cancelling \(run.branch)…"
        Task {
            await job.cancel()
            bootstrapJobs[paneID] = nil
            bootstrapSequence[paneID] = nil
            bootstrapFinishing.remove(paneID)
            toolchainRuns[paneID] = nil
            toolchainStart[paneID] = nil
            let panes = layouts[run.sessionID]?.tabs.flatMap(\.tree.panes) ?? []
            if !isFixture { removeSessionFiles(run.sessionID) }
            commit(.sessionRemoved(run.sessionID))
            for pane in panes {
                TerminalSurfaces.shared.close(paneID: pane.id)
            }
            clampCursor()
            updateScope()
            flash = "cancelled \(run.branch): nothing is left of it"
        }
    }

    // MARK: Closing

    /// The session closes (or is deleted) while its repos are still being cloned: the job stops and removes what it
    /// made, and the card goes.
    func stopBootstrap(of sessionID: String) {
        guard let (paneID, _) = toolchainRuns
            .first(where: { $0.value.sessionID == sessionID && bootstrapJobs[$0.key] != nil })
            .map({ ($0.key, $0.value) }), let job = bootstrapJobs[paneID] else { return }
        bootstrapJobs[paneID] = nil
        bootstrapSequence[paneID] = nil
        bootstrapFinishing.remove(paneID)
        toolchainRuns[paneID] = nil
        toolchainStart[paneID] = nil
        Task { await job.cancel() }
    }

    /// The app quits: no git is left running, and no half a clone.
    func cancelAllBootstraps() async {
        let jobs = Array(bootstrapJobs.values)
        bootstrapJobs = [:]
        for job in jobs {
            await job.cancel()
        }
    }
}
