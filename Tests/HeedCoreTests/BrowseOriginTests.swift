import Foundation
@testable import HeedCore
import Testing

/// The one notion of an external contribution, and that it agrees with what decides a run.
struct BrowseOriginTests {
    private let docs = Repo(org: "acme", name: "docs")

    private func item(
        _ kind: BrowseItem.Kind = .issue, author: String? = "mara", association: String? = "NONE", bot: Bool = false,
        fork: Bool? = nil
    ) -> BrowseItem {
        BrowseItem(
            repo: docs, number: 4, kind: kind, title: ExternalText("T", source: .issueTitle, author: .unknown),
            author: author, authorIsBot: bot, authorAssociation: association, fromFork: kind == .pull ? fork : nil
        )
    }

    private func origin(
        _ item: BrowseItem, viewer: String? = "you", trusted: [String] = [], write: Bool? = nil,
        use: BrowseOrigin.Use = .acting
    ) -> BrowseOrigin {
        BrowseOrigin.of(item, viewer: viewer, trustedAuthors: trusted, memberCanWrite: write, use: use)
    }

    @Test func yourOwnItemIsTrustedWhateverTheAssociationAndTheCase() {
        #expect(origin(item(author: "YOU", association: "NONE")) == .trusted)
        #expect(origin(item(.pull, author: "you", association: "NONE", fork: true)) == .trusted)
    }

    @Test func ownersAndCollaboratorsAreTrustedStrangersAreNot() {
        #expect(origin(item(association: "OWNER")) == .trusted)
        #expect(origin(item(association: "COLLABORATOR")) == .trusted)
        for association in ["CONTRIBUTOR", "FIRST_TIME_CONTRIBUTOR", "FIRST_TIMER", "NONE", "MANNEQUIN", nil] {
            #expect(origin(item(association: association)).isExternal, "\(association ?? "nil")")
        }
    }

    @Test func aMemberIsTrustedOnlyOnceGhSaysTheyCanWrite() {
        let member = item(association: "MEMBER")
        #expect(origin(member).isExternal, "acting: not known is external")
        #expect(origin(member, write: false).isExternal)
        #expect(origin(member, write: true) == .trusted)
        #expect(origin(member, use: .listing) == .trusted, "a list does not wait for gh")
        #expect(origin(member, write: false, use: .listing).isExternal, "but what gh said still counts")
    }

    @Test func trustedAuthorsNameAPersonOrABotButNeverTheOtherKind() {
        #expect(origin(item(association: "NONE"), trusted: ["Mara"]) == .trusted)
        #expect(origin(item(association: "MEMBER"), trusted: ["mara"], write: false) == .trusted)
        let bot = item(author: "dependabot[bot]", association: nil, bot: true)
        #expect(origin(bot).isExternal)
        #expect(origin(bot, trusted: ["dependabot[bot]"]) == .trusted)
        #expect(origin(bot, trusted: ["dependabot"]).isExternal, "a plain entry never trusts a bot")
    }

    @Test func aPullRequestFromAForkIsExternalWhoeverOpenedIt() {
        #expect(origin(item(.pull, association: "COLLABORATOR", fork: true)).isExternal)
        #expect(origin(item(.pull, association: "OWNER", fork: true), trusted: ["mara"]).isExternal)
        #expect(origin(item(.pull, association: "COLLABORATOR", fork: false)) == .trusted)
        #expect(origin(item(.pull, association: "COLLABORATOR", fork: true)).external?.fork == true)
    }

    @Test func aForkThatIsNotKnownIsExternalWhenActingAndForAStrangerInAList() {
        let unknown = item(.pull, association: "COLLABORATOR", fork: nil)
        #expect(origin(unknown).isExternal)
        #expect(origin(unknown, use: .listing) == .trusted)
        #expect(origin(item(.pull, association: "CONTRIBUTOR", fork: nil), use: .listing).isExternal)
    }

    @Test func anAuthorHeedDoesNotKnowIsExternal() {
        #expect(origin(item(author: nil)).isExternal)
        #expect(origin(item(author: nil), use: .listing).isExternal)
        #expect(origin(item(author: "mara"), viewer: nil).isExternal, "no viewer means nobody is you")
    }

    @Test func itemsCachedBeforeTheAssociationWasKeptUseTheTitlesStamp() {
        var old = item(association: nil)
        old.title = ExternalText("T", source: .issueTitle, author: .init(login: "mara", trust: .collaborator))
        #expect(origin(old) == .trusted)
        old.title = ExternalText("T", source: .issueTitle, author: .init(login: "mara", trust: .stranger))
        #expect(origin(old).isExternal)
    }

    @Test func theWordsSayWho() throws {
        let info = try #require(origin(item(association: "FIRST_TIME_CONTRIBUTOR")).external)
        #expect(info.association == "first-time contributor" && info.handle == "@mara")
        #expect(info.why == "@mara isn't a collaborator")
        #expect(info.banner(.issue) == [
            "From an external contributor (mara, first-time contributor). heed reads it but runs nothing from it: "
                + "Chat only, no installs, builds or tests, no setup scripts.",
        ])
        let fork = try #require(origin(item(.pull, association: "CONTRIBUTOR", fork: true)).external)
        #expect(fork.banner(.pull).count == 2)
        #expect(fork.banner(.pull)[0].contains("(mara, contributor, from a fork)"))
        #expect(fork.banner(.pull)[1] == "Its branch is checked out with hooks, symlinks and LFS off.")
    }

    /// Every input the rule reads, in every combination: an author (you, in another case, a person, a bot, a bot's
    /// name on a human, nobody), each association GitHub has and none, a bot flag, a permission `gh` may or may not
    /// have
    /// given, a `trusted_authors` list of each shape, a viewer or none, and a fork, not a fork or not known.
    private static let authors: [String?] = ["mara", "you", "YOU", "dependabot[bot]", "dependabot", nil]
    private static let associations: [String?] = [
        "OWNER", "MEMBER", "COLLABORATOR", "CONTRIBUTOR", "FIRST_TIME_CONTRIBUTOR", "FIRST_TIMER", "NONE", "MANNEQUIN",
        nil,
    ]
    private static let lists: [[String]] = [
        [], ["mara"], ["MARA"], ["dependabot[bot]"], ["dependabot"], ["mara", "dependabot[bot]"],
    ]
    private static let permissions: [Bool?] = [nil, true, false]
    private static let viewers: [String?] = ["you", nil]

    /// A run's verdict is the one rule: for every combination, `BrowseTrust` (what decides a run), `ExternalGate` (what
    /// every other entry point asks) and `BrowseOrigin` say the same, and for a pull request so does `PullTrust` (the
    /// pilot's, in the Watch view).
    @Test func oneDefinitionOfExternalAcrossRunGateAndPilotForEveryCombination() {
        var checked = 0
        for association in Self.associations {
            for author in Self.authors {
                for write in Self.permissions {
                    for trusted in Self.lists {
                        for viewer in Self.viewers {
                            let bot = author?.hasSuffix("[bot]") == true
                            let context = ExternalGate.Context(
                                viewer: viewer, trustedAuthors: { _ in trusted }, memberCanWrite: { _, _ in write }
                            )
                            // An issue.
                            let issue = item(.issue, author: author, association: association, bot: bot)
                            let verdict = BrowseTrust.issue(
                                issue,
                                viewer: viewer,
                                canWrite: write,
                                trustedAuthors: trusted
                            )
                            let outcome = ExternalGate.decide([.item(issue)], entry: .browseStart, context: context)
                            // A run's failed or missing ask counts as no write access: compare what the gate says of
                            // that.
                            let asked = ExternalGate.Context(
                                viewer: viewer, trustedAuthors: { _ in trusted },
                                memberCanWrite: { _, _ in write ?? false }
                            )
                            let askedOutcome = ExternalGate.decide([.item(issue)], entry: .browseStart, context: asked)
                            let label = "issue \(author ?? "nil") \(association ?? "nil") write \(String(describing: write)) \(trusted) viewer \(viewer ?? "nil")"
                            #expect(askedOutcome.holdsBack == !verdict.trusted, "\(label)")
                            #expect(outcome.kind != .unknown, "\(label)")
                            checked += 1
                            for fork in [false, true, nil] as [Bool?] {
                                let pull = item(.pull, author: author, association: association, bot: bot, fork: fork)
                                let pullOutcome = ExternalGate.decide(
                                    [.item(pull)],
                                    entry: .browseStart,
                                    context: context
                                )
                                let pullLabel = "pull \(author ?? "nil") \(association ?? "nil") fork \(String(describing: fork)) write \(String(describing: write)) \(trusted) viewer \(viewer ?? "nil")"
                                // `PullTrust` is the pilot's rule over the same facts.
                                let pilot = PullTrust.author(
                                    login: author, trust: .from(association: association, isBot: bot), fork: fork,
                                    viewer: viewer, canWrite: write, trustedAuthors: trusted
                                )
                                // (An author nobody can name is external here, and by `PullTrust` only through its
                                // association: the one place the two read differently, and the safer one is this.)
                                if author != nil {
                                    #expect(pullOutcome.holdsBack == !pilot.trusted, "\(pullLabel)")
                                    #expect(BrowseOrigin.of(
                                        pull, viewer: viewer, trustedAuthors: trusted, memberCanWrite: write
                                    ).isExternal == !pilot.trusted, "\(pullLabel)")
                                } else {
                                    #expect(pullOutcome.holdsBack, "\(pullLabel)")
                                }
                                // And the run's own verdict, for a pull request whose fork is known.
                                if let fork {
                                    let authorship = PullAuthorship(
                                        author: author, association: association, crossRepository: fork, isBot: bot,
                                        canWrite: write, headSHA: "abc"
                                    )
                                    let run = BrowseTrust.pull(authorship, viewer: viewer, trustedAuthors: trusted)
                                    #expect(run.trusted == !pullOutcome.holdsBack, "\(pullLabel)")
                                    #expect(run.canPush == !fork, "\(pullLabel)")
                                    #expect(run.headSHA == "abc", "\(pullLabel)")
                                    #expect(!run.text.isEmpty, "\(pullLabel)")
                                }
                                checked += 1
                            }
                        }
                    }
                }
            }
        }
        #expect(checked == Self.associations.count * Self.authors.count * 3 * Self.lists.count * 2 * 4)
    }
}
