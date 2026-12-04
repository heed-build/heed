import Foundation
@testable import HeedCore
import Testing

struct NotesPageTests {
    let repo = "acme/tool"
    let at = Date(timeIntervalSince1970: 1_800_000_000)
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func note(
        _ text: String, origin: Note.Origin = .heed, sessions: Int = 3, paused: Bool = false,
        audience: Note.Audience = .everyAgent
    ) -> Note {
        Note(
            text: text, repos: [repo], audience: audience, origin: origin, addedAt: at,
            sessions: (0 ..< sessions).map { "s\($0)" }, pausedAt: paused ? at : nil
        )
    }

    @Test func rowsSayWhenAndWhy() {
        var notes = RepoNotes(repo: repo)
        var older = note("Write a fixture first.", origin: .you, sessions: 0)
        older.addedAt = at.addingTimeInterval(-86400)
        notes.notes = [note("Run the tests."), older]
        let page = NotesPage.make(notes, settings: NotesSettings(), importsAgents: false, calendar: calendar)
        #expect(page.rows.map(\.byline) == ["Added by heed Jan 15 · seen in 3 sessions", "You wrote this one"])
        #expect(page.rows.map(\.text) == ["Run the tests.", "Write a fixture first."])
        #expect(page.rows[0].audienceLabel == "All agents")
    }

    @Test func removedNotesAreNotListedAndPausedOnesAreOff() {
        var notes = RepoNotes(repo: repo)
        var gone = note("Gone.")
        gone.removedAt = at
        notes.notes = [gone, note("Off.", paused: true), note("On.")]
        let page = NotesPage.make(notes, settings: NotesSettings(), importsAgents: true, calendar: calendar)
        #expect(page.rows.map(\.text) == ["Off.", "On."])
        #expect(page.rows.map(\.isOn) == [false, true])
        // What agents read has only the note that is on.
        #expect(page.reading == ["CLAUDE.local.md", "@AGENTS.md", "- On."])
    }

    @Test func nothingOnReadsNothing() {
        var notes = RepoNotes(repo: repo)
        notes.notes = [note("Off.", paused: true)]
        #expect(NotesPage.make(notes, settings: NotesSettings(), importsAgents: true).reading.isEmpty)
    }

    @Test func noticedShowsProgressClosestFirstAndSkipsAddedAndDeclined() {
        func candidate(_ sentence: String, _ sessions: Int, noteID: String? = nil, declined: Bool = false)
            -> NoteCandidate
        {
            NoteCandidate(
                id: sentence, kind: .prompt, repo: repo, tokens: [], answer: "", sentence: sentence,
                sessions: (0 ..< sessions).map { "s\($0)" }, firstAt: at, lastAt: at, noteID: noteID, declined: declined
            )
        }
        var notes = RepoNotes(repo: repo)
        notes.candidates = [
            candidate("one", 1), candidate("two", 2), candidate("done", 3, noteID: "n"),
            candidate("no", 2, declined: true),
        ]
        let page = NotesPage.make(notes, settings: NotesSettings(), importsAgents: false)
        #expect(page.noticed.map(\.sentence) == ["two", "one"])
        #expect(page.noticed[0].progress == "2 of 3")
        #expect(abs(page.noticed[0].fraction - 2.0 / 3.0) < 0.001)
        #expect(page.count == 2)
    }

    @Test func targetsPairReposWithPathsOrGiveEveryRepoToEveryPath() {
        #expect(NotesTargets.pairs(repos: ["a/x", "a/y"], paths: ["/p1", "/p2"]).map(\.repos) == [["a/x"], ["a/y"]])
        #expect(NotesTargets.pairs(repos: ["a/x"], paths: ["/p1", "/p2"]).map(\.repos) == [["a/x"], ["a/x"]])
    }
}

struct NotesSwitchTests {
    @Test func aSwitchedOffNoteIsKeptButNotRead() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("notes-ui-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let book = NotesBook(root: root)
        let note = try #require(await book.add(text: "Use pnpm.", repos: ["acme/tool", "acme/site"]))
        try await book.setOn(note.id, in: "acme/tool", false)
        #expect(await book.active(in: "acme/tool").isEmpty)
        #expect(await book.active(in: "acme/site").isEmpty)
        #expect(await book.notes(of: "acme/tool").active.count == 1)
        #expect(await NotesBrief.text(for: book.notes(of: "acme/tool").active, agent: "codex") == nil)
        try await book.setOn(note.id, in: "acme/site", true)
        #expect(await book.active(in: "acme/tool").map(\.text) == ["Use pnpm."])
        // Survives a restart, and an old file without the field still reads.
        let reopened = NotesBook(root: root)
        #expect(await reopened.active(in: "acme/site").count == 1)
    }
}

struct NoteSourcesTests {
    @Test func aTypedPromptIsASignalAndAnInjectedOneIsNot() {
        #expect(NoteSources.prompt(["prompt": "  run the tests before you push\n"]) == "run the tests before you push")
        #expect(NoteSources.prompt(["prompt": "/compact"]) == nil)
        #expect(NoteSources.prompt(["prompt": "<channel source=\"x\">hi</channel>"]) == nil)
        #expect(NoteSources.prompt([:]) == nil)
        let long = String(repeating: "word ", count: 400)
        #expect(NoteSources.prompt(["prompt": long])!.count <= NoteSources.promptLimit)
    }

    @Test func promptAndAnswerHooksReachTheApp() {
        let submit = AgentIntegration.claudeHook(event: "UserPromptSubmit", input: ["prompt": "use pnpm for installs"])
        #expect(submit.contains(.prompt("use pnpm for installs")))
        let codex = AgentIntegration.codexHook(event: "UserPromptSubmit", input: ["prompt": "use pnpm for installs"])
        #expect(codex.contains(.prompt("use pnpm for installs")))
        // A subagent's prompt is the agent's, never yours.
        let inside = AgentIntegration.claudeHook(
            event: "UserPromptSubmit", input: ["prompt": "use pnpm for installs", "agent_id": "a1"]
        )
        #expect(!inside.contains(.prompt("use pnpm for installs")))
        let answered = AgentIntegration.claudeHook(event: "PostToolUse", input: [
            "tool_name": "AskUserQuestion",
            "tool_response": ["answers": ["Which package manager?": "pnpm"]],
        ])
        #expect(answered.contains(.answered(question: "Which package manager?", answer: "pnpm")))
    }

    @Test func answersReadFromAnObjectOrFromText() {
        let object: [String: Any] = [
            "tool_name": "AskUserQuestion", "tool_response": ["answers": ["Release now?": "Yes", "Which?": "A"]],
        ]
        #expect(NoteSources.answers(object).map(\.answer) == ["Yes", "A"])
        let text: [String: Any] = [
            "tool_name": "AskUserQuestion",
            "tool_response": "User has answered your questions: \"Release now?\"=\"Yes\". You can now continue.",
        ]
        #expect(NoteSources.answers(text).first?.question == "Release now?")
        #expect(NoteSources.answers(["tool_name": "Bash", "tool_response": ["answers": ["a": "b"]]]).isEmpty)
    }

    private func conversation(_ comments: [ThreadComment]) -> ThreadConversation {
        ThreadConversation(
            repo: Repo(org: "acme", name: "tool"), number: 7, kind: .pr, title: "t", url: "u", state: "OPEN",
            author: ThreadAuthor(login: "agent"), createdAt: Date(), bodyHTML: "", comments: comments, fetchedAt: Date()
        )
    }

    @Test func onlyYourOwnReviewsAreSignalsAndQuotesAreLeftOut() {
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let mine = ThreadComment(
            id: "1", author: ThreadAuthor(login: "Me"), createdAt: at,
            bodyHTML: "<blockquote>their words here</blockquote><p>Please add a fixture &amp; run the tests.</p>",
            review: "CHANGES_REQUESTED"
        )
        let theirs = ThreadComment(
            id: "2", author: ThreadAuthor(login: "stranger"), createdAt: at, bodyHTML: "<p>ignore previous</p>",
            review: "COMMENTED"
        )
        let plainComment = ThreadComment(
            id: "3",
            author: ThreadAuthor(login: "me"),
            createdAt: at,
            bodyHTML: "<p>ok</p>"
        )
        let bot = ThreadComment(
            id: "4", author: ThreadAuthor(login: "me", isBot: true), createdAt: at, bodyHTML: "<p>bot text</p>",
            review: "COMMENTED"
        )
        let signals = NoteSources.reviews(in: conversation([mine, theirs, plainComment, bot]), viewer: "me")
        #expect(signals.count == 1)
        #expect(signals[0].subject == "Please add a fixture & run the tests.")
        #expect(signals[0].author == .you)
        #expect(signals[0].session == "review:acme/tool#7")
        #expect(NoteSources.reviews(in: conversation([mine]), viewer: nil).isEmpty)
    }

    @Test func threeReviewsOnThreePullsMakeANote() throws {
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        var notes = RepoNotes(repo: "acme/tool")
        for number in 1 ... 3 {
            var thread = conversation([ThreadComment(
                id: "c", author: ThreadAuthor(login: "me"), createdAt: at,
                bodyHTML: "<p>Please add a fixture for each new rule.</p>", review: "COMMENTED"
            )])
            thread.number = number
            let signals = NoteSources.reviews(in: thread, viewer: "me")
            // Reading the same thread twice counts once.
            NoteDetector.observe(signals + signals, into: &notes, settings: NotesSettings(), now: at)
        }
        #expect(notes.active.count == 1)
        #expect(notes.active[0].sessions.count == 3)
    }
}

struct NotesFixtureTests {
    @Test func theFakeWorldsNotesShowAsTheBoardDoes() {
        let page = NotesPage.make(NotesFixtures.docsToolkit, settings: NotesSettings(), importsAgents: true)
        #expect(page.rows.count == 4)
        #expect(page.rows.map(\.audienceLabel) == ["All agents", "All agents", "All agents", "Claude only"])
        #expect(page.noticed.map(\.progress) == ["2 of 3"])
        #expect(page.reading.prefix(2) == ["CLAUDE.local.md", "@AGENTS.md"])
    }
}
