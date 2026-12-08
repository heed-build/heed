import Foundation
@testable import HeedCore
import Testing

/// A session started from a prompt that links PRs and issues tracks the PRs and lists the issues.
struct PromptLinkAdoptTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let repo = Repo(org: "acme", name: "docs")
    private let prompt = """
    Finish https://github.com/acme/docs/pull/7 and look at https://github.com/acme/docs/issues/12,
    not https://github.com/acme/docs/pull/9
    """

    private func session(chat: Bool = false) -> Session {
        Session(
            id: "s", title: "t", prompt: prompt, repos: chat ? [] : [repo], branch: chat ? "" : "feature/x",
            agent: "claude", agentSessionID: nil, state: ObservedState(.idle, source: .guessed), activity: "starting",
            lastActivity: now, workspace: chat ? .chat(ChatFolder(.scratch, path: "/tmp/c")) : .worktrees
        )
    }

    @Test func prsAreTrackedAndIssuesListedWithTheReason() {
        var session = session()
        let left = PromptLink.adopt(prompt, into: &session, at: now)
        #expect(left.isEmpty)
        #expect(session.trackedPRs == [PullRef(repo: repo, number: 7), PullRef(repo: repo, number: 9)])
        #expect(session.issues == [IssueRef(repo: repo, number: 12)])
        let lines = session.timeline.map(\.text)
        #expect(lines.contains("tracking PR docs#7 (named in the prompt)"))
        #expect(lines.contains("linked issue docs#12 (named in the prompt)"))
    }

    @Test func aPRAnotherSessionHasStaysThere() {
        var session = session()
        let theirs = PullRef(repo: repo, number: 7)
        let left = PromptLink.adopt(prompt, into: &session, taken: [theirs], at: now)
        #expect(left == [theirs])
        #expect(session.trackedPRs == [PullRef(repo: repo, number: 9)])
    }

    @Test func aChatTakesNothing() {
        var chat = session(chat: true)
        PromptLink.adopt(prompt, into: &chat, at: now)
        #expect(chat.trackedPRs.isEmpty && chat.issues.isEmpty && chat.timeline.isEmpty)
    }

    @Test func anIssueTakenOffByHandStaysOff() {
        var session = session()
        session.hiddenIssues = [IssueRef(repo: repo, number: 12)]
        PromptLink.adopt(prompt, into: &session, at: now)
        #expect(session.issues.isEmpty)
    }

    @Test func aPromptWithoutLinksChangesNothing() {
        var session = session()
        PromptLink.adopt("just do it", into: &session, at: now)
        #expect(session.trackedPRs.isEmpty && session.issues.isEmpty && session.timeline.isEmpty)
    }
}
