import Foundation
@testable import HeedCore
import Testing

struct NotesDetectorTests {
    let repo = "acme/tool"
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func answer(
        _ session: String,
        _ day: Int,
        question: String = "Which package manager should I use?",
        with answer: String = "pnpm",
        repo: String? = nil
    ) -> NoteSignal {
        .answered(
            question,
            with: answer,
            repo: repo ?? self.repo,
            session: session,
            at: start.addingTimeInterval(Double(day) * 86400)
        )
    }

    private func run(_ signals: [NoteSignal], settings: NotesSettings = NotesSettings()) -> (RepoNotes, [Note]) {
        var notes = RepoNotes(repo: repo)
        let added = NoteDetector.observe(signals, into: &notes, settings: settings, now: start)
        return (notes, added)
    }

    @Test func theSameAnswerInThreeSessionsIsANote() {
        let (notes, added) = run([answer("s1", 0), answer("s2", 1), answer("s3", 2)])
        #expect(added.count == 1)
        #expect(notes.active.count == 1)
        #expect(added[0].origin == .heed)
        #expect(added[0].sessions == ["s1", "s2", "s3"])
        #expect(added[0].text.contains("pnpm"))
        #expect(added[0].repos == [repo])
        #expect(added[0].why == "You gave this answer in 3 sessions.")
    }

    @Test func twoSessionsAreNoteYet() {
        let (notes, added) = run([answer("s1", 0), answer("s2", 1)])
        #expect(added.isEmpty)
        #expect(notes.candidates.count == 1)
        #expect(notes.candidates[0].closeness(after: 3) > 0.6 && notes.candidates[0].closeness(after: 3) < 0.7)
    }

    @Test func oneSessionRepeatingItselfCountsOnce() {
        let (_, added) = run([answer("s1", 0), answer("s1", 1), answer("s1", 2), answer("s1", 3)])
        #expect(added.isEmpty)
    }

    @Test func aDifferentAnswerIsAnotherPattern() {
        let (notes, added) = run([answer("s1", 0), answer("s2", 1, with: "npm"), answer("s3", 2)])
        #expect(added.isEmpty)
        #expect(notes.candidates.count == 2)
    }

    @Test func aRewordedQuestionIsTheSameKind() {
        let (_, added) = run([
            answer("s1", 0, question: "Which package manager should I use?"),
            answer("s2", 1, question: "Which package manager do we use here?"),
            answer("s3", 2, question: "Which package manager should I use for this?"),
        ])
        #expect(added.count == 1)
    }

    @Test func aTrailingFullStopAndCaseDoNotChangeTheAnswer() {
        let (_, added) = run([
            answer("s1", 0, with: "pnpm"),
            answer("s2", 1, with: "PNPM."),
            answer("s3", 2, with: " pnpm "),
        ])
        #expect(added.count == 1)
    }

    @Test func onlyYourOwnActionsCreateNotes() {
        let strangers = [answer("s1", 0), answer("s2", 1), answer("s3", 2)].map { signal -> NoteSignal in
            var copy = signal
            copy.author = .other
            return copy
        }
        #expect(run(strangers).1.isEmpty)
        // Two of yours and one that is not yours: not three.
        var third = answer("s3", 2)
        third.author = .other
        #expect(run([answer("s1", 0), answer("s2", 1), third]).1.isEmpty)
    }

    @Test func signalsFromAnotherRepoDoNotCount() {
        let (_, added) = run([answer("s1", 0), answer("s2", 1), answer("s3", 2, repo: "acme/other")])
        #expect(added.isEmpty)
    }

    @Test func reviewPointsAndPromptsCluster() {
        let reviews = [
            "Please add a test for every new public method",
            "Add a test for each new public method please",
            "every new public method needs a test",
        ]
        let signals = reviews.enumerated().map {
            NoteSignal.reviewed($1, repo: repo, session: "r\($0)", at: start.addingTimeInterval(Double($0)))
        }
        let (_, added) = run(signals)
        #expect(added.count == 1)
        #expect(added[0].why == "You made this point in reviews in 3 sessions.")
        let prompts = (0 ..< 3).map {
            NoteSignal.prompted(
                "run the linter and fix what it finds before you commit",
                repo: repo,
                session: "p\($0)",
                at: start
            )
        }
        #expect(run(prompts).1.first?.why == "You typed this in 3 sessions.")
    }

    @Test func shortPromptsAreNotPatterns() {
        let signals = (0 ..< 5).map { NoteSignal.prompted("continue", repo: repo, session: "s\($0)", at: start) }
        let (notes, added) = run(signals)
        #expect(added.isEmpty && notes.candidates.isEmpty)
    }

    @Test func autoAddOffOnlyNotices() {
        let (notes, added) = run(
            [answer("s1", 0), answer("s2", 1), answer("s3", 2), answer("s4", 3)],
            settings: NotesSettings(autoAdd: false)
        )
        #expect(added.isEmpty && notes.notes.isEmpty)
        #expect(notes.candidates.first?.sessions.count == 4)
    }

    @Test func theThresholdIsTheSetting() {
        #expect(run([answer("s1", 0), answer("s2", 1)], settings: NotesSettings(afterSessions: 2)).1.count == 1)
        #expect(run([answer("s1", 0), answer("s2", 1), answer("s3", 2)], settings: NotesSettings(afterSessions: 4)).1
            .isEmpty)
    }

    @Test func aPatternBecomesANoteOnce() {
        var notes = RepoNotes(repo: repo)
        let first = NoteDetector.observe(
            [answer("s1", 0), answer("s2", 1), answer("s3", 2)], into: &notes, settings: NotesSettings(), now: start
        )
        let again = NoteDetector.observe(
            [answer("s4", 3), answer("s5", 4)],
            into: &notes,
            settings: NotesSettings(),
            now: start
        )
        #expect(first.count == 1 && again.isEmpty)
        #expect(notes.notes.count == 1)
    }

    @Test func candidatesAreCapped() {
        let signals = (0 ..< 260).map { index in
            NoteSignal.reviewed(
                "unique topic\(index) alpha\(index) beta\(index) gamma\(index)",
                repo: repo,
                session: "s",
                at: start.addingTimeInterval(Double(index))
            )
        }
        #expect(run(signals).0.candidates.count == NoteDetector.candidateLimit)
    }
}

struct NotesBookTests {
    let repo = "acme/tool"

    private func book() -> (NotesBook, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("notes-\(UUID().uuidString)")
        return (NotesBook(root: root), root)
    }

    private func signals(_ count: Int, answer: String = "pnpm") -> [NoteSignal] {
        (0 ..< count).map {
            .answered(
                "Which package manager should I use?",
                with: answer,
                repo: "acme/tool",
                session: "s\($0)",
                at: Date()
            )
        }
    }

    @Test func notesSurviveARestart() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        let added = try await book.observe(signals(3), settings: NotesSettings())
        #expect(added.count == 1)
        let reopened = NotesBook(root: root)
        let active = await reopened.active(in: repo)
        #expect(active.map(\.id) == added.map(\.id))
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("acme/tool.json").path))
    }

    @Test func removingANoteKeepsItFromComingBack() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        let note = try #require(await book.observe(signals(3), settings: NotesSettings()).first)
        try await book.remove(note.id, in: repo)
        #expect(await book.active(in: repo).isEmpty)
        let again = try await book.observe(signals(6), settings: NotesSettings())
        #expect(again.isEmpty)
        #expect(await book.active(in: repo).isEmpty)
    }

    @Test func editingChangesTextAudienceAndRepos() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        let note = try #require(await book.observe(signals(3), settings: NotesSettings()).first)
        let edited = try await book.edit(
            note.id, in: repo, text: "Use pnpm.", repos: [repo, "acme/site"], audience: .claudeOnly
        )
        #expect(edited?.text == "Use pnpm.")
        #expect(await book.active(in: "acme/site").map(\.text) == ["Use pnpm."])
        #expect(await book.active(in: repo, audience: .everyAgent).isEmpty)
        #expect(await book.active(in: repo, audience: .claudeOnly).count == 1)
        // Dropping a repo takes the note out of that repo's file.
        _ = try await book.edit(note.id, in: repo, repos: [repo])
        #expect(await book.active(in: "acme/site").isEmpty)
    }

    @Test func aNoteYouWriteIsYours() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        let note = try #require(await book.add(text: "  Run mise run test\nbefore pushing ", repos: [repo]))
        #expect(note.origin == .you && note.text == "Run mise run test before pushing")
        #expect(try await book.add(text: "  ", repos: [repo]) == nil)
    }

    @Test func aNoticedPatternCanBeAddedByHand() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try await book.observe(signals(2), settings: NotesSettings(autoAdd: false))
        let candidate = try #require(await book.notes(of: repo).candidates.first)
        let note = try #require(await book.addNoticed(candidate.id, in: repo))
        #expect(note.sessions.count == 2)
        #expect(await book.active(in: repo).count == 1)
    }

    @Test func aDamagedFileReadsAsEmpty() async throws {
        let (book, root) = book()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("acme"),
            withIntermediateDirectories: true
        )
        try "{nope".write(to: root.appendingPathComponent("acme/tool.json"), atomically: true, encoding: .utf8)
        #expect(await book.active(in: repo).isEmpty)
    }
}

struct NotesDeliveryTests {
    private func note(_ text: String, audience: Note.Audience = .everyAgent) -> Note {
        Note(text: text, repos: ["acme/tool"], audience: audience, origin: .heed, addedAt: Date())
    }

    private func worktree(agents: Bool = false, claude: Bool = false, commit: [String] = []) async throws -> String {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("wt-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        for arguments in [
            ["init", "-q", "-b", "main"],
            ["config", "user.email", "t@example.com"],
            ["config", "user.name", "t"],
            ["config", "commit.gpgsign", "false"],
        ] {
            _ = try await ProcessRunner.output("git", ["-C", path] + arguments, caller: "test")
        }
        if agents { try "agents\n".write(toFile: path + "/AGENTS.md", atomically: true, encoding: .utf8) }
        if claude { try "claude\n".write(toFile: path + "/CLAUDE.md", atomically: true, encoding: .utf8) }
        for name in commit {
            try "x".write(toFile: path + "/" + name, atomically: true, encoding: .utf8)
            _ = try await ProcessRunner.output("git", ["-C", path, "add", name], caller: "test")
        }
        if !commit.isEmpty { _ = try await ProcessRunner.output(
            "git",
            ["-C", path, "commit", "-q", "-m", "x"],
            caller: "test"
        ) }
        return path
    }

    private func read(_ path: String) -> String? { try? String(
        contentsOfFile: path + "/CLAUDE.local.md",
        encoding: .utf8
    ) }

    @Test func theFileStartsWithAgentsMdWhenTheRepoHasOneAndNoClaudeMd() async throws {
        let path = try await worktree(agents: true)
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path) == .written)
        let text = try #require(read(path))
        #expect(text.hasPrefix("@AGENTS.md\n"))
        #expect(text.contains("- Use pnpm."))
        #expect(text.contains(NotesDelivery.begin) && text.contains(NotesDelivery.end))
    }

    @Test func noImportWithoutAgentsMdOrWithAClaudeMd() async throws {
        for (agents, claude) in [(false, false), (false, true), (true, true)] {
            let path = try await worktree(agents: agents, claude: claude)
            defer { try? FileManager.default.removeItem(atPath: path) }
            _ = await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path)
            #expect(try #require(read(path)).hasPrefix(NotesDelivery.begin), "agents \(agents) claude \(claude)")
        }
    }

    @Test func theFileIsExcludedFromGitAndNothingIsStaged() async throws {
        let path = try await worktree()
        defer { try? FileManager.default.removeItem(atPath: path) }
        _ = await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path)
        let exclude = try String(contentsOfFile: path + "/.git/info/exclude", encoding: .utf8)
        #expect(exclude.split(separator: "\n").contains("/CLAUDE.local.md"))
        let status = try await ProcessRunner.output("git", ["-C", path, "status", "--porcelain"], caller: "test")
        #expect(status.isEmpty)
        _ = await NotesDelivery.deliver([note("Use pnpm."), note("Run the tests.")], toWorktree: path)
        let again = try String(contentsOfFile: path + "/.git/info/exclude", encoding: .utf8)
        #expect(again.components(separatedBy: "/CLAUDE.local.md").count == 2, "added once")
    }

    @Test func aLinkedWorktreeIsExcludedThroughTheRepo() async throws {
        let main = try await worktree(commit: ["a.txt"])
        let linked = main + "-linked"
        defer {
            try? FileManager.default.removeItem(atPath: main)
            try? FileManager.default.removeItem(atPath: linked)
        }
        _ = try await ProcessRunner.output(
            "git",
            ["-C", main, "worktree", "add", "-q", "-b", "feature/x", linked],
            caller: "test"
        )
        #expect(await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: linked) == .written)
        let status = try await ProcessRunner.output("git", ["-C", linked, "status", "--porcelain"], caller: "test")
        #expect(status.isEmpty)
        #expect(try String(contentsOfFile: main + "/.git/info/exclude", encoding: .utf8).contains("/CLAUDE.local.md"))
    }

    @Test func onlyHeedsBlockIsRewritten() async throws {
        let path = try await worktree()
        defer { try? FileManager.default.removeItem(atPath: path) }
        let mine = "# My own notes\n\nKeep answers short.\n"
        try mine.write(toFile: path + "/CLAUDE.local.md", atomically: true, encoding: .utf8)
        _ = await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path)
        let withBlock = try #require(read(path))
        #expect(withBlock.hasPrefix(mine))
        // Text below the block, added by hand, also stays when the block changes.
        try (withBlock + "\nAfter the block.\n").write(
            toFile: path + "/CLAUDE.local.md",
            atomically: true,
            encoding: .utf8
        )
        #expect(await NotesDelivery.deliver([note("Run the tests.")], toWorktree: path) == .written)
        let changed = try #require(read(path))
        #expect(changed.hasPrefix(mine) && changed.contains("After the block.") && changed.contains("Run the tests."))
        #expect(!changed.contains("Use pnpm."))
        #expect(await NotesDelivery.deliver([note("Run the tests.")], toWorktree: path) == .unchanged)
        // No notes left: the block goes, the rest stays.
        #expect(await NotesDelivery.deliver([], toWorktree: path) == .written)
        let cleared = try #require(read(path))
        #expect(!cleared.contains("heed:notes") && cleared.contains("Keep answers short.") && cleared
            .contains("After the block."))
    }

    @Test func aFileHeedMadeGoesWhenTheLastNoteDoes() async throws {
        let path = try await worktree(agents: true)
        defer { try? FileManager.default.removeItem(atPath: path) }
        _ = await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path)
        #expect(await NotesDelivery.deliver([], toWorktree: path) == .removed)
        #expect(read(path) == nil)
        #expect(await NotesDelivery.deliver([], toWorktree: path) == .unchanged)
    }

    @Test func aTrackedFileIsLeftAlone() async throws {
        let path = try await worktree(commit: ["CLAUDE.local.md"])
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path) == .skipped("tracked by git"))
        #expect(read(path) == "x")
    }

    @Test func aDamagedBlockIsLeftAlone() async throws {
        let path = try await worktree()
        defer { try? FileManager.default.removeItem(atPath: path) }
        let broken = "mine\n\(NotesDelivery.begin)\nhalf written\n"
        try broken.write(toFile: path + "/CLAUDE.local.md", atomically: true, encoding: .utf8)
        guard case .skipped = await NotesDelivery.deliver([note("Use pnpm.")], toWorktree: path) else {
            Issue.record("expected skipped")
            return
        }
        #expect(read(path) == broken)
    }

    @Test func claudeOnlyNotesReachOnlyClaude() {
        let notes = [note("For all."), note("Claude only.", audience: .claudeOnly)]
        #expect(NotesBrief.text(for: notes, agent: "claude") == nil)
        let brief = NotesBrief.text(for: notes, agent: "codex")
        #expect(brief?.contains("For all.") == true && brief?.contains("Claude only.") == false)
        #expect(NotesBrief.text(for: [], agent: "codex") == nil)
    }

    @Test func theBriefSurvivesTheShellAndTOML() {
        let hostile = note("Say \"hi\" `now` $HOME \\ done\nsecond line")
        let brief = NotesBrief.text(for: [hostile], agent: "codex") ?? ""
        #expect(!brief.contains { "\"'`$\\\n".contains($0) })
    }

    @Test func startingAnAgentCarriesTheBriefForOtherAgentsOnly() throws {
        var settings = WorkSettings()
        settings.noteBriefs["acme/tool"] = "How we work: Use pnpm."
        let repo = Repo(org: "acme", name: "tool")
        let codex = try #require(settings.agent("codex"))
        let claude = try #require(settings.agent("claude"))
        #expect(settings.signOffArguments(agent: codex, repo: repo, session: "s").joined(separator: " ")
            .contains("Use pnpm."))
        #expect(settings.signOffArguments(agent: claude, repo: repo, session: "s").isEmpty)
        #expect(settings.signOffArguments(agent: codex, repo: Repo(org: "acme", name: "other"), session: "s").isEmpty)
    }
}

struct NotesSettingsTests {
    @Test func defaultsAreOnAfterThree() {
        #expect(HeedConfig.default.notes == NotesSettings(autoAdd: true, afterSessions: 3))
        let (config, problems) = ConfigLoader.decode(ConfigLoader.defaultSource)
        #expect(problems.isEmpty)
        #expect(config?.notes == NotesSettings())
    }

    @Test func theKeysAreRead() throws {
        let (config, problems) = ConfigLoader.decode("[notes]\nauto_add = false\nafter_sessions = 5\n")
        #expect(problems.isEmpty)
        #expect(config?.notes == NotesSettings(autoAdd: false, afterSessions: 5))
        #expect(!ConfigLoader.decode("[notes]\nafter_sessions = 1\n").1.isEmpty)
        #expect(SettingsCatalog.entry("notes.auto_add") != nil)
        #expect(SettingsCatalog.entry("notes.after_sessions") != nil)
    }
}
