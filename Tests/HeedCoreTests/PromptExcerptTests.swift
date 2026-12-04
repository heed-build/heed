import Foundation
@testable import HeedCore
import Testing

/// A prompt quoted on one line turns its links into chips (board `prompt-cases`).
struct PromptExcerptTests {
    private let repo = Repo(org: "acme", name: "docs-toolkit")

    @Test func aLeadingIssueIsAChipThenTheWords() {
        let tokens = PromptExcerpt.tokens("https://github.com/acme/docs-toolkit/issues/88 Fix the broken anchors")
        #expect(tokens == [
            .issue(IssueRef(repo: repo, number: 88), url: "https://github.com/acme/docs-toolkit/issues/88"),
            .text("Fix the broken anchors"),
        ])
    }

    @Test func aPullOnItsOwnIsOneChip() {
        let tokens = PromptExcerpt.tokens("https://github.com/acme/docs-toolkit/pull/2841")
        #expect(tokens == [.pull(
            PullRef(repo: repo, number: 2841),
            url: "https://github.com/acme/docs-toolkit/pull/2841"
        )])
    }

    @Test func aPullWithAPathAfterItStillIsThePull() {
        let tokens = PromptExcerpt.tokens("look at https://github.com/acme/docs-toolkit/pull/12/files#diff-1 now")
        #expect(tokens.count == 3)
        #expect(tokens[1] == .pull(
            PullRef(repo: repo, number: 12),
            url: "https://github.com/acme/docs-toolkit/pull/12"
        ))
    }

    @Test func anotherSiteIsHostAndPathEndWithNoQuery() {
        let tokens = PromptExcerpt.tokens(
            "https://docs.example.com/guide/install/getting-started/prerequisites?utm_source=news&ref=abc123 summarise"
        )
        #expect(tokens == [
            .link(
                host: "docs.example.com",
                tail: "…/prerequisites",
                url: "https://docs.example.com/guide/install/getting-started/prerequisites"
            ),
            .text("summarise"),
        ])
    }

    @Test func aLinkInTheMiddleStaysThere() {
        let tokens = PromptExcerpt
            .tokens("Check what https://api.example.com/v2/search?q=redirect&limit=50 returns for moved pages")
        #expect(tokens == [
            .text("Check what"),
            .link(host: "api.example.com", tail: "…/search", url: "https://api.example.com/v2/search"),
            .text("returns for moved pages"),
        ])
    }

    @Test func severalLinksLeadAsChipsAndACount() {
        let tokens = PromptExcerpt.tokens(
            "https://github.com/acme/ingest/issues/12 https://github.com/acme/ingest/issues/14 https://github.com/acme/ingest/pull/20 do these together"
        )
        #expect(tokens.count == 4)
        #expect(tokens[0] == .issue(
            IssueRef(repo: Repo(org: "acme", name: "ingest"), number: 12),
            url: "https://github.com/acme/ingest/issues/12"
        ))
        #expect(tokens[1] == .issue(
            IssueRef(repo: Repo(org: "acme", name: "ingest"), number: 14),
            url: "https://github.com/acme/ingest/issues/14"
        ))
        #expect(tokens[2] == .more(1))
        #expect(tokens[3] == .text("do these together"))
    }

    @Test func twoLinksAreTwoChipsWithNoCountAndScatteredOnesGatherUp() {
        let tokens = PromptExcerpt.tokens("compare https://a.example.com/x with https://b.example.com/y please")
        #expect(tokens.count == 3)
        #expect(tokens.last == .text("compare with please"))
        #expect(!tokens.contains { if case .more = $0 { true } else { false } })
    }

    @Test func noLinkIsJustTheWordsOnOneLine() {
        #expect(PromptExcerpt
            .tokens("Fix the broken\nanchors   in the guide") == [.text("Fix the broken anchors in the guide")])
        #expect(PromptExcerpt.tokens("") == [])
    }

    @Test func theSameLinkTwiceIsOneChip() {
        let tokens = PromptExcerpt.tokens("https://x.example.com/a https://x.example.com/a?utm=1 go")
        #expect(tokens == [.link(host: "x.example.com", tail: "/a", url: "https://x.example.com/a"), .text("go")])
    }

    @Test func brackets_stopsAndCredentialsAreDropped() {
        let tokens = PromptExcerpt.tokens("(see https://user:secret@docs.example.com/a/b/?token=1.) ok")
        #expect(tokens[1] == .link(host: "docs.example.com", tail: "…/b", url: "https://docs.example.com/a/b"))
        for token in tokens {
            #expect(token.url?.contains("secret") != true)
            #expect(token.url?.contains("token") != true)
        }
    }

    @Test func aWordThatIsNotHttpIsText() {
        #expect(PromptExcerpt
            .tokens("ftp://x.example.com/a javascript:alert(1)") ==
            [.text("ftp://x.example.com/a javascript:alert(1)")])
    }

    @Test func aLongPathEndIsCut() {
        let tokens = PromptExcerpt.tokens("https://x.example.com/a/\(String(repeating: "z", count: 60))")
        guard case let .link(_, tail, _) = tokens[0] else {
            Issue.record("not a link")
            return
        }
        #expect((tail ?? "").count <= 28)
    }

    @Test func plainReadsAsWords() {
        #expect(PromptExcerpt
            .plain("https://github.com/acme/docs-toolkit/issues/88 Fix anchors") == "#88 docs-toolkit Fix anchors")
        #expect(PromptExcerpt
            .plain("see https://docs.example.com/guide/start now") == "see docs.example.com …/start now")
    }
}

struct PromptLineTests {
    @Test func aLineWithoutALinkIsUntouched() {
        #expect(PromptExcerpt.line("Fix  the   anchors") == "Fix  the   anchors")
    }

    @Test func theTimelinesStartedLineReadsLinksAsWords() {
        let session = Session(
            title: "t", prompt: "https://github.com/acme/docs-toolkit/issues/88 Fix the anchors\nsecond line",
            repos: [Repo(org: "acme", name: "docs-toolkit")], branch: "b", agent: "claude",
            state: ObservedState(.working)
        )
        let line = RailTimeline.spine(session: session, versions: [], pulls: []).first?.detail
        #expect(line == "#88 docs-toolkit Fix the anchors")
    }
}
