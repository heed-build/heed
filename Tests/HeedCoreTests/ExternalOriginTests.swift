import Foundation
@testable import HeedCore
import Testing

/// Where a session started is kept with it, so a reopen, a recreated worktree and a task list hold back what its first
/// start held back; and the Start work form says so before anything starts.
@Suite(.scratch)
struct ExternalOriginTests {
    private let repo = Repo(org: "acme", name: "docs")

    private func session(origin: SessionOrigin? = nil) -> Session {
        var session = Session(
            id: "s", title: "t", prompt: "p", repos: [repo], branch: "fix-it", agent: "none",
            state: ObservedState(.idle)
        )
        session.origin = origin
        return session
    }

    // MARK: Persisting it

    @Test func theOriginRoundTripsThroughTheSessionsOwnFormat() throws {
        let kept = session(origin: .external(["@mara", "someone"]))
        let data = try JSONEncoder.heed.encode(kept)
        #expect(try JSONDecoder.heed.decode(Session.self, from: data).origin == .external(["@mara", "someone"]))
        #expect(String(decoding: data, as: UTF8.self).contains("\"origin\""))
        // A session with none writes nothing for it, as before.
        #expect(try !String(decoding: JSONEncoder.heed.encode(session()), as: UTF8.self).contains("origin"))
    }

    @Test func aDomainFileFromBeforeHeedKeptItStillLoadsAndTheSessionsHaveNone() async throws {
        let fixture = try #require(Bundle.module.url(
            forResource: "domain-v6", withExtension: "json", subdirectory: "Fixtures"
        ))
        let file = try Scratch.folder("heed-origin").appendingPathComponent("domain.json")
        try FileManager.default.copyItem(at: fixture, to: file)
        let loaded = await DomainStore.load(from: file)
        #expect(!loaded.sessions.isEmpty)
        #expect(loaded.sessions.allSatisfy { $0.origin == nil })
        #expect(ExternalGate.decide(recorded: loaded.sessions[0].origin, entry: .reopen).kind == .trusted)
    }

    @Test func aSessionKeepsItsOriginThroughTheStoresRoundTrip() async throws {
        let file = try Scratch.folder("heed-origin").appendingPathComponent("domain.json")
        var domain = Domain()
        domain.sessions = [session(origin: .external(["@mara"]))]
        let data = try JSONEncoder.heed.encode(CachedDomain(version: CachedDomain.currentVersion, domain: domain))
        try data.write(to: file)
        let loaded = await DomainStore.load(from: file)
        #expect(loaded.sessions.first?.origin == .external(["@mara"]))
    }

    @Test func aPlanFromExternalWorkMakesASessionThatRemembersIt() {
        let record = RepoRecord(repo: repo, path: "/tmp/x")
        var plan = StartWorkPlan(prompt: "go", repos: [record], name: "fix-it", agent: nil)
        #expect(StartWork.newSession(plan, now: Date()).origin == nil)
        plan.external = ExternalWork(logins: ["@mara"])
        #expect(StartWork.newSession(plan, now: Date()).origin == .external(["@mara"]))
        // The session that waits for its clones remembers it too.
        let pending = StartWork.pendingChanges(plan, directory: "/tmp", now: Date())
        let made = pending.changes.compactMap { change -> Session? in
            if case let .sessionUpserted(session) = change { session } else { nil }
        }
        #expect(made.first?.origin == .external(["@mara"]))
    }

    // MARK: The form

    @Test func theFormSaysWhatItsLinksHoldBackBeforeAnythingStarts() {
        var form = StartWorkForm(repos: [], settings: WorkSettings(), prompt: "see https://github.com/acme/docs/pull/7")
        #expect(form.externalNotice == nil && form.plan.external == nil)
        let ctx = ExternalGate.Context(viewer: "you", trustedAuthors: { _ in [] }, memberCanWrite: { _, _ in nil })
        let fork = PullAuthorship(author: "mara", association: "CONTRIBUTOR", crossRepository: true)
        let subject = ExternalGate.Subject.pull(PullRef(repo: repo, number: 7), authorship: fork)
        form.linkGate = ExternalGate.decide([subject], entry: .startWorkLinks, context: ctx)
        #expect(
            form.externalNotice
                == "Linked work from an external contributor (@mara): installs and setup will be skipped."
        )
        #expect(form.plan.external == ExternalWork(logins: ["@mara"]))
        // Work opened from Browse and a link are both named, each once.
        form.external = ExternalWork(logins: ["@lee", "@mara"])
        #expect(form.plan.external == ExternalWork(logins: ["@lee", "@mara"]))
        form.linkGate = nil
        #expect(form.plan.external == ExternalWork(logins: ["@lee", "@mara"]))
    }

    @Test func aLinkHeedCannotReadHoldsTheSetupBackAndTheNoticeSaysSo() {
        var form = StartWorkForm(repos: [], settings: WorkSettings(), prompt: "https://github.com/acme/docs/issues/9")
        let ctx = ExternalGate.Context(viewer: "you")
        form.linkGate = ExternalGate.decide(
            ExternalGate.subjects(for: form.links, known: [:]), entry: .startWorkLinks, context: ctx
        )
        #expect(form.linkGate?.kind == .unknown)
        #expect(form.externalNotice?.contains("could not tell who wrote acme/docs#9") == true)
        #expect(form.plan.external != nil)
    }

    // MARK: Reopening

    private func git(_ path: String, _ args: [String]) async throws -> String {
        try await ProcessRunner.output("git", ["-C", path] + args, caller: "test")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A clone whose branch `fix-it` has no worktree: reopening makes one again. `hook`: a post-checkout hook in the
    /// clone that leaves a file at `hook` when git runs it.
    private func reopened(origin: SessionOrigin?, hook: String? = nil) async throws -> Domain {
        let base = try Scratch.folder("heed-reopen").path
        let remote = base + "/remote.git", clone = base + "/clone"
        _ = try await ProcessRunner.output("git", ["init", "-q", "--bare", "-b", "main", remote], caller: "test")
        _ = try await ProcessRunner.output("git", ["clone", "-q", remote, clone], caller: "test")
        for args in [
            ["config", "user.email", "t@t"], ["config", "user.name", "t"], ["commit", "-q", "--allow-empty", "-m", "a"],
            ["push", "-q", "origin", "main"], ["branch", "fix-it"],
        ] {
            _ = try await git(clone, args)
        }
        if let hook {
            let file = clone + "/.git/hooks/post-checkout"
            try "#!/bin/sh\ntouch \"\(hook)\"\n".write(toFile: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file)
        }
        var settings = WorkSettings.default
        settings.worktreeRoot = base + "/wt"
        settings.setup = SetupRules(repos: [repo.slug: ["make deps"]])
        let record = RepoRecord(repo: repo, path: clone)
        var closed = session(origin: origin)
        closed.repos = [record.repo]
        let entry = HistoryEntry(session: closed, closedAt: Date(), outcome: .cleanedUp)
        let domain = Domain(repos: [record], history: [entry])
        let changes = try await Reopen.execute(entry, domain: domain, settings: settings, integration: nil)
        return domain.applying(changes)
    }

    @Test func aWorktreeMadeAgainRunsTheReposSetupUnlessTheSessionStartedFromExternalWork() async throws {
        let normal = try await reopened(origin: nil)
        #expect(normal.layouts["s"]?.tabs.first?.tree.panes.first?.command?.posix.contains("make deps") == true)

        let held = try await reopened(origin: .external(["@mara"]))
        let pane = held.layouts["s"]?.tabs.first?.tree.panes.first
        #expect(pane?.command?.posix.contains("make deps") != true, "no setup in a worktree made again")
        let timeline = held.session("s")?.timeline.map(\.text) ?? []
        #expect(timeline.contains { $0.contains("worktree recreated") })
        #expect(timeline.contains { $0.contains("setup not run") && $0.contains("@mara") })
        #expect(held.session("s")?.origin == .external(["@mara"]), "reopening keeps the record")
    }

    @Test func aWorktreeMadeAgainForExternalWorkRunsNoGitHooks() async throws {
        let marker = try Scratch.folder("heed-hook").path + "/ran"
        _ = try await reopened(origin: .external(["@mara"]), hook: marker)
        #expect(
            !FileManager.default.fileExists(atPath: marker),
            "a contributor's branch may carry the hook it points at"
        )

        // The same reopen for a session that started from nothing external runs the repo's hook, as it always did:
        // which is what the first test proves is skipped.
        _ = try await reopened(origin: nil, hook: marker)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    // MARK: Task discovery

    @Test func aMakefileIsNotEvaluatedForExternalWork() async throws {
        let folder = try Scratch.folder("heed-tasks").path
        let marker = folder + "/ran"
        try """
        VALUE := $(shell touch \(marker))
        build:
        \t@true
        """.write(toFile: folder + "/Makefile", atomically: true, encoding: .utf8)

        let held = await TaskDiscovery.discover(at: folder, external: true)
        #expect(!FileManager.default.fileExists(atPath: marker), "make -pRrq would have run $(shell …)")
        #expect(!held.tasks.contains { $0.source == .make })
        #expect(held.notes.contains { $0.contains("make") && $0.contains("external contributor") })

        // The same folder for work heed trusts: the Makefile is read, which is what the skip prevents.
        let normal = await TaskDiscovery.discover(at: folder)
        #expect(FileManager.default.fileExists(atPath: marker))
        #expect(normal.tasks.contains { $0.name == "build" && $0.source == .make })
    }

    @Test func packageScriptsAreStillListedForExternalWorkBecauseTheyAreOnlyRead() async throws {
        let folder = try Scratch.folder("heed-tasks").path
        try #"{"scripts":{"test":"jest"}}"#.write(toFile: folder + "/package.json", atomically: true, encoding: .utf8)
        let held = await TaskDiscovery.discover(at: folder, external: true)
        #expect(held.tasks.contains { $0.name == "test" })
    }

    // MARK: The walk

    @Test func aWalkNeverClonesAnExternalPullRequest() {
        let mine = ReviewRun.Pull(ref: PullRef(repo: repo, number: 1), headBranch: "a", open: true)
        let theirs = ReviewRun.Pull(ref: PullRef(repo: repo, number: 2), headBranch: "b", open: true)
        let other = Repo(org: "acme", name: "site")
        #expect(EvaluationRun.source(pulls: [theirs, mine], repos: [other]) == .pull(theirs.ref))
        let held: Set<String> = ["acme/docs#2"]
        #expect(EvaluationRun.source(pulls: [theirs, mine], repos: [other], held: held) == .pull(mine.ref))
        #expect(EvaluationRun.source(pulls: [theirs], repos: [other], held: held) == .defaultBranch(other))
        #expect(EvaluationRun.source(pulls: [theirs], repos: [], held: held) == .defaultBranch(repo))
        #expect(EvaluationRun.source(pulls: [], repos: [], held: held) == nil)
    }

    // MARK: A goal's worker

    @Test func aGoalsTaskLinksAreReadAsPullRequestsAndIssues() {
        #expect(ExternalGate.Subject.link(.pr, "acme/docs#12").ref == .pull(PullRef(repo: repo, number: 12)))
        #expect(ExternalGate.Subject.link(.issue, "acme/docs#7").ref == .issue(IssueRef(repo: repo, number: 7)))
        #expect(ExternalGate.Subject.link(.pr, "acme/docs#12").id == "acme/docs#12")
        // What is not a place cannot be read, and so holds back.
        #expect(ExternalGate.Subject.link(.branch, "fix-it").ref == .place("fix-it"))
        #expect(ExternalGate.Subject.link(.pr, "not a place").ref == .place("not a place"))
        let outcome = ExternalGate.decide(
            [.link(.pr, "nope")], entry: .goalWorker, context: ExternalGate.Context(viewer: "you")
        )
        #expect(outcome.kind == .unknown)
    }

    @Test func aWorkersWorktreeCopiesNoFilesForExternalWork() async throws {
        let repo = try TempRepo()
        try repo.write(".gitignore", ".env\n")
        try repo.write(".worktreeinclude", ".env\n")
        try repo.git("add", ".")
        try repo.git("commit", "-qm", "init")
        try repo.write(".env", "TOKEN=1")
        let record = RepoRecord(repo: self.repo, path: repo.path)
        let base = try Scratch.folder("heed-swarm").path
        let main = try await git(repo.path, ["rev-parse", "--abbrev-ref", "HEAD"])
        let held = try await SwarmWorktree.make(
            record, path: base + "/held", branch: "heed/held", base: main, copyIncludes: false
        )
        #expect(!FileManager.default.fileExists(atPath: held.path + "/.env"), "nothing of yours copied in")
        let normal = try await SwarmWorktree.make(record, path: base + "/normal", branch: "heed/normal", base: main)
        #expect(FileManager.default.fileExists(atPath: normal.path + "/.env"))
    }
}

/// A branch someone heed does not trust wrote is checked out with no hooks; a trusted one keeps git's behaviour.
struct RunWorktreeHookTests {
    private func world(marker: String) async throws -> (RepoRecord, String) {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("heed-rwh-\(UUID().uuidString)").path
        let remote = base + "/remote.git", clone = base + "/clone"
        func git(_ args: [String]) async throws {
            _ = try await ProcessRunner.output("git", args, caller: "test")
        }
        try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        try await git(["init", "-q", "--bare", "-b", "main", remote])
        try await git(["clone", "-q", remote, clone])
        for args in [
            ["config", "user.email", "t@t"], ["config", "user.name", "t"], ["commit", "-q", "--allow-empty", "-m", "a"],
            ["push", "-q", "origin", "main"], ["branch", "pr"], ["push", "-q", "origin", "pr"],
        ] {
            try await git(["-C", clone] + args)
        }
        let hook = clone + "/.git/hooks/post-checkout"
        try "#!/bin/sh\ntouch \"\(marker)\"\n".write(toFile: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        return (RepoRecord(repo: Repo(org: "o", name: "r"), path: clone), base)
    }

    @Test func anUntrustedAuthorsBranchRunsNoHookAndATrustedOneKeepsNormalBehaviour() async throws {
        let marker = NSTemporaryDirectory() + "heed-hook-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: marker) }
        let (record, base) = try await world(marker: marker)
        defer { try? FileManager.default.removeItem(atPath: base) }

        let foreign = try await Git.addRunWorktree(
            record, path: base + "/wt-foreign", branch: "pr", runBranch: "heed/foreign", foreign: true
        )
        #expect(FileManager.default.fileExists(atPath: foreign + "/.git"), "the tree is made and checked out")
        #expect(!FileManager.default.fileExists(atPath: marker), "no hook for a branch heed does not trust")

        _ = try await Git.addRunWorktree(
            record, path: base + "/wt-own", branch: "pr", runBranch: "heed/own", foreign: false
        )
        #expect(FileManager.default.fileExists(atPath: marker), "a trusted branch is checked out as before")
    }
}

/// A goal reviewer's worktree on one of the goal's own branches: with external work on the goal, no hook runs.
struct ReviewWorktreeHookTests {
    private func world(marker: String) async throws -> (RepoRecord, String) {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("heed-rev-\(UUID().uuidString)").path
        let remote = base + "/remote.git", clone = base + "/clone"
        func git(_ args: [String]) async throws {
            _ = try await ProcessRunner.output("git", args, caller: "test")
        }
        try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        try await git(["init", "-q", "--bare", "-b", "main", remote])
        try await git(["clone", "-q", remote, clone])
        for args in [
            ["config", "user.email", "t@t"], ["config", "user.name", "t"], ["commit", "-q", "--allow-empty", "-m", "a"],
            ["push", "-q", "origin", "main"], ["branch", "goal"], ["push", "-q", "origin", "goal"],
        ] {
            try await git(["-C", clone] + args)
        }
        let hook = clone + "/.git/hooks/post-checkout"
        try "#!/bin/sh\ntouch \"\(marker)\"\n".write(toFile: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        return (RepoRecord(repo: Repo(org: "o", name: "r"), path: clone), base)
    }

    @Test func aGoalWithExternalWorkReviewsOnABranchWithNoHookAndOtherwiseAsBefore() async throws {
        let marker = NSTemporaryDirectory() + "heed-review-hook-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: marker) }
        let (record, base) = try await world(marker: marker)
        defer { try? FileManager.default.removeItem(atPath: base) }

        let foreign = try await ReviewRun.worktree(
            record, path: base + "/wt-foreign", branch: "goal", pull: nil, runBranch: "heed/review/g-a", foreign: true
        )
        #expect(FileManager.default.fileExists(atPath: foreign + "/.git"), "the tree is made and checked out")
        #expect(!FileManager.default.fileExists(atPath: marker), "no hook where the goal has external work")

        _ = try await ReviewRun.worktree(
            record, path: base + "/wt-own", branch: "goal", pull: nil, runBranch: "heed/review/g-b", foreign: false
        )
        #expect(FileManager.default.fileExists(atPath: marker), "a goal of your own work is checked out as before")
    }
}
