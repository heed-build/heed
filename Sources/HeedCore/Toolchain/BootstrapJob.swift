import Foundation

/// The first steps of a session whose repos are not cloned yet: clone each (two at a time), then make each repo's
/// worktree as soon as its own clone is there. It holds the steps' state (`ToolchainPlan`) and reports every change;
/// the app shows it on the session's card and, once `isComplete`, finishes the session with what it made.
///
/// A step that fails stays failed, with its reason, until it is retried (or its clone moved to another folder); the
/// others carry on. Cancelling stops what runs (a clone's git processes included), removes the clone folders heed made
/// and the worktrees this job made, and nothing else.
public actor BootstrapJob {
    /// What the steps do: the app runs gh and git, tests and fixtures answer with their own.
    public struct Commands: Sendable {
        public var clone: @Sendable (CloneSpec, @escaping CloneRunner.Report) async -> CloneRunner.Outcome
        public var record: @Sendable (CloneSpec) async -> RepoRecord?
        public var worktree: @Sendable (StartWorkPlan, RepoRecord) async throws -> Worktree
        public var removeWorktree: @Sendable (RepoRecord, Worktree) async -> Void

        public init(
            clone: @escaping @Sendable (CloneSpec, @escaping CloneRunner.Report) async -> CloneRunner.Outcome,
            record: @escaping @Sendable (CloneSpec) async -> RepoRecord?,
            worktree: @escaping @Sendable (StartWorkPlan, RepoRecord) async throws -> Worktree,
            removeWorktree: @escaping @Sendable (RepoRecord, Worktree) async -> Void
        ) {
            self.clone = clone
            self.record = record
            self.worktree = worktree
            self.removeWorktree = removeWorktree
        }

        /// A world with no disk: the clone goes by in about two seconds, and the worktree is a path, made nowhere.
        public static func fake(settings: WorkSettings) -> Commands {
            Commands(
                clone: { _, report in
                    for step in 1 ... 10 {
                        try? await Task.sleep(for: .milliseconds(220))
                        if Task.isCancelled { return .cancelled }
                        let percent = step * 10
                        report(Double(percent) / 100 * 0.85, "Receiving objects: \(percent)% (\(percent)/100)")
                    }
                    return .cloned
                },
                record: { RepoRecord(repo: $0.repo, path: $0.destination, defaultBranch: "main") },
                worktree: { plan, record in
                    try? await Task.sleep(for: .milliseconds(300))
                    return Worktree(
                        repo: record.repo, path: settings.worktreePath(repo: record.repo, name: plan.name),
                        branch: plan.name, head: "0000000", isMain: false, status: WorktreeStatus(upstream: nil)
                    )
                },
                removeWorktree: { _, _ in }
            )
        }

        public static func live(settings: WorkSettings, hosts: [String: HostConfig]) -> Commands {
            Commands(
                clone: { spec, report in await CloneRunner.run(spec, report: report) },
                record: { await Git.record(at: $0.destination) },
                worktree: { plan, record in
                    try await StartWork.createWorktree(plan, record, settings: settings, hosts: hosts)
                },
                removeWorktree: { record, worktree in
                    await Git.removeWorktree(record, path: worktree.path, branch: worktree.branch)
                }
            )
        }
    }

    /// What a change tells the app: the steps as they stand, and which clones were just done (to register the repo).
    public struct Snapshot: Sendable {
        public var plan: ToolchainPlan
        /// Clones that finished with this change (cloned or adopted): the repo's record, to add to Repos.
        public var arrived: [RepoRecord]
        /// Counts up with each change: the app hops to its own actor and may see them out of order; the newest wins.
        public var sequence: Int
    }

    public private(set) var plan: ToolchainPlan
    public private(set) var specs: [String: CloneSpec]
    private let start: StartWorkPlan
    private let commands: Commands
    private let cap: Int
    private let onChange: @Sendable (Snapshot) -> Void
    /// The plan's repos as they are now: a clone's record replaces its placeholder.
    private var records: [String: RepoRecord] = [:]
    private var created: [String: Worktree] = [:]
    /// Whether heed made each clone's destination (the cleanup's rule), by slug.
    private var running: [ToolchainStepID: Task<Void, Never>] = [:]
    private var looping = false
    private var cancelled = false
    private var sequence = 0

    public init(
        start: StartWorkPlan, plan: ToolchainPlan, commands: Commands, cap: Int = 2,
        onChange: @escaping @Sendable (Snapshot) -> Void
    ) {
        self.start = start
        self.plan = plan
        self.commands = commands
        self.cap = cap
        self.onChange = onChange
        specs = Dictionary(start.clones.map { ($0.repo.slug, $0) }, uniquingKeysWith: { first, _ in first })
        for record in start.repos {
            records[record.repo.slug] = record
        }
    }

    public var isComplete: Bool { plan.bootstrapComplete }

    /// The session's repos as they are on disk now, in the plan's order.
    public var repoRecords: [RepoRecord] { start.repos.map { records[$0.repo.slug] ?? $0 } }

    /// The worktrees made, in the plan's order.
    public var worktrees: [Worktree] { start.repos.compactMap { created[$0.repo.slug] } }

    // MARK: Running

    /// Runs every step that can run, until nothing can: all done, or what is left waits on a failed step.
    public func run() async {
        guard !looping, !cancelled else { return }
        looping = true
        defer { looping = false }
        while !cancelled {
            let next = plan.ready(cap: cap).filter { running[$0] == nil }
            for id in next {
                plan.set(id, .running)
                if case .clone = id { plan.setProgress(id, nil, log: "") }
                emit()
                running[id] = Task { [self] in await perform(id) }
            }
            guard !running.isEmpty else { break }
            // The next one to end; then look again for what it let start.
            await withTaskGroup(of: Void.self) { group in
                for task in running.values {
                    group.addTask { await task.value }
                }
                await group.next()
                group.cancelAll()
            }
            running = running.filter { plan.state($0.key) == .running }
        }
    }

    private func perform(_ id: ToolchainStepID) async {
        switch id {
        case let .clone(slug): await clone(slug, id)
        case let .worktree(slug): await makeWorktree(slug, id)
        case .trust, .tools, .packages: break
        }
    }

    private func clone(_ slug: String, _ id: ToolchainStepID) async {
        guard let spec = specs[slug] else { return finish(
            id,
            .failed(ToolchainFailure(command: "", reason: "no clone planned"))
        ) }
        let relay = Relay(self, id)
        let outcome = await commands.clone(spec) { fraction, log in relay.send(fraction, log) }
        guard !cancelled, outcome != .cancelled else { return finish(id, .skipped("cancelled")) }
        switch outcome {
        case .cloned, .adopted:
            guard let record = await commands.record(spec) else {
                return finish(id, .failed(ToolchainFailure(
                    command: spec.command,
                    reason: "cloned, but found no checkout at \(Paths.abbreviate(spec.destination))"
                )))
            }
            records[slug] = record
            finish(id, .done(outcome == .adopted ? "already here" : nil), arrived: record)
        case let .failed(failure): finish(id, .failed(failure))
        case .cancelled: finish(id, .skipped("cancelled"))
        }
    }

    private func makeWorktree(_ slug: String, _ id: ToolchainStepID) async {
        guard let record = records[slug] else { return finish(
            id,
            .failed(ToolchainFailure(command: "", reason: "repo missing"))
        ) }
        do {
            let worktree = try await commands.worktree(start, record)
            if cancelled {
                await commands.removeWorktree(record, worktree)
                return finish(id, .skipped("cancelled"))
            }
            created[slug] = worktree
            finish(id, .done(nil))
        } catch {
            let output = (error as? ProcessError)?.result?.stderr ?? "\(error)"
            finish(id, .failed(ToolchainFailure(
                command: "git worktree add -b \(start.name)", status: (error as? ProcessError)?.result?.status,
                reason: CloneFailure.classify(output: output).text,
                output: CloneFailure.scrub(ToolchainRunner.tail(output))
            )))
        }
    }

    func progressed(_ id: ToolchainStepID, _ fraction: Double?, _ log: String) {
        guard !cancelled, plan.state(id) == .running else { return }
        plan.setProgress(id, fraction, log: log)
        emit()
    }

    private func finish(_ id: ToolchainStepID, _ state: ToolchainState, arrived: RepoRecord? = nil) {
        plan.set(id, state)
        if case .failed = state {} else { plan.setProgress(id, nil) }
        emit(arrived: arrived.map { [$0] } ?? [])
    }

    private func emit(arrived: [RepoRecord] = []) {
        sequence += 1
        onChange(Snapshot(plan: plan, arrived: arrived, sequence: sequence))
    }

    // MARK: Retry, move, cancel

    /// Runs a failed step again.
    public func retry(_ id: ToolchainStepID) async {
        guard !cancelled else { return }
        plan.retry(id)
        emit()
        await run()
    }

    /// Clones a failed step's repo into another folder instead, and runs it.
    public func change(_ id: ToolchainStepID, toFolder folder: String) async {
        guard !cancelled, case let .clone(slug) = id, let spec = specs[slug], plan.state(id)?.isFailed == true else {
            return
        }
        let moved = spec.moved(to: folder)
        specs[slug] = moved
        records[slug] = RepoRecord(repo: moved.repo, path: moved.destination)
        plan.move(id, to: moved)
        emit()
        await run()
    }

    /// Stops what runs and removes what heed made: the clone folders it started, and the worktrees it made. A clone
    /// that was finished stays (the repo is a good one, and it is registered); a folder that was there before is never
    /// removed.
    public func cancel() async {
        guard !cancelled else { return }
        cancelled = true
        let tasks = Array(running.values)
        for task in tasks {
            task.cancel()
        }
        for task in tasks {
            await task.value
        }
        running = [:]
        for (slug, worktree) in created {
            if let record = records[slug] { await commands.removeWorktree(record, worktree) }
        }
        created = [:]
        plan.cancelBootstrap()
        emit()
    }

    /// Hands a clone's progress back to the job from the runner's thread.
    private final class Relay: @unchecked Sendable {
        let job: BootstrapJob
        let id: ToolchainStepID
        private let lock = NSLock()
        private var last = Date.distantPast

        init(_ job: BootstrapJob, _ id: ToolchainStepID) {
            self.job = job
            self.id = id
        }

        /// At most ten times a second: git prints a line for every percent.
        func send(_ fraction: Double?, _ log: String) {
            let now = Date()
            let due = lock.withLock { () -> Bool in
                guard now.timeIntervalSince(last) >= 0.1 || fraction == 1 else { return false }
                last = now
                return true
            }
            guard due else { return }
            let (job, id) = (job, id)
            Task { await job.progressed(id, fraction, log) }
        }
    }
}
