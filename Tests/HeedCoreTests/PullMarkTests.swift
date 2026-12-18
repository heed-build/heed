import Foundation
@testable import HeedCore
import Testing

@Suite("The calm row's PR mark: six states, the most pressing PR, and a tooltip that keeps everything it said")
struct PullMarkTests {
    private static let repo = Repo(org: "acme", name: "docs")
    private static func ref(_ number: Int) -> PullRef { PullRef(repo: repo, number: number) }

    @Test("Every PilotStatus maps to one of the six states")
    func mapping() {
        let red: [PilotStatus] = [.stuck("no session"), .stalled(rounds: 3), .conflicted("behind main"), .failing(2)]
        for status in red {
            #expect(PullMark.of(status) == .failing)
        }
        #expect(PullMark.of(.changes(2)) == .changes)
        #expect(PullMark.of(.green) == .ready)
        let quiet: [PilotStatus] = [.feeding, .pending, .draft, .passing, .paused(until: nil), .unwatched]
        for status in quiet {
            #expect(PullMark.of(status) == .quiet)
        }
        #expect(PullMark.of(nil) == .none)
        #expect(PullMark.of(.closed(merged: false)) == .none)
        #expect(PullMark.of(.closed(merged: true)) == .merged)
    }

    @Test("A merged PR shows its check only while the agent is not done")
    func mergedRule() {
        #expect(PullMark.of(.closed(merged: true), agentDone: false) == .merged)
        #expect(PullMark.of(.closed(merged: true), agentDone: true) == .none)
        // Only merged is hidden: a failing PR still shows on a done row.
        #expect(PullMark.of(.failing(1), agentDone: true) == .failing)
    }

    @Test("A merge verdict lifts a quiet mark to ready, and never hides a worse one")
    func readyToMerge() {
        #expect(PullMark.of(.pending, readyToMerge: true) == .ready)
        #expect(PullMark.of(.failing(1), readyToMerge: true) == .failing)
        #expect(PullMark.of(.changes(1), readyToMerge: true) == .changes)
    }

    @Test("The most pressing PR wins, and the first wins a tie")
    func mostPressing() {
        let entries = [
            PullMark.Entry(ref: Self.ref(1), status: .green),
            PullMark.Entry(ref: Self.ref(2), status: .changes(1)),
            PullMark.Entry(ref: Self.ref(3), status: .failing(1), detail: "lint"),
            PullMark.Entry(ref: Self.ref(4), status: .conflicted("behind main")),
            PullMark.Entry(ref: Self.ref(5), status: .closed(merged: true)),
        ]
        #expect(PullMark.mostPressing(entries)?.ref.number == 3)
        #expect(PullMark.mostPressing([]) == nil)
        #expect(PullMark.of(PullMark.mostPressing(entries)?.status) == .failing)
        // Merged ranks last: with an open PR beside it the open one decides.
        let mixed = [
            PullMark.Entry(ref: Self.ref(5), status: .closed(merged: true)),
            PullMark.Entry(ref: Self.ref(6), status: .pending),
        ]
        #expect(PullMark.of(PullMark.mostPressing(mixed)?.status) == .quiet)
    }

    @Test("The summary names the count and the most pressing PR")
    func summary() {
        let entries = [
            PullMark.Entry(ref: Self.ref(44), status: .failing(1), detail: "lint"),
            PullMark.Entry(ref: Self.ref(52), status: .pending),
        ]
        #expect(PullMark.summary(entries) == "2 PRs · most pressing: #44 failing: lint")
        #expect(PullMark.summary([entries[0]]) == "#44 failing: lint")
        #expect(PullMark.summary([PullMark.Entry(ref: Self.ref(7), status: .conflicted("behind main"))])
            == "#7 conflicts: behind main")
        #expect(PullMark.summary([PullMark.Entry(ref: Self.ref(49), status: .closed(merged: true))]) == "#49 merged")
        #expect(PullMark.summary([]) == nil)
        #expect(PullMark.words(.failing(3)) == "3 checks failing")
        #expect(PullMark.words(.green) == "ready to merge")
    }

    private static func pull(_ number: Int, failed: Int = 0, threads: Int = 0, review: ReviewDecision? = nil)
        -> PullRequest
    {
        PullRequest(
            ref: ref(number), title: "PR \(number)", url: "https://example.test/\(number)", state: .open,
            isDraft: false,
            headBranch: "b\(number)", review: review, checks: CheckSummary(passed: 3, failed: failed, pending: 0),
            unresolvedThreads: threads, updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    @Test("The tooltip keeps every line the old pips' hover said, and adds the summary on top")
    func tooltipSuperset() {
        let pulls = [Self.pull(44, failed: 1), Self.pull(33, threads: 2, review: .changesRequested)]
        let pips = PullGlance.pips(pulls.map(\.ref)) { ref in
            pulls.first { $0.ref == ref }
        } working: { $0.number == 44 }
        let strip = PullGlance.strip(pips)
        let old = PullGlance.hover(strip)
        #expect(!old.isEmpty)
        let tip = PullMark.tooltip(summary: "2 PRs · most pressing: #44 failing: lint", strip: strip)
        #expect(tip.hasPrefix("2 PRs · most pressing: #44 failing: lint\n"))
        #expect(tip.contains(old))
        for line in old.split(separator: "\n") {
            #expect(tip.contains(line))
        }
        // Counts (four or more PRs) are kept as well.
        let many = PullGlance.strip((1 ... 5).map { number in
            PullGlance.Pip(
                ref: Self.ref(number), title: "t", state: .running, comments: 1, changesRequested: false,
                working: false, isDraft: false, review: nil, checks: CheckSummary(passed: 0, failed: 0, pending: 1)
            )
        })
        #expect(PullMark.tooltip(summary: "x", strip: many).contains(PullGlance.hover(many)))
        // Nothing to say: no stray newline.
        #expect(PullMark.tooltip(summary: nil, strip: .empty) == "")
    }

    @Test("The external glyph says what the chip said and adds the trust note; the title names the other repos")
    func rowTips() {
        let old = "Started from work by mira-k, an external contributor: no installs or setup ran."
        let tip = SessionRowTips.external(who: "mira-k")
        #expect(tip.hasPrefix(old))
        #expect(tip.contains("From an external contributor: heed reads it but runs nothing from it."))
        let extra = [Repo(org: "acme", name: "ingest"), Repo(org: "acme", name: "markgraph")]
        let title = SessionRowTips.title("fix-redirects", alsoTouching: extra)
        #expect(title.hasPrefix("fix-redirects"))
        // What the `+N` pill's hover said is still in it.
        #expect(title.contains(RepoGlance.names(extra)))
        #expect(title.contains("Also touches: ingest"))
        #expect(SessionRowTips.title("fix-redirects", alsoTouching: []) == "fix-redirects")
    }
}
