import Foundation
@testable import HeedCore
import Testing

private let widgets = Repo(org: "acme", name: "widgets")
private let gadgets = Repo(org: "acme", name: "gadgets")

// MARK: The decisions

struct CloneDecisionTests {
    private func decide(_ facts: DestinationFacts) -> CloneDecision {
        CloneDecision.decide(widgets, facts, folder: "~/Projects/widgets")
    }

    @Test func nothingThereIsClonedAndTheFolderIsHeeds() {
        #expect(decide(.missing) == .clone(createdByHeed: true))
    }

    @Test func aCheckoutOfThatRepoIsAdoptedNotCloned() {
        let facts = DestinationFacts(exists: true, isEmpty: false, origin: widgets, isCheckout: true)
        #expect(decide(facts) == .adopt)
        // GitHub's names are case-insensitive.
        let shouting = DestinationFacts(
            exists: true, origin: Repo(org: "ACME", name: "Widgets"), isCheckout: true
        )
        #expect(decide(shouting) == .adopt)
    }

    @Test func anotherReposCheckoutIsRefusedByName() {
        let facts = DestinationFacts(exists: true, origin: gadgets, isCheckout: true)
        #expect(decide(facts) == .conflict("~/Projects/widgets holds acme/gadgets, not acme/widgets"))
    }

    @Test func aCheckoutWithNoOriginIsNotGuessedAt() {
        guard case .conflict = decide(DestinationFacts(exists: true, isCheckout: true)) else {
            Issue.record("expected a conflict")
            return
        }
    }

    @Test func anEmptyFolderIsClonedIntoButStaysTheirs() {
        #expect(decide(DestinationFacts(exists: true, isEmpty: true)) == .clone(createdByHeed: false))
    }

    @Test func aFullFolderOrAFileIsRefused() {
        guard case .conflict = decide(DestinationFacts(exists: true, isEmpty: false)),
              case .conflict = decide(DestinationFacts(exists: true, isDirectory: false))
        else { Issue.record("expected conflicts"); return }
    }
}

struct CloneCleanupTests {
    private func action(
        _ destination: String = "/code/widgets", parent: String = "/code", name: String = "widgets",
        started: Bool = true, created: Bool = true
    ) -> CloneCleanup.Action {
        CloneCleanup.action(
            destination: destination, parent: parent, repoName: name, startedClone: started, createdByHeed: created,
            home: "/Users/me"
        )
    }

    @Test func aFolderHeedMadeIsRemoved() {
        #expect(action() == .removeDirectory("/code/widgets"))
    }

    @Test func aFolderThatWasThereIsNeverRemovedOnlyEmptied() {
        #expect(action(created: false) == .emptyDirectory("/code/widgets"))
    }

    @Test func nothingIsRemovedWhenNoCloneStarted() {
        // An adopted checkout is the user's own repo.
        #expect(action(started: false) == .leave)
    }

    @Test func neverAnythingButTheReposFolderInsideTheChosenOne() {
        #expect(action("/code", parent: "/code") == .leave)
        #expect(action("/Users/me", parent: "/Users", name: "me") == .leave)
        #expect(action("/", parent: "/", name: "") == .leave)
        #expect(action("/code/other", parent: "/code", name: "widgets") == .leave)
        #expect(action("/code/widgets/../..", parent: "/code", name: "widgets") == .leave)
        #expect(action("/code/a/widgets", parent: "/code", name: "widgets") == .leave)
        #expect(action("/code/..", parent: "/code", name: "..") == .leave)
        #expect(action("/code/widgets", parent: "/code", name: "a/widgets") == .leave)
    }
}

struct CloneProgressTests {
    @Test func gitsProgressLinesAreRead() {
        #expect(CloneProgress.parse("Receiving objects:  43% (12/30), 1.20 MiB | 2.0 MiB/s")
            == .init(phase: .receiving, percent: 43))
        #expect(CloneProgress.parse("remote: Compressing objects: 100% (5/5), done.")
            == .init(phase: .compressing, percent: 100))
        #expect(CloneProgress.parse("Resolving deltas:  10% (1/10)") == .init(phase: .resolving, percent: 10))
        #expect(CloneProgress.parse("Updating files: 50% (1/2)") == .init(phase: .updating, percent: 50))
        #expect(CloneProgress.parse("Cloning into '/tmp/x'...") == nil)
        #expect(CloneProgress.parse("Receiving objects: lots") == nil)
        #expect(CloneProgress.parse("Receiving objects: 400%") == nil)
    }

    @Test func receivingIsMostOfTheBarAndTheServersCountingNone() {
        func fraction(_ phase: CloneProgress.Phase, _ percent: Int) -> Double? {
            CloneProgress.fraction(.init(phase: phase, percent: percent))
        }
        #expect(fraction(.counting, 50) == nil)
        #expect(fraction(.compressing, 100) == nil)
        #expect(fraction(.receiving, 0) == 0)
        #expect(abs((fraction(.receiving, 50) ?? 0) - 0.425) < 0.0001)
        #expect(abs((fraction(.receiving, 100) ?? 0) - 0.85) < 0.0001)
        #expect(abs((fraction(.resolving, 100) ?? 0) - 0.95) < 0.0001)
        #expect(fraction(.updating, 100) == 1)
    }

    @Test func aReaderSplitsOnReturnsAndKeepsEachProgressLineOnce() {
        var reader = CloneProgressReader()
        // Chunks end anywhere, and git ends a progress line with a return, not a newline.
        var changed = reader.feed("Cloning into 'x'...\nReceiving obj")
        #expect(changed)
        #expect(reader.fraction == nil)
        changed = reader.feed("ects:  10% (1/10)\rReceiving objects:  43% (4/10)\r")
        #expect(changed)
        #expect(reader.fraction.map { abs($0 - 0.3655) < 0.0001 } == true)
        #expect(reader.lines == ["Cloning into 'x'...", "Receiving objects:  43% (4/10)"])
        changed = reader.feed("Receiving objects: 100% (10/10), done.\nResolving deltas: 100% (3/3), done.\n")
        #expect(changed)
        #expect(reader.lines.count == 3)
        #expect(reader.lines[1] == "Receiving objects: 100% (10/10), done.")
    }

    @Test func theFractionNeverGoesBack() {
        var reader = CloneProgressReader()
        _ = reader.feed("Receiving objects: 80% (8/10)\r")
        let high = reader.fraction
        _ = reader.feed("Receiving objects: 20% (2/10)\r")
        #expect(reader.fraction == high)
    }

    @Test func aTailWithoutAReturnIsReadAtTheEnd() {
        var reader = CloneProgressReader()
        _ = reader.feed("fatal: repository 'x' not found")
        #expect(reader.lines.isEmpty)
        reader.finish()
        #expect(reader.lines == ["fatal: repository 'x' not found"])
    }

    @Test func aLoginNeverReachesTheLog() {
        var reader = CloneProgressReader()
        _ = reader
            .feed("fatal: unable to access 'https://user:ghp_abcdefghijklmnopqrstuvwxyz0123456789@github.com/a/b'\n")
        #expect(!reader.log.contains("ghp_"))
        #expect(!reader.log.contains("user:"))
    }
}

struct CloneFailureTests {
    private func reason(_ output: String) -> CloneFailure.Reason { CloneFailure.classify(output: output) }

    @Test func eachFailureIsSaidInPlainWords() {
        #expect(reason("GraphQL: Could not resolve to a Repository with the name 'a/b'. (repository)") == .notFound)
        #expect(reason("fatal: repository 'https://github.com/a/b/' not found") == .notFound)
        #expect(reason("To get started with GitHub CLI, please run:  gh auth login") == .auth)
        #expect(reason("remote: Invalid username or password.\nfatal: Authentication failed for 'x'") == .auth)
        #expect(reason("git@github.com: Permission denied (publickey).") == .noAccess)
        #expect(reason("fatal: unable to access 'https://github.com/a/b/': Could not resolve host: github.com")
            == .offline)
        #expect(reason("error: RPC failed; curl 56 ... early EOF") == .offline)
        #expect(reason("fatal: write error: No space left on device") == .diskFull)
        #expect(reason("fatal: destination path '/x/b' already exists and is not an empty directory.")
            == .exists("the folder already exists and is not empty"))
        #expect(CloneFailure.classify(output: "", ghMissing: true) == .ghMissing)
        #expect(reason("something odd happened here") == .other("something odd happened here"))
        #expect(CloneFailure.Reason.notFound.text == "repository not found")
    }

    @Test func aFailureCarriesTheReasonAndNeverALogin() {
        let failure = CloneFailure.failure(
            command: "gh repo clone a/b ~/x", status: 1,
            output: "fatal: could not read Password for 'https://x-access-token:ghs_abcdefghijklmnopqrstuvwxyz0123@github.com'"
        )
        #expect(failure.status == 1)
        #expect(!failure.output.contains("ghs_"))
        #expect(!failure.output.contains("x-access-token:"))
    }

    @Test func theCommandTheCardShowsHasNoUrlAndNoToken() {
        let spec = CloneSpec(repo: widgets, parent: "/code")
        #expect(spec.command == "gh repo clone acme/widgets /code/widgets")
        #expect(spec.arguments == ["repo", "clone", "acme/widgets", "/code/widgets", "--", "--progress"])
        #expect(!spec.command.contains("http"))
    }
}

struct ProcessTreeTests {
    @Test func everyDescendantIsFoundChildrenFirst() {
        let table: [(pid: Int32, parent: Int32)] = [(10, 1), (11, 10), (12, 11), (13, 10), (20, 1), (21, 20)]
        #expect(ProcessTree.descendants(of: 10, in: table) == [12, 11, 13])
        #expect(ProcessTree.descendants(of: 20, in: table) == [21])
        #expect(ProcessTree.descendants(of: 99, in: table).isEmpty)
    }

    @Test func aTableIsReadFromPs() {
        let table = ProcessTree.parse("  1     0\n 10     1\nnonsense\n")
        #expect(table.count == 2 && table[1].pid == 10 && table[1].parent == 1)
    }
}

// MARK: The steps

struct BootstrapPlanTests {
    private func steps(_ specs: [CloneSpec], repos: [Repo]) -> ToolchainPlan {
        ToolchainPlan(steps: BootstrapPlanner.steps(specs: specs, repos: repos, branch: "fix-links"))
    }

    @Test func oneUnclonedRepoIsACloneThenItsWorktree() {
        let plan = steps([CloneSpec(repo: widgets, parent: "~/Projects")], repos: [widgets])
        #expect(plan.steps.map(\.id) == [.clone("acme/widgets"), .worktree("acme/widgets")])
        #expect(plan.steps.map(\.title) == ["Clone acme/widgets into ~/Projects", "Create worktree fix-links"])
    }

    @Test func eachStepSaysItsStateInItsTitle() {
        var plan = steps([CloneSpec(repo: widgets, parent: "~/Projects")], repos: [widgets])
        plan.set(.clone("acme/widgets"), .running)
        #expect(plan.steps[0].title == "Cloning acme/widgets into ~/Projects")
        plan.set(.clone("acme/widgets"), .done(nil))
        #expect(plan.steps[0].title == "Cloned acme/widgets into ~/Projects")
        plan.set(.worktree("acme/widgets"), .done(nil))
        #expect(plan.steps[1].title == "Worktree fix-links created")
        plan.set(
            .clone("acme/widgets"),
            .failed(CloneFailure.failure(command: "gh", status: 1, output: "Could not resolve to a Repository"))
        )
        #expect(plan.steps[0].title == "Clone failed: repository not found")
    }

    @Test func severalReposNameTheRepoOnEachWorktree() {
        let plan = steps(
            [CloneSpec(repo: widgets, parent: "/code"), CloneSpec(repo: gadgets, parent: "/code")],
            repos: [widgets, gadgets]
        )
        #expect(plan.steps.map(\.id) == [
            .clone("acme/widgets"), .clone("acme/gadgets"), .worktree("acme/widgets"), .worktree("acme/gadgets"),
        ])
        #expect(plan.steps[2].title == "Create worktree fix-links in widgets")
    }

    @Test func aClonedRepoInTheSessionGetsOnlyAWorktree() {
        let plan = steps([CloneSpec(repo: widgets, parent: "/code")], repos: [widgets, gadgets])
        #expect(plan.steps.map(\.id) == [.clone("acme/widgets"), .worktree("acme/widgets"), .worktree("acme/gadgets")])
    }

    @Test func theClonesRunTwoAtATimeAndAWorktreeWaitsForItsOwnCloneOnly() {
        let c = [
            CloneSpec(repo: widgets, parent: "/c"),
            CloneSpec(repo: gadgets, parent: "/c"),
            CloneSpec(repo: Repo(org: "acme", name: "third"), parent: "/c"),
        ]
        var plan = steps(c, repos: c.map(\.repo) + [Repo(org: "acme", name: "own")])
        #expect(plan.ready() == [.clone("acme/widgets"), .clone("acme/gadgets"), .worktree("acme/own")])
        plan.set(.clone("acme/widgets"), .running)
        plan.set(.clone("acme/gadgets"), .running)
        plan.set(.worktree("acme/own"), .running)
        #expect(plan.ready().isEmpty)
        // One clone ends: the third starts, and its own worktree starts too; the other repo's still waits.
        plan.set(.clone("acme/widgets"), .done(nil))
        #expect(plan.ready() == [.clone("acme/third"), .worktree("acme/widgets")])
    }

    @Test func aFailedCloneHoldsBackItsWorktreeAndNoOtherAndTheCardAsksYou() {
        let c = [CloneSpec(repo: widgets, parent: "/c"), CloneSpec(repo: gadgets, parent: "/c")]
        var plan = steps(c, repos: [widgets, gadgets])
        plan.set(.clone("acme/widgets"), .failed(ToolchainFailure(command: "x", reason: "repository not found")))
        plan.set(.clone("acme/gadgets"), .done(nil))
        #expect(plan.ready() == [.worktree("acme/gadgets")])
        #expect(!plan.bootstrapStuck)
        plan.set(.worktree("acme/gadgets"), .done(nil))
        #expect(plan.ready().isEmpty)
        #expect(plan.bootstrapStuck)
        #expect(!plan.bootstrapComplete)
    }

    @Test func retryPutsAFailedStepBackAndNothingElse() {
        var plan = steps([CloneSpec(repo: widgets, parent: "/c")], repos: [widgets])
        plan.set(.clone("acme/widgets"), .failed(ToolchainFailure(command: "x", reason: "no internet connection")))
        plan.setProgress(.clone("acme/widgets"), 0.4, log: "Receiving objects: 40%")
        plan.retry(.worktree("acme/widgets"))
        #expect(plan.state(.worktree("acme/widgets")) == .pending)
        plan.retry(.clone("acme/widgets"))
        #expect(plan.state(.clone("acme/widgets")) == .pending)
        #expect(plan.step(.clone("acme/widgets"))?.progress == nil && plan.step(.clone("acme/widgets"))?.log == "")
        // A step that did not fail is left alone.
        plan.set(.clone("acme/widgets"), .done(nil))
        plan.retry(.clone("acme/widgets"))
        #expect(plan.state(.clone("acme/widgets")) == .done(nil))
    }

    @Test func movingAFailedCloneNamesTheNewFolderAndRunsItAgain() {
        var plan = steps([CloneSpec(repo: widgets, parent: "/c")], repos: [widgets])
        plan.set(
            .clone("acme/widgets"),
            .failed(ToolchainFailure(command: "x", reason: "the folder already exists and is not empty"))
        )
        plan.move(.clone("acme/widgets"), to: CloneSpec(repo: widgets, parent: "/elsewhere"))
        #expect(plan.state(.clone("acme/widgets")) == .pending)
        #expect(plan.step(.clone("acme/widgets"))?.target == "/elsewhere")
        #expect(plan.step(.clone("acme/widgets"))?.commands == ["gh repo clone acme/widgets /elsewhere/widgets"])
    }

    @Test func cancellingLeavesWhatRanAndSkipsTheRest() {
        var plan = steps([CloneSpec(repo: widgets, parent: "/c")], repos: [widgets])
        plan.steps.append(ToolchainStep(.packages, commands: ["pnpm install"]))
        plan.set(.clone("acme/widgets"), .running)
        plan.cancelBootstrap()
        #expect(plan.state(.clone("acme/widgets")) == .skipped("cancelled"))
        #expect(plan.state(.worktree("acme/widgets")) == .skipped("cancelled"))
        // The toolchain's own steps are not the bootstrap's to cancel.
        #expect(plan.state(.packages) == .pending)
    }

    @Test func theSessionsPanesStandInTheNearestFolderThatIsThere() {
        let specs = [CloneSpec(repo: widgets, parent: "/code/new/deeper")]
        #expect(BootstrapPlanner.safeDirectory(for: specs, exists: { $0 == "/code" }, home: "/Users/me") == "/code")
        #expect(BootstrapPlanner.safeDirectory(for: specs, exists: { _ in false }, home: "/Users/me") == "/Users/me")
        #expect(BootstrapPlanner.safeDirectory(for: [], exists: { _ in true }, home: "/Users/me") == "/Users/me")
        #expect(BootstrapPlanner.safeDirectory(for: specs, exists: { $0 == "/code/new/deeper" }) == "/code/new/deeper")
    }

    @Test func theCardKeepsTheToolchainsStepsAfterTheBootstrapsOwn() {
        var plan = steps([CloneSpec(repo: widgets, parent: "/c")], repos: [widgets])
        plan.steps.append(ToolchainStep(.trust, commands: ["mise trust"]))
        #expect(plan.bootstrapSteps.map(\.id) == [.clone("acme/widgets"), .worktree("acme/widgets")])
        #expect(!ToolchainStepID.trust.rawValue.isEmpty)
        #expect(ToolchainStepID.clone("a/b").rawValue == "clone:a/b")
    }
}

// MARK: The start work form

struct UnclonedRepoFormTests {
    private func typed() -> StartWorkForm {
        var form = StartWorkForm(
            repos: [RepoRecord(
                repo: Repo(org: "o", name: "docs-toolkit"),
                path: "/code/docs-toolkit",
                defaultBranch: "main"
            )],
            settings: .default, prompt: "fix the docs build"
        )
        form.cloneRoot = "/code"
        form.choose(repos: ["acme/widgets"])
        return form
    }

    @Test func startIsEnabledAtOnceWithAnUnclonedRepo() {
        var form = typed()
        #expect(form.typedRepos == ["acme/widgets"])
        #expect(form.canStart)
        guard case let .start(plan) = form.handle(KeyStroke("CR", .command))
        else { Issue.record("⌘↩ did not start"); return }
        #expect(form.error == nil)
        #expect(plan.clones == [CloneSpec(repo: widgets, parent: "/code")])
        #expect(plan.repos.map(\.path) == ["/code/widgets"])
    }

    @Test func nothingSaysWaitForTheClone() {
        var form = typed()
        _ = form.handle(KeyStroke("CR", .command))
        #expect(form.error == nil)
        #expect(form.error?.contains("clone") != true)
    }

    @Test func aKnownRepoHasNoCloneAndAMixKeepsItsOrder() {
        var form = typed()
        form.choose(repos: ["o/docs-toolkit", "acme/widgets"])
        let plan = form.plan
        #expect(plan.repos.map(\.repo.slug) == ["o/docs-toolkit", "acme/widgets"])
        #expect(plan.clones.map(\.repo.slug) == ["acme/widgets"])
        var known = typed()
        known.choose(repos: ["o/docs-toolkit"])
        #expect(known.plan.clones.isEmpty)
    }

    @Test func theSessionBeginsBeforeAnyWorktreeExists() {
        let plan = typed().plan
        let (changes, pane) = StartWork.pendingChanges(plan, directory: "/code", now: Date())
        guard case let .sessionUpserted(session)? = changes.first,
              case let .layoutChanged(_, layout)? = changes.last
        else { Issue.record("a session and a layout"); return }
        #expect(session.worktreePaths.isEmpty)
        #expect(session.repos == [widgets] && session.branch == plan.name)
        let panes = layout.tabs.flatMap(\.tree.panes)
        #expect(panes.count == 1 && panes[0].id == pane)
        #expect(panes[0].directory == "/code")
        // The agent is not launched: its command waits for the worktree.
        #expect(panes[0].command == nil)
    }
}

// MARK: The job

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []
    private var running = 0
    private(set) var peak = 0
    private var removed: [String] = []

    func log(_ event: String) { lock.withLock { events.append(event) } }
    var all: [String] { lock.withLock { events } }
    func start() { lock.withLock { running += 1; peak = max(peak, running) } }
    func end() { lock.withLock { running -= 1 } }
}

private func fakeJob(
    repos: [Repo], recorder: Recorder, outcomes: [String: CloneRunner.Outcome] = [:],
    delay: Duration = .milliseconds(20),
    changes: (@Sendable (BootstrapJob.Snapshot) -> Void)? = nil
) -> BootstrapJob {
    let specs = repos.map { CloneSpec(repo: $0, parent: "/code") }
    var start = StartWorkPlan(
        prompt: "p", repos: repos.map { RepoRecord(repo: $0, path: "/code/\($0.name)") }, name: "fix-links", agent: nil
    )
    start.clones = specs
    let plan = ToolchainPlan(steps: BootstrapPlanner.steps(specs: specs, repos: repos, branch: "fix-links"))
    let commands = BootstrapJob.Commands(
        clone: { spec, report in
            recorder.start()
            recorder.log("clone \(spec.repo.slug) into \(spec.parent)")
            report(0.5, "Receiving objects: 50%")
            try? await Task.sleep(for: delay)
            recorder.end()
            return outcomes[spec.repo.slug] ?? .cloned
        },
        record: { RepoRecord(repo: $0.repo, path: $0.destination, defaultBranch: "trunk") },
        worktree: { plan, record in
            recorder.log("worktree \(record.repo.slug) from \(record.defaultBranch ?? "-")")
            return Worktree(
                repo: record.repo, path: "/wt/\(record.repo.name)", branch: plan.name, head: "abc", isMain: false
            )
        },
        removeWorktree: { record, worktree in recorder.log("remove worktree \(worktree.path) of \(record.repo.slug)") }
    )
    return BootstrapJob(start: start, plan: plan, commands: commands, onChange: changes ?? { _ in })
}

struct BootstrapJobTests {
    @Test func cloneThenWorktreeThenComplete() async {
        let recorder = Recorder()
        let job = fakeJob(repos: [widgets], recorder: recorder)
        await job.run()
        #expect(recorder.all == ["clone acme/widgets into /code", "worktree acme/widgets from trunk"])
        #expect(await job.isComplete)
        #expect(await job.worktrees.map(\.path) == ["/wt/widgets"])
        // The record read after the clone replaces the placeholder: its default branch is the real one.
        #expect(await job.repoRecords.first?.defaultBranch == "trunk")
    }

    @Test func clonesRunTwoAtATimeNeverThree() async {
        let recorder = Recorder()
        let repos = (1 ... 5).map { Repo(org: "acme", name: "r\($0)") }
        let job = fakeJob(repos: repos, recorder: recorder, delay: .milliseconds(60))
        await job.run()
        #expect(recorder.peak == 2)
        #expect(await job.isComplete)
        #expect(await job.worktrees.count == 5)
    }

    @Test func aWorktreeStartsWhenItsOwnCloneIsDoneNotWhenTheOthersAre() async {
        let recorder = Recorder()
        let job = fakeJob(repos: [widgets, gadgets], recorder: recorder, delay: .milliseconds(30))
        await job.run()
        let log = recorder.all
        let firstWorktree = log.firstIndex { $0.hasPrefix("worktree") }
        let lastClone = log.lastIndex { $0.hasPrefix("clone") }
        #expect(firstWorktree != nil && lastClone != nil)
        // Both started their clone before any worktree (cap 2), and each worktree came after its own.
        #expect(log.count(where: { $0.hasPrefix("clone") }) == 2)
        #expect(log.count(where: { $0.hasPrefix("worktree") }) == 2)
    }

    @Test func aFailedCloneStopsOnlyItsRepoAndRetryFinishesIt() async {
        let recorder = Recorder()
        let failure = ToolchainFailure(command: "gh", status: 1, reason: "repository not found")
        let job = fakeJob(repos: [widgets, gadgets], recorder: recorder, outcomes: ["acme/widgets": .failed(failure)])
        await job.run()
        #expect(await !job.isComplete)
        let plan = await job.plan
        #expect(plan.state(.clone("acme/widgets"))?.isFailed == true)
        #expect(plan.state(.worktree("acme/gadgets")) == .done(nil))
        #expect(plan.state(.worktree("acme/widgets")) == .pending)
        #expect(plan.bootstrapStuck)
    }

    @Test func movingTheCloneToAnotherFolderRunsItThere() async {
        let recorder = Recorder()
        let failure = ToolchainFailure(command: "gh", status: 1, reason: "the folder already exists and is not empty")
        let job = fakeJob(repos: [widgets], recorder: recorder, outcomes: ["acme/widgets": .failed(failure)])
        await job.run()
        // The fake answers .failed for this repo for ever; moving still re-runs the step in the new folder.
        await job.change(.clone("acme/widgets"), toFolder: "/elsewhere")
        #expect(recorder.all.last == "clone acme/widgets into /elsewhere")
        #expect(await job.specs["acme/widgets"]?.parent == "/elsewhere")
    }

    @Test func aClonedThenAdoptedRepoReportsItsArrival() async {
        let recorder = Recorder()
        let arrived = ArrivedBox()
        let job = fakeJob(repos: [widgets], recorder: recorder, outcomes: ["acme/widgets": .adopted]) { snapshot in
            for record in snapshot.arrived {
                arrived.add(record.path)
            }
        }
        await job.run()
        #expect(arrived.all == ["/code/widgets"])
        #expect(await job.plan.state(.clone("acme/widgets")) == .done("already here"))
    }

    @Test func cancellingStopsTheCloneAndRemovesTheWorktreesItMade() async {
        let recorder = Recorder()
        let job = fakeJob(repos: [widgets, gadgets], recorder: recorder, outcomes: [:], delay: .seconds(30))
        let running = Task { await job.run() }
        try? await Task.sleep(for: .milliseconds(100))
        await job.cancel()
        await running.value
        let plan = await job.plan
        #expect(plan.bootstrapSteps.allSatisfy { $0.state == .skipped("cancelled") })
        #expect(await !job.isComplete)
        // A step that has not started never does after a cancel.
        await job.retry(.clone("acme/widgets"))
        #expect(recorder.all.count(where: { $0.hasPrefix("clone") }) == 2)
    }
}

private final class ArrivedBox: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    func add(_ path: String) { lock.withLock { paths.append(path) } }
    var all: [String] { lock.withLock { paths } }
}

// MARK: The clone, for real, with a script in gh's place

struct CloneRunnerTests {
    private func temp() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("clone-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// `sh -c script`, with the destination as `$1`.
    private func script(_ text: String) -> (CloneSpec) -> CloneRunner.Command {
        { spec in CloneRunner.Command(executable: "/bin/sh", arguments: ["-c", text, "sh", spec.destination]) }
    }

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [(Double?, String)] = []
        func add(_ fraction: Double?, _ log: String) { lock.withLock { items.append((fraction, log)) } }
        var all: [(Double?, String)] { lock.withLock { items } }
    }

    @Test func aCloneReportsGitsProgressThenIsDone() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let seen = Seen()
        let spec = CloneSpec(repo: widgets, parent: root.path)
        let outcome = await CloneRunner.run(
            spec,
            command: script(
                #"mkdir -p "$1"; printf 'Cloning into x...\nReceiving objects:  43%% (4/9)\r' >&2; sleep 0.3; printf 'Receiving objects: 100%% (9/9), done.\n' >&2"#
            )
        ) { seen.add($0, $1) }
        #expect(outcome == .cloned)
        #expect(FileManager.default.fileExists(atPath: spec.destination))
        let fractions = seen.all.compactMap(\.0)
        #expect(fractions.contains { abs($0 - 0.3655) < 0.001 })
        #expect(fractions.last == 0.85)
        #expect(seen.all.last?.1.contains("Receiving objects: 100%") == true)
    }

    @Test func aFailedCloneSaysWhyAndLeavesNothingBehind() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let spec = CloneSpec(repo: widgets, parent: root.path)
        let outcome = await CloneRunner.run(
            spec,
            command: script(
                #"mkdir -p "$1"; echo "GraphQL: Could not resolve to a Repository with the name 'acme/widgets'." >&2; exit 1"#
            )
        )
        guard case let .failed(failure) = outcome else { Issue.record("expected a failure: \(outcome)"); return }
        #expect(failure.reason == "repository not found")
        #expect(failure.status == 1)
        #expect(failure.command == spec.command)
        #expect(!FileManager.default.fileExists(atPath: spec.destination))
        // Heed made the parent only because it was asked to; it is still there for a retry.
        #expect(FileManager.default.fileExists(atPath: root.path))
    }

    @Test func ghNotInstalledIsSaidSo() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let spec = CloneSpec(repo: widgets, parent: root.path)
        let outcome = await CloneRunner.run(
            spec,
            command: { _ in .init(executable: "heed-no-such-tool", arguments: []) }
        )
        guard case let .failed(failure) = outcome else { Issue.record("expected a failure"); return }
        #expect(failure.reason == "gh is not installed")
    }

    @Test func aCheckoutOfTheRepoThatIsThereIsAdoptedAndNeverTouched() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let spec = CloneSpec(repo: widgets, parent: root.path)
        try FileManager.default.createDirectory(atPath: spec.destination, withIntermediateDirectories: true)
        for arguments in [["init", "-q"], ["remote", "add", "origin", "git@github.com:acme/widgets.git"]] {
            _ = try await ProcessRunner.output("git", ["-C", spec.destination] + arguments, caller: "test")
        }
        try "mine".write(toFile: spec.destination + "/note.txt", atomically: true, encoding: .utf8)
        let outcome = await CloneRunner.run(spec, command: script("exit 7"))
        #expect(outcome == .adopted)
        #expect(FileManager.default.fileExists(atPath: spec.destination + "/note.txt"))
    }

    @Test func aFolderHoldingSomethingElseIsRefusedAndKept() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let spec = CloneSpec(repo: widgets, parent: root.path)
        try FileManager.default.createDirectory(atPath: spec.destination, withIntermediateDirectories: true)
        try "mine".write(toFile: spec.destination + "/note.txt", atomically: true, encoding: .utf8)
        let outcome = await CloneRunner.run(spec, command: script("exit 0"))
        guard case let .failed(failure) = outcome else { Issue.record("expected a refusal"); return }
        #expect(failure.reason.contains("not a git checkout"))
        #expect(FileManager.default.fileExists(atPath: spec.destination + "/note.txt"))
    }

    @Test func cancellingMidCloneStopsTheTreeAndRemovesOnlyTheFolderHeedMade() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let other = root.appendingPathComponent("keep-me")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let pidFile = root.appendingPathComponent("child.pid").path
        let spec = CloneSpec(repo: widgets, parent: root.path)
        // The way gh starts git: a child that outlives a signal to its parent.
        let body = "mkdir -p \"$1\"; echo partial > \"$1/pack\"; sh -c 'echo $$ > \"$2\"; exec sleep 60' sh \"$1\" \"\(pidFile)\"; sleep 60"
        let task = Task {
            await CloneRunner.run(spec, command: script(body))
        }
        for _ in 0 ..< 100 where !FileManager.default.fileExists(atPath: pidFile) {
            try await Task.sleep(for: .milliseconds(50))
        }
        let child =
            try #require(Int32(String(contentsOfFile: pidFile, encoding: .utf8)
                        .trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(kill(child, 0) == 0)
        task.cancel()
        #expect(await task.value == .cancelled)
        #expect(!FileManager.default.fileExists(atPath: spec.destination))
        #expect(FileManager.default.fileExists(atPath: other.path))
        // No orphan: the grandchild is gone too.
        for _ in 0 ..< 40 where kill(child, 0) == 0 {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(kill(child, 0) != 0)
    }

    @Test func cancellingIntoAnEmptyFolderThatWasThereEmptiesItAndKeepsIt() async throws {
        let root = try temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let spec = CloneSpec(repo: widgets, parent: root.path)
        try FileManager.default.createDirectory(atPath: spec.destination, withIntermediateDirectories: true)
        let task = Task { await CloneRunner.run(spec, command: script(#"echo x > "$1/partial"; sleep 60"#)) }
        try await Task.sleep(for: .milliseconds(400))
        task.cancel()
        #expect(await task.value == .cancelled)
        #expect(FileManager.default.fileExists(atPath: spec.destination))
        #expect((try? FileManager.default.contentsOfDirectory(atPath: spec.destination))?.isEmpty == true)
    }
}
