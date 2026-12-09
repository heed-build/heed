import Foundation
@testable import HeedCore
import Testing

/// The one gate every entry point asks (`ExternalGate`): the same answer from each, whatever pressed the button.
struct ExternalGateTests {
    private let docs = Repo(org: "acme", name: "docs")

    private func context(write: Bool? = nil, trusted: [String] = []) -> ExternalGate.Context {
        ExternalGate.Context(viewer: "you", trustedAuthors: { _ in trusted }, memberCanWrite: { _, _ in write })
    }

    private func item(
        _ number: Int, kind: BrowseItem.Kind = .issue, author: String? = "mara", association: String? = "NONE",
        fork: Bool? = nil
    ) -> BrowseItem {
        BrowseItem(
            repo: docs, number: number, kind: kind, title: ExternalText("T", source: .issueTitle, author: .unknown),
            author: author, authorIsBot: false, authorAssociation: association,
            fromFork: kind == .pull ? (fork ?? false) : nil
        )
    }

    private var owner: ExternalGate.Subject { .item(item(1, author: "lee", association: "OWNER")) }
    private var stranger: ExternalGate.Subject { .item(item(2, author: "mara", association: "NONE")) }
    private var unread: ExternalGate.Subject { .place("acme/docs#3") }
    private var forkPull: ExternalGate.Subject {
        .item(item(4, kind: .pull, author: "lee", association: "COLLABORATOR", fork: true))
    }

    /// Every entry point, every mix: each says the same, and holds back anything but all trusted.
    @Test(arguments: ExternalGate.Entry.allCases.filter { !$0.fromRecord })
    func everyEntryPointHoldsBackTheSameWay(entry: ExternalGate.Entry) {
        let ctx = context()
        #expect(ExternalGate.decide([owner], entry: entry, context: ctx).kind == .trusted)
        #expect(ExternalGate.decide([], entry: entry, context: ctx).kind == .trusted)
        #expect(ExternalGate.decide([owner], entry: entry, context: ctx).work == nil)

        let external = ExternalGate.decide([stranger], entry: entry, context: ctx)
        #expect(external.kind == .external)
        #expect(external.holdsBack)
        #expect(external.work?.logins == ["@mara"])

        let fork = ExternalGate.decide([forkPull], entry: entry, context: ctx)
        #expect(fork.kind == .external, "a fork is never trusted, whoever opened it")

        let unknown = ExternalGate.decide([unread], entry: entry, context: ctx)
        #expect(unknown.kind == .unknown)
        #expect(unknown.holdsBack, "unknown is external for anything that executes")
        #expect(unknown.work?.logins == ["someone"])
        #expect(unknown.notice(entry)?.contains("acme/docs#3") == true)

        let mixed = ExternalGate.decide([owner, stranger, unread], entry: entry, context: ctx)
        #expect(mixed.kind == .external, "one external item holds the whole run back")
        #expect(mixed.work?.logins == ["@mara", "someone"])
        #expect(mixed.notice(entry)?.hasPrefix(entry.label) == true)

        let trustedPair = ExternalGate.decide([owner, owner], entry: entry, context: ctx)
        #expect(trustedPair.kind == .trusted)
    }

    @Test func aMemberHoldsBackUntilGhSaysTheyCanWrite() {
        let member = ExternalGate.Subject.item(item(5, kind: .pull, author: "kim", association: "MEMBER"))
        #expect(ExternalGate.decide([member], entry: .browseStart, context: context()).kind == .external)
        #expect(ExternalGate.decide([member], entry: .browseStart, context: context(write: false)).kind == .external)
        #expect(ExternalGate.decide([member], entry: .browseStart, context: context(write: true)).kind == .trusted)
    }

    @Test func aPermissionThatCameWithTheFactsCounts() {
        let authorship = PullAuthorship(author: "kim", association: "MEMBER", crossRepository: false, canWrite: true)
        let subject = ExternalGate.Subject.pull(PullRef(repo: docs, number: 6), authorship: authorship)
        #expect(ExternalGate.decide([subject], entry: .prReaderStart, context: context()).kind == .trusted)
        let denied = PullAuthorship(author: "kim", association: "MEMBER", crossRepository: false, canWrite: false)
        let outcome = ExternalGate.decide(
            [.pull(PullRef(repo: docs, number: 6), authorship: denied)], entry: .prReaderStart, context: context()
        )
        #expect(outcome.kind == .external)
    }

    @Test func aPullRequestNotYetReadIsUnknownAndOneFromAForkIsExternal() {
        let ref = PullRef(repo: docs, number: 7)
        #expect(ExternalGate.decide([.pull(ref, authorship: nil)], entry: .prReaderStart, context: context())
            .kind == .unknown)
        let fork = PullAuthorship(author: "lee", association: "COLLABORATOR", crossRepository: true)
        #expect(ExternalGate.decide([.pull(ref, authorship: fork)], entry: .prReaderStart, context: context())
            .kind == .external)
    }

    @Test func anIssueIsSettledByWhatGhSaysOfItsAuthor() {
        let ref = IssueRef(repo: docs, number: 8)
        let subject = ExternalGate.Subject.issue(ref, author: "mara")
        #expect(ExternalGate.decide([subject], entry: .startWorkLinks, context: context()).kind == .external)
        #expect(ExternalGate.decide([subject], entry: .startWorkLinks, context: context(write: true)).kind == .trusted)
        #expect(ExternalGate.decide([.issue(ref, author: nil)], entry: .startWorkLinks, context: context())
            .kind == .unknown)
        #expect(ExternalGate.decide([.issue(ref, author: "you")], entry: .startWorkLinks, context: context())
            .kind == .trusted)
    }

    @Test func trustedAuthorsAreTrustedHere() {
        let bot = BrowseItem(
            repo: docs, number: 9, kind: .issue, title: ExternalText("T", source: .issueTitle, author: .unknown),
            author: "dependabot[bot]", authorIsBot: true
        )
        #expect(ExternalGate.decide([.item(bot)], entry: .browseStart, context: context()).kind == .external)
        #expect(
            ExternalGate.decide([.item(bot)], entry: .browseStart, context: context(trusted: ["dependabot[bot]"])).kind
                == .trusted
        )
    }

    @Test func aRecordedOriginHoldsBackAndNoRecordDoesNot() {
        for entry in ExternalGate.Entry.allCases.filter(\.fromRecord) {
            #expect(ExternalGate.decide(recorded: nil, entry: entry).kind == .trusted)
            let recorded = ExternalGate.decide(recorded: .external(["@mara", "someone"]), entry: entry)
            #expect(recorded.holdsBack)
            #expect(recorded.work?.logins == ["@mara", "someone"])
        }
    }

    @Test func theGateAgreesWithBrowseOriginForEveryAssociation() {
        for association in ["OWNER", "COLLABORATOR", "MEMBER", "CONTRIBUTOR", "FIRST_TIMER", "NONE", nil] {
            for kind in [BrowseItem.Kind.issue, .pull] {
                for fork in [true, false] {
                    for write in [nil, true, false] as [Bool?] {
                        let one = item(10, kind: kind, association: association, fork: fork)
                        let direct = BrowseOrigin.of(
                            one, viewer: "you", trustedAuthors: [], memberCanWrite: write, use: .acting
                        )
                        let gated = ExternalGate.decide(
                            [.item(one)],
                            entry: .browseStart,
                            context: context(write: write)
                        )
                        #expect(
                            gated.holdsBack == direct.isExternal,
                            "\(association ?? "nil") \(kind) fork \(fork) \(String(describing: write))"
                        )
                    }
                }
            }
        }
    }

    // MARK: Asking gh

    private func source(
        pulls: [Int: PullAuthorship] = [:], issues: [Int: String] = [:], permission: Bool = true,
        asked: Counter = Counter()
    ) -> ExternalGate.Source {
        ExternalGate.Source(
            pullAuthorship: { ref in
                guard let found = pulls[ref.number] else { throw ProbeError.nothing }
                return found
            },
            issueAuthor: { ref in issues[ref.number] },
            canWrite: { _, _ in
                asked.bump()
                return permission
            }
        )
    }

    private enum ProbeError: Error { case nothing }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func bump() { lock.lock(); value += 1; lock.unlock() }
        var count: Int { lock.lock(); defer { lock.unlock() }; return value }
    }

    @Test func resolvingReadsWhatIsMissingAndAsksAMembersPermissionOnce() async {
        let asked = Counter()
        let member = PullAuthorship(author: "kim-gate", association: "MEMBER", crossRepository: false)
        let subjects: [ExternalGate.Subject] = [
            .pull(PullRef(repo: docs, number: 21), authorship: nil), .pull(
                PullRef(repo: docs, number: 22),
                authorship: nil
            ),
            .issue(IssueRef(repo: docs, number: 23), author: nil), .place("acme/docs#24"),
        ]
        let ctx = ExternalGate.Context(viewer: "you", trustedAuthors: { _ in [] })
        let resolved = await ExternalGate.resolve(
            subjects, context: ctx,
            source: source(pulls: [21: member, 22: member], issues: [23: "mara-gate"], asked: asked)
        )
        #expect(resolved[0].facts?.author == "kim-gate")
        #expect(resolved[2].facts?.author == "mara-gate")
        #expect(resolved[3].facts == nil, "a bare place cannot be read")
        #expect(asked.count == 2, "kim once for both pull requests, mara once")
        let outcome = ExternalGate.decide(resolved, entry: .startWorkLinks, context: ctx)
        #expect(outcome.kind == .unknown, "both authors may write, but the bare place cannot be read: \(outcome)")
        #expect(outcome.unresolved == ["acme/docs#24"])
    }

    @Test func aSubjectGhCannotReadIsUnknownAndHoldsBack() async {
        let ctx = ExternalGate.Context(viewer: "you", trustedAuthors: { _ in [] })
        let resolved = await ExternalGate.resolve(
            [.pull(PullRef(repo: docs, number: 31), authorship: nil)], context: ctx, source: source()
        )
        let outcome = ExternalGate.decide(resolved, entry: .prReaderStart, context: ctx)
        #expect(outcome.kind == .unknown)
        #expect(outcome.holdsBack)
    }

    /// GitHub never answers: the ask still ends at its own deadline, with nothing known. The slow source waits on a
    /// gate nobody opens until the check is over, so a gate that held the ask up would hang the test (and the run's
    /// hang guard would name it); no time is asserted.
    @Test func aSlowAnswerDoesNotHoldTheAskUpPastItsTime() async {
        let gate = AsyncStream<Void>.makeStream()
        let slow = ExternalGate.Source(
            pullAuthorship: { _ in
                for await _ in gate.stream {}
                throw ProbeError.nothing
            },
            issueAuthor: { _ in nil }, canWrite: { _, _ in true }
        )
        let resolved = await ExternalGate.resolve(
            [.pull(PullRef(repo: docs, number: 41), authorship: nil)],
            context: ExternalGate.Context(viewer: "you"), seconds: 0.3, source: slow
        )
        gate.continuation.finish()
        #expect(resolved[0].facts == nil)
    }

    // MARK: The recorded origin

    @Test func theOriginRoundTripsAndAnUnknownKindReadsAsExternal() throws {
        let origin = SessionOrigin.external(["@mara", "someone"])
        let data = try JSONEncoder().encode(origin)
        #expect(try JSONDecoder().decode(SessionOrigin.self, from: data) == origin)
        let future = Data(#"{"kind":"quarantined","logins":["@x"]}"#.utf8)
        #expect(try JSONDecoder().decode(SessionOrigin.self, from: future) == .external(["@x"]))
        #expect(SessionOrigin(nil) == nil)
        #expect(SessionOrigin(ExternalWork(logins: ["@a"])) == .external(["@a"]))
    }
}
