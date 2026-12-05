import Foundation
@testable import HeedCore
import Testing

/// The Changes modal's domain: its sources (the worktree, a pull request, all of them), the notes drawn as cards
/// under their lines, a note over a range, and a review comment posted to a pull request.
@Suite(.scratch)
struct DiffModalTests {
    private let repo = Repo(org: "acme", name: "docs")
    private let sample = """
    diff --git a/src/RedirectFile.cs b/src/RedirectFile.cs
    --- a/src/RedirectFile.cs
    +++ b/src/RedirectFile.cs
    @@ -4,4 +4,6 @@ class RedirectFile
         context
    -    old
    +    new one
    +    new two
         tail
    @@ -20,2 +22,3 @@ class RedirectFile
         more
    +    added later
    """

    private func file() throws -> FileDiff {
        try #require(DiffParser.parse(sample, repo: repo).first)
    }

    private func pull(
        _ number: Int, state: PullRequest.State = .open, checks: CheckSummary = CheckSummary(),
        review: ReviewDecision? = nil, draft: Bool = false
    ) -> PullRequest {
        PullRequest(
            ref: PullRef(repo: repo, number: number), title: "Fix \(number)", url: "", state: state, isDraft: draft,
            headBranch: "fix", review: review, checks: checks, unresolvedThreads: 0,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    // MARK: Sources

    @Test func theSourceArgumentRoundTrips() {
        let ref = PullRef(repo: repo, number: 2841)
        for source in [DiffSource.worktree, .allPulls, .pull(ref)] {
            #expect(DiffSource(argument: source.argument) == source)
        }
        #expect(DiffSource.pull(ref).argument == "acme/docs#2841")
        #expect(DiffSource(argument: "nonsense") == nil)
        #expect(DiffSource(argument: "acme#4") == nil)
    }

    @Test func theMenuListsTheWorktreeThenEachOpenPullThenAll() {
        let options = DiffSources.options(
            worktreeSummary: "3 files · +39 −2",
            pulls: [
                pull(2841, checks: CheckSummary(passed: 3, failed: 1), review: .changesRequested),
                pull(1920, checks: CheckSummary(passed: 4), review: .approved),
                pull(7, state: .merged),
            ]
        )
        #expect(options.map(\.title) == ["Worktree", "Pull request #2841", "Pull request #1920", "All open PRs"])
        #expect(options[0].detail == "3 files · +39 −2")
        #expect(options[1].status == "1 failing · changes asked" && options[1].statusIsProblem)
        #expect(options[2].status == "approved · green" && !options[2].statusIsProblem)
        #expect(options[3].detail == "2 open")
    }

    @Test func oneOpenPullHasNoAllEntryAndNoPullsIsJustTheWorktree() {
        #expect(DiffSources.options(worktreeSummary: "", pulls: [pull(1)]).map(\.title) == [
            "Worktree", "Pull request #1",
        ])
        #expect(DiffSources.options(worktreeSummary: "", pulls: []).map(\.title) == ["Worktree"])
    }

    @Test func steppingThroughSourcesWraps() {
        let options = DiffSources.options(worktreeSummary: "", pulls: [pull(1), pull(2)])
        #expect(DiffSources.step(from: .worktree, by: 1, in: options) == .pull(PullRef(repo: repo, number: 1)))
        #expect(DiffSources.step(from: .worktree, by: -1, in: options) == .allPulls)
        #expect(DiffSources.step(from: .allPulls, by: 1, in: options) == .worktree)
    }

    // MARK: Cards under lines

    @Test func aNoteCardSitsUnderTheLastLineOfItsRange() throws {
        let file = try file()
        var note = FeedbackItem.note("both hops", path: file.path, line: 5, lineEnd: 6, repo: repo, lines: [])
        note.status = .queued
        let cards = file.noteCards([note])
        // rows: 0 header, 1 context(4), 2 old, 3 new one(5), 4 new two(6), 5 tail
        #expect(cards.keys.sorted() == [4])
        #expect(cards[4]?.first?.id == note.id)
        #expect(note.noteLocation == "src/RedirectFile.cs:5-6")
    }

    @Test func aSentNoteStaysAsACardButAResolvedOneGoes() throws {
        let file = try file()
        var sent = FeedbackItem.note("a", path: file.path, line: 5, repo: repo, lines: [])
        sent.status = .sent
        var resolved = FeedbackItem.note("b", path: file.path, line: 6, repo: repo, lines: [])
        resolved.status = .resolved
        let cards = file.noteCards([sent, resolved])
        #expect(cards.values.flatMap { $0 }.map(\.id) == [sent.id])
        #expect(cards.values.flatMap { $0 }.first?.state == .sent)
        #expect(!sent.isQueuedNote)
    }

    @Test func aNoteInAnotherFileOrRepoHasNoCardHere() throws {
        let file = try file()
        let other = FeedbackItem.note("x", path: "other.cs", line: 5, repo: repo, lines: [])
        let otherRepo = FeedbackItem.note(
            "y", path: file.path, line: 5, repo: Repo(org: "acme", name: "api"), lines: []
        )
        #expect(file.noteCards([other, otherRepo]).isEmpty)
    }

    @Test func aNoteOnALineTheDiffNoLongerShowsHasNoCard() throws {
        let file = try file()
        #expect(file.noteCards([FeedbackItem.note("x", path: file.path, line: 99, repo: repo, lines: [])]).isEmpty)
    }

    @Test func theBatchPromptNamesTheRangeAndKeepsItsWordsFenced() throws {
        var note = FeedbackItem.note(
            "A page that moved twice has to follow both hops", path: "src/RedirectFile.cs", line: 11, lineEnd: 12,
            repo: repo, lines: [DiffLine(kind: .added, oldNumber: nil, newNumber: 11, text: "x")]
        )
        note.status = .queued
        let prompt = try #require(SessionNotes.prompt([note]))
        #expect(prompt.text.contains("src/RedirectFile.cs:11-12 (you): A page that moved twice"))
    }

    @Test func aPostedReviewCommentIsACardInItsPullsFileOnly() throws {
        var file = try file()
        let ref = PullRef(repo: repo, number: 12)
        let comment = PostedComment(pull: ref, path: file.path, line: 5, lineEnd: nil, text: "why", url: nil)
        // The worktree's diff has no pull: the comment is about that pull's, so it shows only in the pull's own.
        file.pull = 12
        #expect(file.noteCards([], posted: [comment])[3]?.first?.state == .posted)
        file.pull = 99
        #expect(file.noteCards([], posted: [comment]).isEmpty)
        #expect(file.id.hasSuffix("#99/src/RedirectFile.cs"))
    }

    @Test func aRangeThatEndsBeforeItStartsIsOneLine() {
        let item = FeedbackItem.note("x", path: "a.cs", line: 9, lineEnd: 4, repo: nil, lines: [])
        #expect(item.lineEnd == nil)
        #expect(item.noteLocation == "a.cs:9")
    }

    @Test func aNoteOverARangeRoundTripsThroughTheCache() throws {
        let item = FeedbackItem.note("x", path: "a.cs", line: 3, lineEnd: 5, repo: nil, lines: [])
        let data = try JSONEncoder().encode(item)
        #expect(try JSONDecoder().decode(FeedbackItem.self, from: data).lineEnd == 5)
        // A note cached before ranges existed still loads.
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["lineEnd"] = nil
        let old = try JSONSerialization.data(withJSONObject: object)
        #expect(try JSONDecoder().decode(FeedbackItem.self, from: old).lineEnd == nil)
    }

    // MARK: The composer

    @Test func theComposerNamesTheLines() {
        #expect(NoteTitle
            .composer(path: "src/RedirectFile.cs", start: 11, end: 12) == "Lines 11 to 12 · RedirectFile.cs")
        #expect(NoteTitle.composer(path: "src/RedirectFile.cs", start: 11, end: nil) == "Line 11 · RedirectFile.cs")
        #expect(NoteTitle.composer(path: "a.cs", start: 11, end: 11) == "Line 11 · a.cs")
    }

    @Test func theTargetChoiceIsOnlyOfferedInAPullRequest() {
        var draft = HunkNoteDraft(fileID: "f", hunk: 0, row: 0, path: "a.cs", line: 1, repo: nil)
        #expect(!draft.canPostToPR)
        _ = draft.handle(KeyStroke("Tab"))
        #expect(draft.target == .agent)
        draft = HunkNoteDraft(
            fileID: "f", hunk: 0, row: 0, path: "a.cs", line: 1, repo: repo,
            pull: PullRef(repo: repo, number: 3)
        )
        _ = draft.handle(KeyStroke("Tab"))
        #expect(draft.target == .prComment)
        _ = draft.handle(KeyStroke("Tab"))
        #expect(draft.target == .agent)
    }

    @Test func returnAddsToTheBatchAndCommandReturnSendsNow() {
        var draft = HunkNoteDraft(fileID: "f", hunk: 0, row: 0, path: "a.cs", line: 1, repo: nil)
        #expect(draft.handle(KeyStroke("CR")) == .handled, "an empty note is not added")
        draft.paste("check it")
        #expect(draft.handle(KeyStroke("CR")) == .queue(send: false))
        #expect(draft.handle(KeyStroke("CR", .command)) == .queue(send: true))
        #expect(draft.handle(.escape) == .cancel)
    }

    @Test func anEditedNoteStartsWithItsWords() {
        let draft = HunkNoteDraft(
            fileID: "f", hunk: 0, row: 0, path: "a.cs", line: 1, repo: nil, text: "first words", replacing: "note:1"
        )
        #expect(draft.text == "first words")
        #expect(draft.replacing == "note:1")
    }

    // MARK: Lines a review comment is on

    @Test func aCommentOnAddedLinesIsOnTheNewSide() throws {
        let file = try file()
        let span = try #require(file.commentSpan(rows: 3 ... 4))
        #expect(span == ReviewCommentSpan(start: 5, end: 6, side: .right))
        #expect(span.isRange)
    }

    @Test func aCommentOnADeletedLineIsOnTheOldSide() throws {
        let file = try file()
        let span = try #require(file.commentSpan(rows: 2 ... 2))
        #expect(span == ReviewCommentSpan(start: 5, end: 5, side: .left))
        #expect(!span.isRange)
    }

    @Test func aRangeAcrossSidesEndsOnTheNewSide() throws {
        let file = try file()
        let span = try #require(file.commentSpan(rows: 2 ... 4))
        #expect(span == ReviewCommentSpan(start: 5, end: 6, side: .right))
    }

    @Test func aHunkHeaderAloneIsNotAPlaceToComment() throws {
        #expect(try file().commentSpan(rows: 0 ... 0) == nil)
    }

    // MARK: Posting

    @Test func aReviewCommentIsAnchoredToTheHeadAndAsksForARangeOnlyWhenItIsOne() {
        let ref = PullRef(repo: repo, number: 12)
        let one = GitHub.reviewCommentArguments(
            ref, head: "abc123", path: "src/A.cs", span: ReviewCommentSpan(start: 7, end: 7, side: .right), body: "why"
        )
        #expect(one == [
            "api", "-X", "POST", "repos/acme/docs/pulls/12/comments", "-f", "body=why", "-f", "commit_id=abc123",
            "-f", "path=src/A.cs", "-F", "line=7", "-f", "side=RIGHT",
        ])
        let range = GitHub.reviewCommentArguments(
            ref, head: "abc123", path: "src/A.cs", span: ReviewCommentSpan(start: 7, end: 9, side: .left), body: "why"
        )
        #expect(range.suffix(4) == ["-F", "start_line=7", "-f", "start_side=LEFT"])
        #expect(range.contains("line=9"))
    }

    /// A gh that answers the head and the post, and records every call (the real GitHub is never reached).
    private func fakeGh() throws -> (path: String, calls: () throws -> [String]) {
        let dir = try Scratch.folder("heed-review-comment-gh")
        let script = dir.appendingPathComponent("gh")
        try """
        #!/bin/sh
        printf '%s\\n' "$*" >> '\(dir.path)/calls'
        case "$*" in
          *--jq*) printf 'deadbeef\\n' ;;
          *POST*) printf '{"html_url":"https://example.test/acme/docs/pull/12#r1"}' ;;
        esac
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return (script.path, {
            try String(contentsOf: dir.appendingPathComponent("calls"), encoding: .utf8)
                .split(separator: "\n").map(String.init)
        })
    }

    @Test func postingReadsTheHeadThenPostsOnceAndReturnsTheLink() async throws {
        let gh = try fakeGh()
        let url = try await GitHub.$executable.withValue(gh.path) {
            try await GitHub.postReviewComment(
                PullRef(repo: repo, number: 12), path: "src/A.cs",
                span: ReviewCommentSpan(start: 3, end: 3, side: .right), body: "why", caller: "test"
            )
        }
        #expect(url == "https://example.test/acme/docs/pull/12#r1")
        let calls = try gh.calls()
        #expect(calls.count == 2)
        #expect(calls[0].hasPrefix("api repos/acme/docs/pulls/12 --jq .head.sha"))
        #expect(calls[1].contains("-X POST repos/acme/docs/pulls/12/comments"))
        #expect(calls[1].contains("commit_id=deadbeef"))
    }

    @Test func aFailedHeadReadPostsNothing() async throws {
        let dir = try Scratch.folder("heed-review-comment-fail")
        let script = dir.appendingPathComponent("gh")
        try """
        #!/bin/sh
        printf '%s\\n' "$*" >> '\(dir.path)/calls'
        echo 'HTTP 404' >&2
        exit 1
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        await #expect(throws: GitHub.Failure.self) {
            try await GitHub.$executable.withValue(script.path) {
                try await GitHub.postReviewComment(
                    PullRef(repo: repo, number: 12), path: "a", span: ReviewCommentSpan(start: 1, end: 1, side: .right),
                    body: "x", caller: "test"
                )
            }
        }
        let calls = try String(contentsOf: dir.appendingPathComponent("calls"), encoding: .utf8)
            .split(separator: "\n")
        #expect(calls.count == 1, "only the head was asked for")
    }

    // MARK: The scope bar and the modal

    @Test func everySegmentOfTheScopeBarHasACommandArgumentThatNamesIt() {
        for scope in DiffScope.cycle {
            #expect(DiffScope(argument: scope.argument) == scope)
        }
        #expect(DiffScope(argument: "STAGED") == .staged)
        #expect(DiffScope(argument: "nonsense") == nil)
        #expect(DiffScope.cycle.map(\.argument) == ["all", "committed", "staged", "unstaged"])
    }

    @Test func theChangesModalNamesItselfZoomAndATypedNoteInsert() {
        #expect(ModeName(mode: .normal, changes: true) == .zoom)
        #expect(ModeName(mode: .normal) == .normal)
        #expect(ModeName(mode: .normal, typingNote: true, changes: true) == .insert)
        #expect(ModeName(mode: .visual, changes: true) == .visual, "selecting lines keeps VISUAL")
    }

    @Test func theDiffKeysDoNotClashWithTheGlobalOnes() throws {
        let keys = DefaultKeys.scoped["diff"] ?? []
        let notations = keys.map(\.0)
        #expect(Set(notations).count == notations.count, "a key is bound twice in the diff scope")
        #expect(notations.contains("]s") && notations.contains("[s") && notations.contains("s"))
        // `]p` stays the global next-PR: the diff overlay's pull request sources use `]s`.
        #expect(!notations.contains("]p"))
    }

    // The scope bar did not respond to the mouse: its segments were drawn, not wired. This reads the view's source (the
    // app target cannot be linked here, as `HoverAffordanceGuardTests` does) so the wiring cannot quietly go again.
    private var viewSource: String {
        get throws {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
            return try String(
                contentsOf: root.appendingPathComponent("Sources/HeedApp/Views/DiffView.swift"), encoding: .utf8
            )
        }
    }

    @Test func theScopeBarsSegmentsRunTheScopeCommandOnAClick() throws {
        let source = try viewSource
        let bar = try #require(source.range(of: "ForEach(DiffScope.cycle"))
        let after = String(source[bar.upperBound...].prefix(400))
        #expect(after.contains(".clickRuns(CommandInvocation(name: \"diff.scope\""), "a segment is not a button")
        #expect(after.contains("scope.argument"))
    }

    /// The diff draws no bar of its own: its keys are the shared modal's footer (key hints, no buttons).
    @Test func theDiffHasNoBottomBarOfItsOwnOnlyTheModalsFooter() throws {
        let source = try viewSource
        #expect(!source.contains("private var footer"))
        #expect(source.contains("hints: modalHints"), "the diff's keys are the modal's footer hints")
        #expect(source.contains("HeedModal("))
    }

    @Test func everyNoteButtonIsWiredToTheModel() throws {
        let source = try viewSource
        for press in [".cancel", ".addToBatch", ".sendNow"] {
            #expect(source.contains("model.pressDiffNote(\(press))"), "\(press) is not a button")
        }
        #expect(source.contains("diff.send") && source.contains("diff.note.edit") && source
            .contains("diff.note.remove"))
        #expect(source.contains("model.composeDiffNote(row: index)"), "the gutter's + is not wired")
    }
}
