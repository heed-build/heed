import Foundation
@testable import HeedCore
import Testing

/// A pull request's review threads in the diff modal: under the line they are about (or under the file), as text a
/// person reads, open or resolved, and which of them the agent is told about.
struct ThreadCardsTests {
    private let repo = Repo(org: "acme", name: "docs")
    private var ref: PullRef { PullRef(repo: repo, number: 7) }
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
    diff --git a/docs/index.md b/docs/index.md
    --- a/docs/index.md
    +++ b/docs/index.md
    @@ -1,1 +1,2 @@
     intro
    +more
    """

    private var files: [FileDiff] { DiffParser.parse(sample, repo: repo) }

    private func thread(
        _ id: String, path: String = "src/RedirectFile.cs", line: Int? = 5, by author: String = "boss",
        _ trust: ExternalText.Trust = .owner, resolved: Bool = false, body: String? = nil
    ) -> ReviewThread {
        ReviewThread(
            id: id, isResolved: resolved, path: path, line: line, author: author, body: body ?? "Fix \(id)", diff: [],
            replies: 0, url: nil, trust: trust
        )
    }

    private func detail(_ threads: [ReviewThread]) -> PullDetail {
        PullDetail(
            ref: ref, title: "t", body: "", author: "me", baseBranch: "main", headBranch: "b", additions: 0,
            deletions: 0, commitCount: 1, headSHA: "abc", reviews: [], threads: threads, failingChecks: [],
            checks: CheckSummary(), closes: [], fetchedAt: Date()
        )
    }

    private func pipeline(_ threads: [ReviewThread], auto: AutoFeed = .ask) -> PullFeedback {
        var pipeline = PullFeedback(ref: ref, autoFeed: auto)
        pipeline.merge(detail(threads))
        return pipeline
    }

    // MARK: Reading a comment

    @Test func aCommentReadsAsTextWithItsCodeKeptAsCode() {
        let markdown = """
        <!-- reviewer-bot: id 4411 -->
        ## Heads up

        **Case** matters: see [the docs](https://example.com/slugs) and `Slugify`.

        - first
        - second

        ```suggestion
        var slug = Slugify(fragment);
        ```
        """
        #expect(ReadableComment.blocks(markdown) == [
            .text("Heads up"),
            .text("Case matters: see the docs and Slugify."),
            .text("• first\n• second"),
            .code("var slug = Slugify(fragment);", suggestion: true),
        ])
        #expect(!ReadableComment.plain(markdown).contains("<!--"))
        #expect(ReadableComment.plain(markdown).contains("Suggested change:\nvar slug"))
    }

    @Test func htmlAndImagesGoAndAnUnclosedFenceStaysCode() {
        let blocks = ReadableComment
            .blocks("<details><summary>Why</summary>\nIt breaks.\n</details>\n![shot](http://x/y.png)\n```\nlet a = 1")
        #expect(blocks == [.text("Why\nIt breaks.\nshot"), .code("let a = 1", suggestion: false)])
    }

    // MARK: Where a thread sits

    @Test func aThreadSitsUnderItsLineAndOneOffTheDiffUnderItsFile() throws {
        let file = try #require(files.first)
        let threads = [
            thread("on-line", line: 5), thread("elsewhere", line: 90), thread("outdated", line: nil),
            thread("other-file", path: "docs/index.md", line: 2),
        ]
        let layout = ThreadCards.layout(for: file, threads: threads, pipeline: pipeline(threads))
        let row = try #require(file.row(forNewLine: 5))
        #expect(layout.byRow[row]?.map(\.id) == ["on-line"])
        #expect(layout.onFile.map(\.id) == ["elsewhere", "outdated"])
        #expect(layout.all.count == 3)
    }

    @Test func aResolvedThreadIsShownAsResolvedAndDoesNotCountAsOpen() throws {
        let file = try #require(files.first)
        let threads = [thread("open", line: 5), thread("done", line: 6, resolved: true)]
        let state = pipeline(threads)
        let layout = ThreadCards.layout(for: file, threads: threads, pipeline: state)
        #expect(layout.all.map(\.stateText) == ["open", "resolved"])
        let counts = ThreadCards.counts(threads: threads, pipeline: state)
        #expect(counts.open == 1)
        // Resolved on GitHub since heed last looked: the pipeline says so too.
        var later = state
        later.merge(detail([thread("open", line: 5, resolved: true), thread("done", line: 6, resolved: true)]))
        #expect(ThreadCards.counts(threads: threads, pipeline: later).open == 0)
    }

    // MARK: What the agent is told

    @Test func aBotsCommentIsNeverSentUntilYouPickIt() throws {
        let bot = thread("bot", by: "lint[bot]", .bot)
        let mate = thread("mate", line: 6, by: "mate", .collaborator)
        var state = pipeline([bot, mate], auto: .auto)
        // On Auto the collaborator's comment is queued by itself; the bot's waits, and says so.
        #expect(state.prompt()?.display.contains("Fix mate") == true)
        #expect(state.prompt()?.display.contains("Fix bot") == false)
        var card = ThreadCards.card(bot, pipeline: state)
        #expect(card.isBot && card.state == .open)
        #expect(card.outsideNote == "not sent automatically: @lint[bot] is a bot")
        #expect(try !#require(state.items.first { $0.id == "bot" }).isInBatch)
        // A new fetch does not queue it either.
        state.merge(detail([bot, mate]))
        #expect(state.items.first { $0.id == "bot" }?.status == .new)
        // Picking is the explicit action.
        let r1330 = state.pick("bot")
        #expect(r1330)
        card = ThreadCards.card(bot, pipeline: state)
        #expect(card.state == .picked && card.outsideNote == nil)
        #expect(state.items.first { $0.id == "bot" }?.isInBatch == true)
        let sent = try #require(state.prompt()).rendered(nonce: "n")
        #expect(sent.contains("trust=\"bot\" source=\"thread\" id=\"n\">Fix bot</external n>"))
        // And taking it back out takes it out of the message.
        let r1410 = state.pick("bot")
        #expect(r1410)
        #expect(state.prompt()?.display.contains("Fix bot") == false)
    }

    @Test func pickingAndSkippingMoveAThreadInAndOutOfTheBatchAndNothingElse() {
        let mate = thread("mate", by: "mate", .collaborator)
        var state = pipeline([mate])
        #expect(state.items[0].status == .new && !state.items[0].isInBatch)
        let r1500 = state.pick("mate")
        #expect(r1500 && state.items[0].isInBatch)
        let r1520 = state.skip("mate")
        #expect(r1520)
        #expect(!state.items[0].isInBatch && state.skipped == ["mate"])
        #expect(ThreadCards.card(mate, pipeline: state).state == .skipped)
        // Picking a skipped thread brings it back.
        let r1570 = state.pick("mate")
        #expect(r1570 && state.skipped.isEmpty)
        // Sent threads, unknown ids and anything that is not a review thread are left alone.
        state.markSent(at: "abc")
        #expect(ThreadCards.card(mate, pipeline: state).state == .sent)
        let r1620 = state.pick("mate")
        let r1631 = state.skip("mate")
        let r1642 = state.pick("nope")
        #expect(!r1620 && !r1631 && !r1642)
        var check = pipeline([])
        check.items.append(FeedbackItem(id: "check:lint", kind: .check(name: "lint"), text: "x", status: .new))
        #expect(!check.pick("check:lint") && !check.skip("check:lint"))
    }

    @Test func aSkippedThreadSurvivesTheCacheAndOldCachesLoadWithoutIt() throws {
        var state = pipeline([thread("t", by: "mate", .collaborator)])
        state.skip("t")
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(PullFeedback.self, from: data).skipped == ["t"])
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["skipped"] = nil
        let old = try JSONSerialization.data(withJSONObject: object)
        #expect(try JSONDecoder().decode(PullFeedback.self, from: old).skipped.isEmpty)
    }

    @Test func theBatchHoldsQueuedNotesAndPickedThreadsOnly() {
        let mate = thread("mate", by: "mate", .collaborator)
        var state = pipeline([mate, thread("stranger", line: 6, by: "x", .stranger)])
        let note = FeedbackItem.note("tidy", path: "a", line: 1, repo: nil, lines: [])
        var sentNote = note
        sentNote.status = .sent
        #expect(note.isInBatch && !sentNote.isInBatch)
        state.pick("mate")
        #expect(state.items.filter(\.isInBatch).map(\.id) == ["mate"])
    }

    // MARK: Walking the threads

    @Test func firstOpenThreadAndStepsFollowTheDiffAndWrap() throws {
        let threads = [
            thread("late", line: 23), thread("early", line: 5), thread("done", line: 6, resolved: true),
            thread("md", path: "docs/index.md", line: 2), thread("gone", path: "docs/index.md", line: nil),
        ]
        let state = pipeline(threads)
        let places = ThreadCards.locations(files: files, threads: threads, pipeline: state)
        #expect(places.map(\.id) == ["early", "late", "gone", "md"])
        #expect(places.first?.file == 0)
        #expect(places.first(where: { $0.id == "gone" })?.row == nil)
        let all = ThreadCards.locations(files: files, threads: threads, pipeline: state, unresolvedOnly: false)
        #expect(all.map(\.id).contains("done"))
        let first = try #require(places.first)
        let next = try #require(ThreadCards.step(from: (first.file, first.row ?? 0), by: 1, in: places))
        #expect(next.id == "late")
        let last = try #require(places.last)
        #expect(ThreadCards.step(from: (last.file, last.row ?? 0), by: 1, in: places)?.id == "early")
        #expect(ThreadCards.step(from: (first.file, first.row ?? 0), by: -1, in: places)?.id == "md")
        #expect(ThreadCards.step(from: (0, 0), by: 1, in: []) == nil)
    }

    @Test func theKeysActOnTheThreadUnderTheCursorElseTheFocusedOneOnTheFile() throws {
        let file = try #require(files.first)
        let threads = [thread("here", line: 5), thread("file", line: nil)]
        let layout = ThreadCards.layout(for: file, threads: threads, pipeline: pipeline(threads))
        let row = try #require(file.row(forNewLine: 5))
        #expect(ThreadCards.target(in: layout, row: row, focus: nil)?.id == "here")
        #expect(ThreadCards.target(in: layout, row: 0, focus: "file")?.id == "file")
        #expect(ThreadCards.target(in: layout, row: 0, focus: nil) == nil)
    }
}
