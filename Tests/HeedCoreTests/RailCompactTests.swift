import Foundation
@testable import HeedCore
import Testing

/// The compact rail: its pills, the timeline's spine and picked version, the popout's chips, filter and groups, and
/// how a port is worded.
struct RailCompactTests {
    private let repo = Repo(org: "acme", name: "docs-toolkit")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func session() -> Session {
        Session(
            id: "s1", title: "Fix anchors", repos: [repo], branch: "fix", agent: "claude",
            state: ObservedState(.working),
            lastActivity: now
        )
    }

    // MARK: Pills

    @Test func pillsShowOnlyWhatHasSomethingToSay() {
        let summary = RailSummary(lead: "What", why: "Because", how: nil, affects: ["A", "B"], repos: ["x", "y", "z"])
        #expect(summary.pills.map(\.label) == ["Why", "Affects 2", "3 repos"])
        #expect(RailSummary(lead: "What").pills.isEmpty)
        #expect(RailSummary(repos: ["x"]).pills.map(\.label) == ["1 repo"])
    }

    @Test func affectsCarriesTheWhyLineAndWhereTheComponentsAre() throws {
        let summary = RailSummary(why: "Because", affects: ["Map"], inRepos: "docs-toolkit", repos: ["docs-toolkit"])
        let popover = try #require(summary.popover(.affects))
        #expect(popover.chips == ["Map"] && popover.why == "Because" && popover.heading == "Affects · in docs-toolkit")
        #expect(summary.popover(.how) == nil)
    }

    @Test func nextPillWrapsAndSkipsWhatIsNotShown() {
        let summary = RailSummary(why: "w", how: "h")
        #expect(summary.next(after: nil) == .why)
        #expect(summary.next(after: .why) == .how)
        #expect(summary.next(after: .how) == .why)
        #expect(summary.next(after: .repos) == .why)
    }

    @Test func theLeadComesFromThePanel() {
        var panel = SummaryPanel(affects: [], count: 0)
        panel.legacy = "old words"
        #expect(RailSummary.of(panel: panel, repos: [repo]).lead == "old words")
        panel.what = "structured"
        #expect(RailSummary.of(panel: panel, repos: [repo]).lead == "structured")
    }

    // MARK: Timeline

    private func versions() -> [LedgerVersion] {
        var first = LedgerEntry(id: "s1", title: "Fix", repos: [], branch: "b", agent: "claude", startedAt: now)
        first.what = "One"
        first.why = "Because"
        first.affects = ["A"]
        var second = first
        second.what = "Two"
        second.affects = ["A", "B"]
        return [
            LedgerVersion(session: "s1", writtenAt: now.addingTimeInterval(-7200), trigger: nil, entry: first),
            LedgerVersion(session: "s1", writtenAt: now.addingTimeInterval(-3600), trigger: "PR merged", entry: second),
        ]
    }

    @Test func theSpineIsOldestFirstAndMarksWhatAVersionChanged() {
        var session = session()
        session.createdAt = now.addingTimeInterval(-10000)
        let merged = PullRequest(
            ref: PullRef(repo: repo, number: 5), title: "T", url: "", state: .merged, isDraft: false, headBranch: "b",
            review: nil, checks: CheckSummary(), unresolvedThreads: 0, updatedAt: now.addingTimeInterval(-1800)
        )
        let events = RailTimeline.spine(session: session, versions: versions(), pulls: [merged])
        #expect(events.map(\.title) == ["Session started", "v1 · first version", "v2 · PR merged", "Merged"])
        #expect(events[1].chips.isEmpty)
        #expect(events[2].chips == ["What changed", "Affects 1"])
    }

    @Test func aVersionDetailMarksWhatItAddedAndQuotesWhatItReplaced() throws {
        let detail = try #require(RailTimeline.detail(of: versions(), at: 1))
        #expect(detail.whatWas == "One" && detail.what == "Two" && detail.previousLabel == "v1")
        #expect(detail.affects.map(\.added) == [false, true])
        let first = try #require(RailTimeline.detail(of: versions(), at: 0))
        #expect(first.isFirst && first.whatWas == nil)
        #expect(RailTimeline.detail(of: [], at: 0) == nil)
        #expect(RailTimeline.detail(of: versions(), at: 9)?.label == "v2 · PR merged")
    }

    @Test func aPullEventShowsTheVersionBeforeIt() throws {
        var session = session()
        session.createdAt = now.addingTimeInterval(-10000)
        let merged = PullRequest(
            ref: PullRef(repo: repo, number: 5), title: "T", url: "", state: .merged, isDraft: false, headBranch: "b",
            review: nil, checks: CheckSummary(), unresolvedThreads: 0, updatedAt: now.addingTimeInterval(-1800)
        )
        let events = RailTimeline.spine(session: session, versions: versions(), pulls: [merged])
        #expect(RailTimeline.version(for: events[3], in: events) == 1)
        #expect(RailTimeline.version(for: events[0], in: events) == 0)
        #expect(RailTimeline.step(0, by: -1, count: 2) == 0 && RailTimeline.step(0, by: 1, count: 2) == 1)
        #expect(RailTimeline.step(1, by: 1, count: 2) == 1)
    }

    // MARK: Lists

    private func pull(
        _ number: Int, _ state: PullRequest.State, daysAgo: Double = 0, failed: Int = 0, review: ReviewDecision? = nil
    ) -> PullRequest {
        PullRequest(
            ref: PullRef(repo: repo, number: number), title: "Pull \(number)", url: "", state: state, isDraft: false,
            headBranch: "b", review: review, checks: CheckSummary(passed: 3, failed: failed), unresolvedThreads: 0,
            updatedAt: now.addingTimeInterval(-daysAgo * 86400)
        )
    }

    private func rows() -> [RailLists.Row] {
        let all = [
            pull(1, .open, failed: 1), pull(2, .open, review: .approved), pull(3, .merged, daysAgo: 2),
            pull(4, .merged, daysAgo: 20), pull(5, .closed, daysAgo: 1),
        ]
        return RailLists.pullRows(all.map(\.ref), pull: { ref in all.first { $0.ref == ref } }, checked: { _ in now })
    }

    @Test func groupsAreByStateThenWeekAndEmptyOnesAreLeftOut() {
        let groups = RailLists.groups(rows(), chip: .all, query: "", now: now)
        #expect(groups.map(\.title) == ["Open", "Merged this week", "Closed this week", "Earlier"])
        // What needs you leads the open group.
        #expect(groups[0].rows.map(\.number) == [1, 2])
        #expect(RailLists.groups(rows(), chip: .merged, query: "", now: now).map(\.title) == [
            "Merged this week",
            "Earlier",
        ])
    }

    @Test func chipsCountAndNarrow() {
        let rows = rows()
        #expect(RailLists.count(.all, in: rows) == 5 && RailLists.count(.open, in: rows) == 2)
        #expect(RailLists.count(.merged, in: rows) == 2 && RailLists.count(.needsMe, in: rows) == 1)
        #expect(RailLists.groups(rows, chip: .needsMe, query: "", now: now).flatMap(\.rows).map(\.number) == [1])
        #expect(RailLists.Chip.offered(for: .issues) == [.all, .open, .closed])
        #expect(RailLists.Chip.all.next(in: .issues) == .open && RailLists.Chip.closed.next(in: .issues) == .all)
    }

    @Test func theFilterNeedsEveryWordAndFindsANumber() {
        let rows = rows()
        #expect(RailLists.groups(rows, chip: .all, query: "pull 3", now: now).flatMap(\.rows).map(\.number) == [3])
        #expect(RailLists.groups(rows, chip: .all, query: "#4", now: now).flatMap(\.rows).map(\.number) == [4])
        #expect(RailLists.groups(rows, chip: .all, query: "nothing here", now: now).isEmpty)
    }

    @Test func checkedAgoNamesTheOldestRead() {
        var rows = rows()
        rows[0].checkedAt = now.addingTimeInterval(-4 * 60)
        #expect(RailLists.checked(rows, now: now) == "checked 4 min ago")
        #expect(RailLists.checked([], now: now) == nil)
        rows[0].checkedAt = now.addingTimeInterval(-3 * 3600)
        #expect(RailLists.checked(rows, now: now) == "checked 3 h ago")
    }

    @Test func aPullWithNoDetailsNeedsYou() {
        let refs = [PullRef(repo: repo, number: 9)]
        let rows = RailLists.pullRows(refs, pull: { _ in nil }, checked: { _ in nil })
        #expect(rows[0].needsMe && rows[0].word == "no details")
    }

    @Test func issuesAreOpenOrClosed() {
        let open = IssueRef(repo: repo, number: 1)
        let closed = IssueRef(repo: repo, number: 2)
        let rows = RailLists.issueRows([open, closed]) { ref in
            IssueInfo(title: "Issue \(ref.number)", closed: ref == closed, updatedAt: now.addingTimeInterval(-86400))
        }
        #expect(RailLists.groups(rows, chip: .all, query: "", now: now).map(\.title) == ["Open", "Closed this week"])
    }

    @Test func ageReadsInTheRightColumn() {
        #expect(RailLists.age(now.addingTimeInterval(-2 * 3600), now: now) == "2 h")
        #expect(RailLists.age(now.addingTimeInterval(-3 * 86400), now: now) == "3 d")
        #expect(RailLists.age(.distantPast, now: now) == "")
        #expect(RailLists.move(0, by: -1, count: 3) == 0 && RailLists.move(2, by: 1, count: 3) == 2)
    }

    // MARK: Ports

    @Test func aChipNamesThePortAndWhatIsBehindIt() {
        let page = PortEntry(
            id: "1:5173", session: "s1", pane: nil, port: 5173, pid: 48211, processName: "node", since: now,
            source: .process, answer: PortAnswer(
                scheme: "http",
                status: 200,
                kind: .page,
                title: ExternalText("vite", source: .pageTitle, author: .unknown)
            )
        )
        let api = PortEntry(
            id: "2:8080", session: "s1", pane: nil, port: 8080, pid: 48307, processName: "dotnet",
            since: now.addingTimeInterval(-60), source: .process,
            answer: PortAnswer(scheme: "http", status: 404, kind: .api)
        )
        #expect(PortChips.chip(page) == ":5173 vite" && PortChips.chip(api) == ":8080 dotnet")
        #expect(PortChips.detail(api) == "dotnet · pid 48307 · no page · 404 on /")
        #expect(PortChips.age(api, now: now) == "1 m")
        #expect(PortChips.split([page, api, page, api, page]).more == 2)
    }

    @Test func aLongPageTitleGivesWayToTheProcess() {
        let long = PortEntry(
            id: "1:3000", session: "s1", pane: nil, port: 3000, pid: 7, processName: "node", since: now,
            source: .process,
            answer: PortAnswer(
                scheme: "http",
                status: 200,
                kind: .page,
                title: ExternalText("A very long page title indeed", source: .pageTitle, author: .unknown)
            )
        )
        #expect(PortChips.chip(long) == ":3000 node")
    }

    @Test func aPortThatIsNotHTTPHasNothingToOpen() {
        let database = PortEntry(
            id: "3:5432", session: "s1", pane: nil, port: 5432, pid: 1, processName: "postgres", since: now,
            source: .process, speaksHTTP: false
        )
        #expect(!PortChips.opens(database) && PortChips.detail(database).hasSuffix("not HTTP"))
    }
}
