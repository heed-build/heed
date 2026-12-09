import Foundation
@testable import HeedCore
import Testing

/// Free text is words: whatever is typed, it never becomes a GitHub qualifier, so it cannot widen a search past the
/// orgs that are checked out (the gate reads places, and text has none).
struct BrowseTextEscapeTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let checkouts = BrowseCheckouts(records: [RepoRecord(repo: Repo(org: "acme", name: "app"), path: "/x")])

    /// The search as it is built once the gate has passed it: the checked-out orgs' qualifiers plus the rendered query.
    private func texts(_ text: String) -> [String] {
        let query = BrowseQuery(tokens: [.text(text)], showOlder: true)
        let rest = query.rendered(maxAgeDays: 90, now: now)
        let plan = BrowseDefaultScope.plan(checkouts.qualifiers, rest: rest)
        return plan.groups.map { BrowseDefaultScope.text($0, rest: rest) }
    }

    /// What GitHub would read as a qualifier: an unquoted `key:value` word outside quotes.
    private func qualifiers(_ search: String) -> [String] {
        BrowseQuery.split(search).filter { word in
            guard !word.hasPrefix("\""), let colon = word.firstIndex(of: ":") else { return false }
            return word[..<colon].allSatisfy { $0.isLetter || $0 == "-" }
        }
    }

    @Test func aTypedOrgQualifierInTextIsRefusedByTheGateAndQuotedIfItEverGetsPast() throws {
        let query = BrowseQuery(tokens: [.text("org:other crash")])
        #expect(throws: BrowseFetchError.notCheckedOut("other")) {
            try BrowseFetch.searches(for: query, checkouts: checkouts, maxAgeDays: 90, now: now, sorted: false)
        }
    }

    @Test func aTypedOrgQualifierIsTextNotAQualifier() throws {
        let sent = try #require(texts("org:other crash").first)
        #expect(qualifiers(sent) == ["org:acme"], "\(sent)")
        #expect(sent.contains("\"org:other\""))
    }

    @Test func everyQualifierShapeIsQuotedAsText() throws {
        for typed in [
            "repo:other/x",
            "user:someone",
            "-org:acme",
            "is:closed",
            "-label:bug",
            "ORG:other",
            "project:x/1",
        ] {
            let sent = try #require(texts(typed).first)
            #expect(qualifiers(sent) == ["org:acme"], "\(typed) → \(sent)")
        }
    }

    @Test func anUnbalancedQuoteCannotSwallowOrFreeWhatFollows() throws {
        for typed in ["\"unbalanced org:other", "a\"b org:other\"", "\" \"org:other"] {
            let sent = try #require(texts(typed).first)
            #expect(qualifiers(sent) == ["org:acme"], "\(typed) → \(sent)")
            #expect(sent.count(where: { $0 == "\"" }) % 2 == 0, "\(typed) → \(sent)")
        }
    }

    @Test func aQuotedPhraseStaysAPhrase() throws {
        let sent = try #require(texts("\"redirect loop\" docs").first)
        #expect(sent.hasSuffix("\"redirect loop\" docs"))
        #expect(qualifiers(sent) == ["org:acme"])
    }

    @Test func escapedTextReadsBackAsTheSameWords() {
        let first = BrowseQuery(tokens: [.text("org:other crash")], showOlder: true)
        let rendered = first.rendered(maxAgeDays: 90, now: now)
        let again = BrowseQuery.parse(rendered, maxAgeDays: 90, now: now)
        #expect(again.rendered(maxAgeDays: 90, now: now) == rendered, "rendering is stable")
        #expect(again.tokens.allSatisfy { if case .org = $0 { false } else { true } })
    }

    @Test func theGateSeesAQualifierInTextToo() {
        let query = BrowseQuery(tokens: [.text("crash org:other")])
        #expect(query.places == [BrowsePlace(owner: "other")])
        #expect(BrowseFetch.refusal(for: query, checkouts: checkouts) == .notCheckedOut("other"))
        let quoted = BrowseQuery(tokens: [.text("\"org:other\" crash")])
        #expect(quoted.places.isEmpty, "a quoted phrase is words, whatever is in it")
    }

    @Test func aBackslashInAValueIsEscapedAndComesBack() {
        #expect(BrowseQuery.quote("a\\b c") == "\"a\\\\b c\"")
        #expect(BrowseQuery.unquote(BrowseQuery.quote("a\\b c")) == "a\\b c")
        #expect(BrowseQuery.unquote(BrowseQuery.quote("say \"hi\" \\")) == "say \"hi\" \\")
        // A value that ends in a backslash must not escape its closing quote.
        let rendered = BrowseQuery.render(.milestone("v1\\ x"), now: now)
        #expect(rendered == ["milestone:\"v1\\\\ x\""])
        let parsed = BrowseQuery.parse(rendered[0], maxAgeDays: 90, now: now)
        #expect(parsed.tokens == [.milestone("v1\\ x")])
    }
}
