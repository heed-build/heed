import AppKit
import HeedCore
import Network

/// One getting-ready card: the steps of a new session's first run, waiting behind the agent's pane.
struct ToolchainRun: Equatable {
    enum Phase: Equatable {
        /// Trust is still to answer (a repo that did not come through Add repo).
        case asking
        case running
        /// Every step ended. With a failed step the card stays, the agent already running behind it.
        case finished
    }

    var sessionID: String
    var paneID: String
    var repo: Repo
    var branch: String
    var agent: String
    /// The main checkout, where trust and tools go; and the new worktree, where packages go.
    var main: String
    var worktree: String
    var plan: ToolchainPlan
    var phase: Phase
    /// The steps whose command and output are open (Show output).
    var outputOpen: Set<ToolchainStepID> = []
    /// The agent's pane has started: the card is over it, and goes with Close.
    var agentStarted = false
    /// The last time a step started or ended: the card offers Start now when this is old, and gives up on it later.
    var lastProgress = Date()
    /// The card has waited long enough to say so and offer Start now prominently.
    var slow = false
    /// The run was cut short (Start now, or the cap): what had not finished was skipped and the agent told.
    var cutShort = false

    /// The session's worktrees are not made yet: the card holds clone and worktree steps that have not all passed. The
    /// agent cannot start, and Start now has nothing to start it in.
    var bootstrapping: Bool { !plan.bootstrapSteps.isEmpty && !plan.bootstrapComplete }
    /// The clone that failed, for Change folder.
    var failedClone: ToolchainStepID? {
        plan.bootstrapSteps.first { step in
            if case .clone = step.id { step.state.isFailed } else { false }
        }?.id
    }

    var failed: Bool { cutShort || plan.steps.contains { $0.state.isFailed } }
    /// The card has a button to press: an answer to give, a failed step, or setup held back for external work.
    var needsYou: Bool { phase != .finished || failed || plan.external != nil }
}

/// What a repo's Toolchain page shows: the page itself and its tasks by source.
struct ToolchainPageState: Equatable {
    var page: ToolchainPage
    var tasks: [TaskSpec]
}

/// Trust once, install tools once, install packages in each worktree: what a new session waits behind (the first-run
/// card), what Add repo does ahead of time, and the repo's Toolchain page.
extension AppModel {
    // MARK: The store

    var toolchainStore: ToolchainStore {
        get { toolchainStoreLoaded ?? ToolchainStore.load() }
        set {
            toolchainStoreLoaded = newValue
            guard !isFixture, !ShotMode.active else { return }
            let store = newValue
            Task.detached { store.save() }
        }
    }

    // MARK: A new session's first run

    /// The steps a session in `plan`'s repo has to wait for, or nil: no card for a shell, a chat, a host, a repo
    /// that is not on this Mac, or one with nothing left to do.
    func prepareToolchain(for plan: StartWorkPlan) async -> ToolchainPlan? {
        guard !isFixture, tutor == nil, plan.chat == nil, plan.autostart, let agent = plan.agent,
              plan.location.isLocal, let record = plan.repos.first, record.location.isLocal,
              record.path != NSHomeDirectory()
        else { return nil }
        await toolchainAddTasks[record.path]?.value
        let facts = await ToolchainReader.facts(
            root: record.path, repo: record.repo, agent: agent.name, rules: settings.setup
        )
        // Work from an external contributor (Browse): the setup is planned, then held back (`ToolchainPlan.heldBack`).
        var toolchain = ToolchainPlan.make(
            facts: facts, record: toolchainStore[record.path], offerTrust: settings.offerTrust,
            install: settings.installPerWorktree, switches: nil, external: plan.external
        )
        guard !toolchain.isEmpty else { return nil }
        if toolchain.asksTrust {
            let (path, claude, mise) = (record.path, toolchain.claude, toolchain.mise)
            toolchain.preview = await Task.detached {
                TrustPreview.read(root: path, claude: claude, mise: mise)
            }.value
        }
        return toolchain
    }

    /// Shows the card for the session `changes` made, and starts its steps (or asks first).
    func beginToolchain(_ plan: ToolchainPlan, for start: StartWorkPlan, changes: [DomainChange]) {
        guard let record = start.repos.first, let agent = start.agent else { return }
        var session: Session?
        var layout: SessionLayout?
        for change in changes {
            if case let .sessionUpserted(made) = change { session = made }
            if case let .layoutChanged(_, made) = change { layout = made }
        }
        guard let session, let worktree = session.worktreePaths.first,
              let pane = layout?.tabs.flatMap(\.tree.panes).first(where: { $0.role == .agent })
        else { return }
        let run = ToolchainRun(
            sessionID: session.id, paneID: pane.id, repo: record.repo, branch: start.name, agent: agent.name,
            main: record.path, worktree: worktree, plan: plan, phase: plan.asksTrust ? .asking : .running
        )
        toolchainRuns[pane.id] = run
        toolchainStart[pane.id] = start
        updateScope()
        if plan.external != nil { return holdToolchain(pane.id) }
        if !plan.asksTrust { runToolchain(pane.id, trust: true) }
    }

    /// A session that came back (a reopen, a recreated worktree) from an external contributor's work: its agent resumes
    /// as before, and the strip over it says what setup stays skipped, with Run anyway… to choose
    /// (`ToolchainPlan.reopened`).
    /// A session of your own work gets no strip, as before.
    func offerHeldToolchain(for session: Session) async {
        guard !isFixture, tutor == nil, session.origin != nil, !session.isChat, session.location.isLocal,
              let repo = session.repos.first,
              let record = repos.first(where: { $0.repo == repo && $0.location.isLocal }),
              let worktree = session.worktreePaths.first,
              let layout = layouts[session.id],
              let pane = layout.tabs.flatMap(\.tree.panes).first(where: { $0.role == .agent })
        else { return }
        await toolchainAddTasks[record.path]?.value
        let facts = await ToolchainReader.facts(
            root: record.path, repo: record.repo, agent: session.agent, rules: settings.setup
        )
        guard let plan = ToolchainPlan.reopened(
            facts: facts, record: toolchainStore[record.path], offerTrust: settings.offerTrust,
            install: settings.installPerWorktree, origin: session.origin
        ) else { return }
        var run = ToolchainRun(
            sessionID: session.id, paneID: pane.id, repo: repo, branch: session.branch, agent: session.agent,
            main: record.path, worktree: worktree, plan: plan, phase: .finished
        )
        // The agent was resumed by the reopen itself: only the card is new.
        run.agentStarted = true
        toolchainRuns[pane.id] = run
        updateScope()
    }

    /// Work from an external contributor: none of the setup runs. The agent starts at once, told nothing was
    /// installed and not to install; the card stays over it saying what was skipped and why, with Run anyway….
    func holdToolchain(_ paneID: String) {
        guard var run = toolchainRuns[paneID] else { return }
        run.phase = .finished
        startToolchainAgent(&run)
        run.agentStarted = true
        toolchainRuns[paneID] = run
        updateScope()
    }

    /// Run anyway…: asks, naming what will run and whose code it is; the answer no (or ⎋) leaves it skipped.
    private func askToRunHeld(_ run: ToolchainRun) {
        guard let work = run.plan.external else { return flash = "nothing was held back here" }
        guard run.phase == .finished else { return flash = "still getting ready" }
        let paneID = run.paneID
        let commands = run.plan.heldSteps.flatMap(\.commands)
        ask(Confirmation(
            title: "Run the setup anyway?",
            lines: ["This runs the repository's install and setup commands on code written by \(work.who). Continue?"]
                + commands.map { "  \($0)" },
            accept: "Run anyway", cancel: "Keep skipped", destructive: false,
            action: { [weak self] in self?.runHeldToolchain(paneID) }
        ))
    }

    /// What Run anyway runs once it was confirmed: the held steps, and the files `.worktreeinclude` names. The agent
    /// is running already and was told nothing was installed; it is not told again.
    private func runHeldToolchain(_ paneID: String) {
        guard var run = toolchainRuns[paneID], run.plan.external != nil else { return }
        let released = run.plan.released()
        run.plan = released
        run.phase = .running
        run.lastProgress = Date()
        toolchainRuns[paneID] = run
        updateScope()
        let (main, worktree) = (run.main, run.worktree)
        let model = self
        Task {
            _ = await WorktreeInclude.copy(from: main, to: worktree)
            let outcome = await ToolchainRunner
                .run(released, main: main, worktree: worktree, trust: true) { id, state in
                    await model.toolchainStepChanged(paneID, id, state)
                }
            guard var after = model.toolchainRuns[paneID] else { return }
            for step in outcome.plan.steps {
                after.plan.set(step.id, step.state)
            }
            after.phase = .finished
            model.toolchainRuns[paneID] = after
            model.recordToolchain(outcome, repo: after.repo, main: after.main, asked: .trusted)
            model.updateScope()
            if after.failed {
                model.postToolchainFailures(after)
            } else {
                model.post(
                    "\(after.repo.name): the setup ran because you asked; the agent was told nothing was installed, "
                        + "so say so",
                    severity: .info, source: "toolchain"
                )
            }
        }
    }

    /// Runs the steps, then lets the agent start whatever happened.
    func runToolchain(_ paneID: String, trust: Bool) {
        guard var run = toolchainRuns[paneID] else { return }
        run.phase = .running
        toolchainRuns[paneID] = run
        updateScope()
        let plan = run.plan
        let (main, worktree) = (run.main, run.worktree)
        let model = self
        run.lastProgress = Date()
        toolchainRuns[paneID] = run
        let task = Task {
            let outcome = await ToolchainRunner.run(plan, main: main, worktree: worktree, trust: trust) { id, state in
                await model.toolchainStepChanged(paneID, id, state)
            }
            model.toolchainFinished(paneID, outcome, trust: trust)
        }
        toolchainTasks[paneID] = task
        watchToolchain(paneID, trust: trust)
    }

    private func toolchainStepChanged(_ paneID: String, _ id: ToolchainStepID, _ state: ToolchainState) {
        toolchainRuns[paneID]?.plan.set(id, state)
        toolchainRuns[paneID]?.lastProgress = Date()
        toolchainRuns[paneID]?.slow = false
    }

    /// Nothing in the card waits for ever: after `ToolchainWait.offerAfter` seconds without a step starting or ending
    /// it offers Start now prominently, and after `giveUpAfter` it starts the agent itself.
    private func watchToolchain(_ paneID: String, trust: Bool) {
        let model = self
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let run = model.toolchainRuns[paneID], run.phase == .running else { return }
                switch ToolchainWait.stage(sinceProgress: Date().timeIntervalSince(run.lastProgress)) {
                case .quiet: break
                case .offer: model.toolchainRuns[paneID]?.slow = true
                case .giveUp:
                    model.startToolchainNow(paneID, trust: trust)
                    return
                }
            }
        }
    }

    /// Start now (`toolchain.start`, ↩), and the cap: stops what is running, skips what did not finish and starts the
    /// agent, told which steps did not run. The card stays over the agent until it is closed.
    func startToolchainNow(_ paneID: String, trust _: Bool = false) {
        guard var run = toolchainRuns[paneID], run.phase != .finished else { return }
        guard !run.bootstrapping else {
            return flash = "the agent starts once \(run.repo.name) is cloned and its worktree is made"
        }
        toolchainTasks[paneID]?.cancel()
        toolchainTasks[paneID] = nil
        run.plan.abandon()
        run.phase = .finished
        run.cutShort = true
        startToolchainAgent(&run)
        run.agentStarted = true
        toolchainRuns[paneID] = run
        updateScope()
        flash = "\(run.repo.name): started without waiting; the agent was told what did not run"
    }

    private func toolchainFinished(_ paneID: String, _ outcome: ToolchainRunner.Outcome, trust: Bool) {
        // Cut short already (Start now, the cap): the agent started, and the outcome of what was cancelled is moot.
        guard var run = toolchainRuns[paneID], run.phase != .finished else { return }
        toolchainTasks[paneID] = nil
        run.plan = outcome.plan
        run.phase = .finished
        recordToolchain(outcome, repo: run.repo, main: run.main, asked: trust ? .trusted : .declined)
        // The agent starts whatever happened, told what did not run.
        let finish = ToolchainFinish.decide(plan: run.plan, cutShort: run.cutShort)
        startToolchainAgent(&run)
        if finish.keepsCard {
            run.agentStarted = true
            toolchainRuns[paneID] = run
        } else {
            toolchainRuns[paneID] = nil
            toolchainStart[paneID] = nil
            enterToolchainInsert(run)
        }
        updateScope()
        postToolchainFailures(run)
        if run.plan.steps
            .contains(where: { if case let .failed(failure) = $0.state { failure.kind == .offline } else { false } })
        {
            retryWhenOnline(paneID)
        }
    }

    /// Each failed step goes to the message log as a diagnostic: a short line on the card with Details, and in the log
    /// the command, its output and Retry. The agent was told what did not run; this is for you.
    func postToolchainFailures(_ run: ToolchainRun) {
        for step in run.plan.steps {
            guard case let .failed(failure) = step.state else { continue }
            post(
                Diagnostic.toolchain(
                    step: step, failure: failure, repo: run.repo.name,
                    worktree: step.id == .packages ? run.worktree : run.main, paneID: run.paneID
                ),
                severity: .warn, source: "toolchain"
            )
        }
    }

    /// An offline failure is tried once more, quietly, when the network comes back.
    private func retryWhenOnline(_ paneID: String) {
        toolchainMonitor?.cancel()
        let monitor = NWPathMonitor()
        let model = self
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            monitor.cancel()
            Task { @MainActor in
                model.toolchainMonitor = nil
                guard let run = model.toolchainRuns[paneID], run.phase == .finished, run.failed,
                      run.plan.steps.contains(where: {
                          if case let .failed(failure) = $0.state { failure.kind == .offline } else { false }
                      })
                else { return }
                model.performToolchain(CommandInvocation(name: "toolchain.retry"))
            }
        }
        toolchainMonitor = monitor
        monitor.start(queue: DispatchQueue(label: "build.heed.toolchain.network"))
    }

    /// The agent's pane gets its command (the prompt with the note appended when a step did not pass) and starts.
    private func startToolchainAgent(_ run: inout ToolchainRun) {
        guard let start = toolchainStart[run.paneID], let layout = layouts[run.sessionID] else { return }
        var told = start
        if let note = run.plan.note { told.prompt = told.prompt.isEmpty ? note : told.prompt + "\n\n" + note }
        var edited = layout
        for index in edited.tabs.indices {
            edited.tabs[index].tree = edited.tabs[index].tree.updating(run.paneID) { $0.command = told.command }
        }
        commit(.layoutChanged(session: run.sessionID, edited))
        TerminalSurfaces.shared.autostartPanes.insert(run.paneID)
    }

    func enterToolchainInsert(_ run: ToolchainRun) {
        guard currentSession?.id == run.sessionID, view == .sessions else { return }
        if let agent = currentTab?.tree.panes.first(where: { $0.id == run.paneID }) { focusPane(agent.id) }
        enterInsert()
    }

    /// What a finished run kept: the trusts it granted (the Audit log), tools installed, and whether trust was left.
    func recordToolchain(
        _ outcome: ToolchainRunner.Outcome, repo: Repo, main: String, asked: ToolchainAnswer
    ) {
        var store = toolchainStore
        var record = store[main]
        let now = Date()
        if outcome.claudeTrusted {
            record.claudeTrustedAt = now
            recordTrustGrant(.claudeTrust, path: main, repo: repo.slug)
        }
        if outcome.miseTrusted {
            record.miseTrustedAt = now
            recordTrustGrant(.miseTrust, path: main, repo: repo.slug)
        }
        if outcome.plan.step(.tools)?.state.isFinished == true,
           case .done = outcome.plan.step(.tools)?.state ?? .pending
        {
            record.toolsInstalledAt = now
            record.toolsInstalled = outcome.toolsInstalled
            record.toolsTotal = outcome.toolsTotal
        }
        if outcome.plan.step(.trust) != nil {
            record.trustDeclined = asked == .declined
            record.trustFingerprint = outcome.plan.fingerprint
        }
        store[main] = record
        toolchainStore = store
    }

    enum ToolchainAnswer { case trusted, declined }

    // MARK: The card's answers

    /// The card on screen that has a button to press: the session's, else the only one waiting.
    private var toolchainCard: ToolchainRun? {
        if let id = currentSession?.id, let run = toolchainRuns.values.first(where: { $0.sessionID == id }) {
            return run
        }
        return nil
    }

    func performToolchain(_ command: CommandInvocation) {
        guard let run = toolchainCard else { return flash = "no getting-ready card here" }
        switch command.name {
        case "toolchain.folder": chooseCloneFolder(run)
        case "toolchain.cancel":
            guard run.bootstrapping || run.plan.bootstrapSteps.contains(where: { $0.state.isFailed }) else {
                return flash = "nothing to cancel: the session is made"
            }
            cancelBootstrapSession(run)
        case "toolchain.trust":
            guard run.phase == .asking else { return flash = "nothing to trust: the card is not asking" }
            runToolchain(run.paneID, trust: true)
        case "toolchain.skip":
            if run.phase == .asking { runToolchain(run.paneID, trust: false) } else { startToolchainNow(run.paneID) }
        case "toolchain.start":
            if run.phase == .asking { runToolchain(run.paneID, trust: true) } else { startToolchainNow(run.paneID) }
        case "toolchain.retry": retryToolchain(run)
        case "toolchain.runanyway": askToRunHeld(run)
        case "toolchain.output":
            var open = run.outputOpen
            if open.isEmpty { open = Set(run.plan.steps.map(\.id)) } else { open = [] }
            toolchainRuns[run.paneID]?.outputOpen = open
        case "toolchain.dismiss":
            guard run.phase != .running else { return flash = "still getting ready" }
            guard run.phase == .finished else { return runToolchain(run.paneID, trust: false) }
            toolchainRuns[run.paneID] = nil
            toolchainStart[run.paneID] = nil
            updateScope()
            enterToolchainInsert(run)
        default: break
        }
    }

    /// Show output on one step (a click on its link).
    func toggleToolchainOutput(_ paneID: String, _ step: ToolchainStepID) {
        guard var run = toolchainRuns[paneID] else { return }
        if run.outputOpen.contains(step) { run.outputOpen.remove(step) } else { run.outputOpen.insert(step) }
        toolchainRuns[paneID] = run
    }

    /// Runs a pane's failed steps again (the message log's Retry).
    func retryToolchain(paneID: String) {
        guard let run = toolchainRuns[paneID] else { return say("that first run is gone") }
        retryToolchain(run)
    }

    /// Runs the failed steps again; the agent already started, so what it was told stays, and the card says what
    /// became of the retry.
    private func retryToolchain(_ run: ToolchainRun) {
        if run.bootstrapping, retryBootstrap(run) { return }
        guard run.phase == .finished, run.failed else { return flash = "no failed step to run again" }
        var retry = run.plan
        retry.steps = run.plan.steps.filter { $0.id.isSetup && $0.state.isFailed }.map { ToolchainStep(
            $0.id,
            commands: $0.commands
        ) }
        retry.claude = run.plan.claude
        retry.mise = run.plan.mise
        var next = run
        for step in retry.steps {
            next.plan.set(step.id, .pending)
        }
        next.phase = .running
        toolchainRuns[run.paneID] = next
        updateScope()
        let (main, worktree, paneID) = (run.main, run.worktree, run.paneID)
        let model = self
        Task {
            let outcome = await ToolchainRunner.run(retry, main: main, worktree: worktree, trust: true) { id, state in
                await model.toolchainStepChanged(paneID, id, state)
            }
            guard var after = model.toolchainRuns[paneID] else { return }
            for step in outcome.plan.steps {
                after.plan.set(step.id, step.state)
            }
            after.phase = .finished
            model.toolchainRuns[paneID] = after
            model.recordToolchain(outcome, repo: after.repo, main: after.main, asked: .trusted)
            model.updateScope()
            if after.failed {
                model.postToolchainFailures(after)
            } else {
                model.post(
                    "\(after.repo.name): the step passed; the agent was told it did not run", severity: .info,
                    source: "toolchain"
                )
            }
        }
    }

    /// The key scope while a card waits on you.
    var toolchainScope: String? {
        view == .sessions && toolchainCard?.needsYou == true ? "sessionstoolchain" : nil
    }

    // MARK: Add repo: get it ready

    /// What Add repo's three switches ask of a repo just added: trust in the main checkout and the first tool install.
    /// Runs off the main actor; a session started meanwhile waits for it.
    func getRepoReady(_ repos: [Repo], switches: ToolchainSwitches) {
        guard !isFixture, tutor == nil, switches.claude || switches.mise || switches.tools else { return }
        for repo in repos {
            guard let record = self.repos.first(where: { $0.repo == repo && $0.location.isLocal }),
                  record.path != NSHomeDirectory()
            else { continue }
            let path = record.path
            let rules = settings.setup
            let offer = settings.offerTrust
            toolchainAddTasks[path] = Task { [weak self] in
                let facts = await ToolchainReader.facts(root: path, repo: repo, agent: "claude", rules: rules)
                guard let self else { return }
                var plan = ToolchainPlan.make(
                    facts: facts, record: toolchainStore[path], offerTrust: offer, install: false, switches: switches
                )
                // Packages belong to a worktree: not here.
                plan.steps.removeAll { $0.id == .packages }
                if !plan.isEmpty {
                    flash = "getting \(repo.name) ready…"
                    let outcome = await ToolchainRunner.run(plan, main: path, worktree: path, trust: true) { _, _ in }
                    recordToolchain(outcome, repo: repo, main: path, asked: .trusted)
                    toolchainPages[repo.slug] = nil
                    flash = outcome.plan.steps.contains { $0.state.isFailed }
                        ? "\(repo.name): a step did not pass (T shows the Toolchain page)" : "\(repo.name) is ready"
                } else if !(switches.claude && switches.mise) {
                    // Switched off: remembered as declined, so the first session does not ask again.
                    var store = toolchainStore
                    store[path].trustDeclined = true
                    store[path].trustFingerprint = facts.fingerprint
                    toolchainStore = store
                }
                toolchainAddTasks[path] = nil
            }
        }
    }

    // MARK: The Toolchain page

    /// `repo.toolchain` (`T` on the Worktrees tab): the page for the repo Browse is on or the row's, again to leave.
    func openToolchain(_ argument: String? = nil) {
        if toolchainPageRepo != nil, argument == nil {
            toolchainPageRepo = nil
            return
        }
        let target: Repo? = {
            if let argument,
               let known = repos.map(\.repo).first(where: { $0.slug == argument || $0.name == argument })
            {
                return known
            }
            if let picked = pickedRepo { return picked }
            return reposUnderCursor.first
        }()
        guard let repo = target else { return flash = "which repo? pick one in the rail first" }
        guard let record = repos.first(where: { $0.repo == repo && $0.location.isLocal }) else {
            return flash = "\(repo.name) is not on this Mac: the Toolchain page reads a local checkout"
        }
        if view != .repos { openBrowseTab("worktrees") }
        toolchainPageRepo = repo
        loadToolchainPage(for: record)
    }

    func closeToolchainPage() { toolchainPageRepo = nil }

    /// Reads the page off the main actor (the checkout's files, mise's own answer, the tasks).
    func loadToolchainPage(for record: RepoRecord) {
        guard !isFixture, tutor == nil else { return }
        let rules = settings.setup
        let install = settings.installPerWorktree
        let stored = toolchainStore[record.path]
        let slug = record.repo.slug
        Task { [weak self] in
            let files = await SetupDetection.files(at: record.path)
            let facts = await ToolchainReader.facts(
                root: record.path, repo: record.repo, agent: nil, rules: rules, files: files
            )
            let state = facts.hasMise ? await MiseCLI.trustState(record.path) : .unknown
            let page = ToolchainPage.make(
                files: files, facts: facts, record: stored, install: install, mise: state
            )
            let tasks = await TaskDiscovery.discover(at: record.path).tasks
            self?.toolchainPages[slug] = ToolchainPageState(page: page, tasks: tasks)
        }
    }

    /// The per-worktree install switch on the page: `[worktrees] install_per_worktree`.
    func setInstallPerWorktree(_ on: Bool) {
        setConfig(["worktrees", "install_per_worktree"], .bool(on))
        flash = on ? "new worktrees install their packages" : "new worktrees skip the package install"
    }
}

// MARK: Fixtures for the docs' screenshots

extension AppModel {
    /// The card over the current session's agent pane, as the docs' shots show it: `asking`, `running` or `failed`.
    func showToolchainCard(_ kind: String) {
        guard let session = currentSession, let layout = layouts[session.id],
              let pane = layout.tabs.flatMap(\.tree.panes).first(where: { $0.role == .agent })
        else { return }
        if kind.hasPrefix("clone") { return showCloneCard(kind, session: session, pane: pane) }
        var plan = ToolchainPlan(steps: [
            ToolchainStep(.trust, commands: ["mise trust"]),
            ToolchainStep(.tools, commands: ["mise install"]),
            ToolchainStep(.packages, commands: ["pnpm install"]),
        ])
        plan.mise = true
        var phase = ToolchainRun.Phase.running
        var started = false
        switch kind {
        case "asking":
            plan.asksTrust = true
            plan.preview.miseEnv = ["DOCS_ENV", "NODE_OPTIONS", "PORT"]
            plan.preview.miseHooks = ["postinstall: pnpm run prepare"]
            plan.preview.miseRuns = []
            plan.steps = [plan.steps[0]]
            phase = .asking
        case "external":
            plan = plan.heldBack(by: ExternalWork(logins: ["@new-contributor"]))
            phase = .finished
            started = true
        case "failed":
            plan.set(.trust, .done(nil))
            plan.set(.tools, .done("6 of 6"))
            plan.set(.packages, .failed(ToolchainFailure(
                command: "pnpm install", status: 1, reason: "exit 1",
                output: "ERR_PNPM_FETCH_404  GET https://registry.npmjs.org/@acme%2Ficons: Not Found - 404"
            )))
            phase = .finished
            started = true
        default:
            plan.set(.trust, .done(nil))
            plan.set(.tools, .done("6 of 6"))
            plan.set(.packages, .running)
        }
        toolchainRuns[pane.id] = ToolchainRun(
            sessionID: session.id, paneID: pane.id, repo: session.repos.first ?? Repo(
                org: "acme",
                name: "docs-toolkit"
            ),
            branch: session.branch, agent: session.agent, main: "/Users/you/Projects/docs-toolkit",
            worktree: pane.directory, plan: plan, phase: phase, agentStarted: started
        )
    }

    /// A session that began before its repo was cloned: the card at `clone-running` (43%, git's lines behind Show
    /// output) or `clone-failed` (repository not found, with Retry, Change folder and Cancel session).
    private func showCloneCard(_ kind: String, session: Session, pane: PaneSpec) {
        let repo = Repo(org: "elastic", name: kind == "clone-failed" ? "kibanna" : "kibana")
        let spec = CloneSpec(repo: repo, parent: "~/Projects")
        var plan = ToolchainPlan(steps: BootstrapPlanner.steps(specs: [spec], repos: [repo], branch: session.branch))
        if kind == "clone-failed" {
            plan.set(.clone(repo.slug), .failed(CloneFailure.failure(
                command: spec.command, status: 1,
                output: "GraphQL: Could not resolve to a Repository with the name '\(repo.slug)'. (repository)"
            )))
        } else {
            plan.set(.clone(repo.slug), .running)
            plan.setProgress(.clone(repo.slug), 0.43, log: [
                "Cloning into '/Users/you/Projects/kibana'...",
                "remote: Enumerating objects: 4821300, done.",
                "remote: Counting objects: 100% (1872/1872), done.",
                "Receiving objects:  50% (2410650/4821300), 612.40 MiB | 18.20 MiB/s",
            ].joined(separator: "\n"))
        }
        toolchainRuns[pane.id] = ToolchainRun(
            sessionID: session.id, paneID: pane.id, repo: repo, branch: session.branch, agent: session.agent,
            main: spec.destination, worktree: pane.directory, plan: plan, phase: .running
        )
    }

    /// Browse on a repo's Toolchain page, with what a repo using mise, pnpm and dotnet shows.
    func showToolchainPage(_ repo: Repo) {
        var facts = ToolchainFacts()
        facts.hasMise = true
        facts.miseNeedsTrust = true
        facts.toolCount = 6
        facts.packages = ["pnpm install"]
        var record = ToolchainRecord()
        record.miseTrustedAt = Date(timeIntervalSince1970: 1_730_600_000)
        record.toolsInstalledAt = Date(timeIntervalSince1970: 1_730_600_100)
        record.toolsInstalled = 6
        record.toolsTotal = 6
        let page = ToolchainPage.make(
            files: ["mise.toml", "pnpm-lock.yaml", "docs-toolkit.sln"], facts: facts, record: record, install: true,
            mise: .trusted
        )
        let tasks = [
            TaskSpec(name: "build", command: "mise run build", source: .mise),
            TaskSpec(name: "test", command: "mise run test", source: .mise),
            TaskSpec(name: "lint", command: "mise run lint", source: .mise),
            TaskSpec(name: "check", command: "mise run check", source: .mise),
            TaskSpec(name: "docs", command: "make docs", source: .make),
            TaskSpec(name: "serve", command: "make serve", source: .make),
            TaskSpec(name: "dev", command: "pnpm run dev", source: .packageJSON),
            TaskSpec(name: "preview", command: "pnpm run preview", source: .packageJSON),
            TaskSpec(name: "Launch docs server", command: "code .", source: .vscode, opensInEditor: true),
            TaskSpec(name: "Build task", command: "dotnet build", source: .vscode),
            TaskSpec(name: "test", command: "dotnet test", source: .dotnet, builtIn: true),
        ]
        toolchainPages[repo.slug] = ToolchainPageState(page: page, tasks: tasks)
        toolchainPageRepo = repo
    }
}
