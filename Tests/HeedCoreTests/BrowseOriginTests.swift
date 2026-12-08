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

    /// The notion is the one a run is decided by: for every combination, the same answer as `BrowseTrust`.
    @Test func itAgreesWithBrowseTrustForEveryCombination() {
        let associations: [String?] = ["OWNER", "MEMBER", "COLLABORATOR", "CONTRIBUTOR", "FIRST_TIMER", "NONE", nil]
        let authors = ["mara", "you", "dependabot[bot]"]
        for association in associations {
            for author in authors {
                for write in [nil, true, false] as [Bool?] {
                    for trusted in [[], ["mara"], ["dependabot[bot]"]] as [[String]] {
                        let bot = author.hasSuffix("[bot]")
                        let issue = item(.issue, author: author, association: association, bot: bot)
                        // The run asks gh about everyone who is not you or a bot, so an issue's answer is always there
                        // (a failed ask counts as no write access).
                        let canWrite = author == "you" || bot ? nil : write ?? false
                        let verdict = BrowseTrust.issue(
                            issue,
                            viewer: "you",
                            canWrite: canWrite,
                            trustedAuthors: trusted
                        )
                        #expect(
                            BrowseOrigin.of(
                                issue, viewer: "you", trustedAuthors: trusted, memberCanWrite: canWrite
                            ).isExternal == !verdict.trusted,
                            "issue \(author) \(association ?? "nil") write \(String(describing: write)) \(trusted)"
                        )
                        for fork in [false, true] {
                            let pull = item(.pull, author: author, association: association, bot: bot, fork: fork)
                            let authorship = PullAuthorship(
                                author: author, association: association, crossRepository: fork, isBot: bot,
                                canWrite: association == "MEMBER" ? write : nil
                            )
                            let pulled = BrowseTrust.pull(authorship, viewer: "you", trustedAuthors: trusted)
                            let answer = BrowseOrigin.of(
                                pull, viewer: "you", trustedAuthors: trusted,
                                memberCanWrite: association == "MEMBER" ? write : nil
                            )
                            #expect(
                                answer.isExternal == !pulled.trusted,
                                "pull \(author) \(association ?? "nil") fork \(fork) write \(String(describing: write)) \(trusted)"
                            )
                            #expect(BrowseOrigin.of(pulled, item: pull).isExternal == !pulled.trusted)
                        }
                    }
                }
            }
        }
    }
}
