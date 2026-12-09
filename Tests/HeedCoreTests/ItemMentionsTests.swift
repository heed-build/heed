import Foundation
@testable import HeedCore
import Testing

/// A goal item that names a pull request or an issue without its URL is still about someone's work.
struct ItemMentionsTests {
    private let docs = Repo(org: "acme", name: "docs")
    private let web = Repo(org: "acme", name: "web")

    @Test func aFullNameIsAPlaceWhateverTheGoalsRepos() {
        #expect(ItemMentions.find(in: "Look at globex/api#12 first", repos: []) == [.place("globex/api#12")])
        #expect(ItemMentions.find(in: "globex/api#12 and globex/api#12 again", repos: [docs, web]) == [
            .place("globex/api#12"),
        ])
    }

    @Test func aRepoNameIsTheGoalsRepoByThatNameOrUnresolved() {
        #expect(ItemMentions.find(in: "port docs#4", repos: [docs, web]) == [.place("acme/docs#4")])
        #expect(ItemMentions.find(in: "port DOCS#4", repos: [docs]) == [.place("acme/docs#4")])
        #expect(ItemMentions.find(in: "port api#4", repos: [docs, web]) == [.unresolved("api#4")])
        let twin = Repo(org: "globex", name: "docs")
        #expect(ItemMentions.find(in: "port docs#4", repos: [docs, twin]) == [.unresolved("docs#4")])
    }

    @Test func aBareNumberIsTheOneRepoOfTheGoalOrUnresolved() {
        #expect(ItemMentions.find(in: "review #14", repos: [docs]) == [.place("acme/docs#14")])
        #expect(ItemMentions.find(in: "review #14", repos: [docs, docs]) == [.place("acme/docs#14")], "one repo, twice")
        #expect(ItemMentions.find(in: "review #14", repos: [docs, web]) == [.unresolved("#14")])
        #expect(ItemMentions.find(in: "review #14", repos: []) == [.unresolved("#14")])
    }

    @Test func prAndIssueWordsNameTheirKind() {
        #expect(ItemMentions.find(in: "finish PR 12", repos: [docs]) == [.pull(PullRef(repo: docs, number: 12))])
        #expect(ItemMentions.find(in: "see pull request #12", repos: [docs]) == [.pull(PullRef(
            repo: docs,
            number: 12
        ))])
        #expect(ItemMentions.find(in: "close issue #7", repos: [docs]) == [.issue(IssueRef(repo: docs, number: 7))])
        #expect(ItemMentions.find(in: "finish PR 12", repos: [docs, web]) == [.unresolved("PR 12")])
    }

    @Test func aUrlIsLeftToPromptLinkAndItsFragmentIsNotAMention() {
        let text = "https://github.com/acme/docs/pull/3#issuecomment-9 and https://github.com/acme/docs/issues/4"
        #expect(ItemMentions.find(in: text, repos: [docs]).isEmpty)
    }

    @Test func nothingNamedIsNothingFound() {
        #expect(ItemMentions.find(in: "Fix the anchors in the guide", repos: [docs]).isEmpty)
        #expect(ItemMentions.find(in: "version 1.2 of C#", repos: [docs]).isEmpty)
    }

    @Test func aGoalsReposAreThoseItsLinksAndTrackerName() {
        func item(_ link: GoalItem.Link) -> GoalItem {
            GoalItem(id: "g/x", goal: "g", title: "x", source: .you, links: [link], createdAt: Date())
        }
        let repos = ItemMentions.repos(
            of: [item(.init(.pr, "acme/docs#3")), item(.init(.issue, "Acme/Docs#4")), item(.init(.session, "s1"))],
            tracker: "globex/plans"
        )
        #expect(repos.map(\.slug) == ["acme/docs", "globex/plans"])
    }

    // MARK: Through the gate

    private var context: ExternalGate.Context {
        ExternalGate.Context(viewer: "you", trustedAuthors: { _ in [] }, memberCanWrite: { _, _ in nil })
    }

    private func source(
        pull: @escaping @Sendable (PullRef) throws -> PullAuthorship,
        issue: @escaping @Sendable (IssueRef) throws -> String? = { _ in nil }
    ) -> ExternalGate.Source {
        .init(
            pullAuthorship: { try pull($0) }, issueAuthor: { try issue($0) }, canWrite: { _, _ in false }
        )
    }

    private struct Unreadable: Error {}

    @Test func aMentionThatNamesNoOneRepoHoldsBackAsUnknown() {
        let subjects = ItemMentions.find(in: "review #14", repos: [docs, web]).map(\.subject)
        let outcome = ExternalGate.decide(subjects, entry: .goalWorker, context: context)
        #expect(outcome.kind == .unknown)
        #expect(outcome.holdsBack)
        #expect(outcome.unresolved == ["#14"])
    }

    @Test func aNamedPullRequestFromAStrangerIsExternalOnceRead() async {
        let subjects = ItemMentions.find(in: "review PR 14", repos: [docs]).map(\.subject)
        let read = await ExternalGate.resolve(
            subjects, context: context,
            source: source { _ in PullAuthorship(
                author: "newbie",
                association: "FIRST_TIME_CONTRIBUTOR",
                crossRepository: true
            ) }
        )
        let outcome = ExternalGate.decide(read, entry: .goalWorker, context: context)
        #expect(outcome.kind == .external)
        #expect(outcome.work?.logins == ["@newbie"])
    }

    @Test func aPlaceWithNoKindIsAskedAsAPullRequestThenAnIssue() async {
        let subjects = ItemMentions.find(in: "docs#5 and docs#6", repos: [docs]).map(\.subject)
        let read = await ExternalGate.resolve(
            subjects, context: context,
            source: source(
                pull: { ref in
                    if ref.number == 5 { return PullAuthorship(
                        author: "you",
                        association: "OWNER",
                        crossRepository: false
                    ) }
                    throw Unreadable()
                },
                issue: { _ in "stranger" }
            )
        )
        let outcome = ExternalGate.decide(read, entry: .goalWorker, context: context)
        #expect(outcome.kind == .external, "docs#6 is an issue by someone who cannot be shown to write")
        #expect(Set(outcome.externals.keys) == ["acme/docs#6"])
    }

    @Test func aPlaceNothingCanReadStaysUnknown() async {
        let subjects = ItemMentions.find(in: "docs#5", repos: [docs]).map(\.subject)
        let read = await ExternalGate.resolve(
            subjects,
            context: context,
            source: source(pull: { _ in throw Unreadable() })
        )
        let outcome = ExternalGate.decide(read, entry: .goalWorker, context: context)
        #expect(outcome.kind == .unknown)
        #expect(outcome.unresolved == ["acme/docs#5"])
    }
}
