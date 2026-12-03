import Foundation
@testable import HeedCore
import Testing

struct FacetQueryTests {
    private let facets = FilterScope.sessions.facets

    private func query(_ text: String) -> FacetQuery { FacetQuery(text, facets: facets) }

    @Test func freeWordsMatchExactlyAsFilterQueryDoes() {
        let fields = ["Fix broken anchors", "fix/broken-anchors", "acme/docs-toolkit", "#2841"]
        for text in ["", "  ", "DOCS fix", "docs bump", "#2841", "anch ok", "http://x"] {
            #expect(query(text).matchesWords(fields: fields) == FilterQuery.matches(text, fields), "\(text)")
        }
    }

    @Test func aWordWithAnUnknownFacetStaysAFreeWord() {
        let parsed = query("foo:bar docs")
        #expect(parsed.tokens.isEmpty)
        #expect(parsed.words == ["foo:bar", "docs"])
        // `owner:` is not a sessions facet, `repo:` is.
        #expect(query("repo:docs").tokens.count == 1)
    }

    @Test func aTokenAllowsAnyOfItsValuesAndFacetsCombine() {
        let parsed = query("repo:docs-toolkit,ingest state:idle ")
        #expect(parsed.tokens.map(\.facet) == ["repo", "state"])
        #expect(parsed.matchesTokens(["repo": ["ingest"], "state": ["idle"]]))
        #expect(parsed.matchesTokens(["repo": ["docs-toolkit"], "state": ["idle"]]))
        #expect(!parsed.matchesTokens(["repo": ["markgraph"], "state": ["idle"]]))
        #expect(!parsed.matchesTokens(["repo": ["ingest"], "state": ["working"]]))
        #expect(!parsed.matchesTokens(["repo": ["ingest"]]))
    }

    @Test func valuesMatchWholeCaseInsensitivelyExceptTheOneBeingTyped() {
        #expect(!query("repo:docs ").matchesTokens(["repo": ["docs-toolkit"]]))
        #expect(query("REPO:Docs-Toolkit ").matchesTokens(["repo": ["docs-toolkit"]]))
        // Still typing: a prefix narrows the list as you go.
        #expect(query("repo:docs").matchesTokens(["repo": ["docs-toolkit"]]))
        #expect(query("repo:docs").tokens.first?.partial == true)
        #expect(query("repo:docs ").tokens.first?.partial == false)
    }

    @Test func quotedValuesAndPhrases() {
        let parsed = query("state:\"needs you\" \"fix anchors\" repo:a,\"b c\"")
        #expect(parsed.values(of: "state") == ["needs you"])
        #expect(parsed.values(of: "repo") == ["a", "b c"])
        #expect(parsed.words == ["fix anchors"])
        #expect(parsed.matchesWords(fields: ["Fix anchors in redirects"]))
        #expect(!parsed.matchesWords(fields: ["anchors fix"]))
        #expect(parsed.text == "state:\"needs you\" \"fix anchors\" repo:a,\"b c\"")
        // A lone quote is an ordinary character, as it was.
        #expect(query("it\"s").words == ["it\"s"])
    }

    @Test func aFacetWithNoValueYetIsNotAFilter() {
        let parsed = query("repo: docs")
        #expect(parsed.tokens.isEmpty)
        #expect(parsed.words == ["docs"])
    }

    @Test func repeatedFacetsMergeIntoOneToken() {
        let parsed = query("repo:a repo:b,A")
        #expect(parsed.tokens.count == 1)
        #expect(parsed.values(of: "repo") == ["a", "b"])
    }

    @Test func togglingAddsRemovesAndDropsAnEmptyToken() {
        var next = query("docs").toggling("repo", "docs-toolkit")
        #expect(next.text == "docs repo:docs-toolkit")
        next = next.toggling("repo", "ingest")
        #expect(next.values(of: "repo") == ["docs-toolkit", "ingest"])
        next = next.toggling("repo", "DOCS-toolkit")
        #expect(next.values(of: "repo") == ["ingest"])
        next = next.toggling("repo", "ingest")
        #expect(next.tokens.isEmpty)
        #expect(next.text == "docs")
        #expect(query("docs repo:a state:idle").removing("repo").text == "docs state:idle")
    }

    @Test func freeTextLeavesTheTokensOut() {
        #expect(query("docs repo:a \"x y\"").freeText == "docs \"x y\"")
    }

    @Test func completionFillsAFacetThenItsValue() {
        let repos = ["docs-toolkit", "docs-website", "ingest"]
        let values: (String) -> [String] = { $0 == "repo" ? repos : [] }
        #expect(FacetQuery.complete("docs re", facets: facets, values: values) == "docs repo:")
        #expect(FacetQuery.complete("repo:in", facets: facets, values: values) == "repo:ingest")
        // Two values share a start: complete to it.
        #expect(FacetQuery.complete("repo:d", facets: facets, values: values) == "repo:docs-")
        // Nothing more to share: the first.
        #expect(FacetQuery.complete("repo:docs-", facets: facets, values: values) == "repo:docs-toolkit")
        // A second value after a comma skips what is chosen.
        #expect(FacetQuery
            .complete("repo:docs-toolkit,d", facets: facets, values: values) == "repo:docs-toolkit,docs-website")
        #expect(FacetQuery.complete("repo:zzz", facets: facets, values: values) == nil)
        #expect(FacetQuery.complete("foo:b", facets: facets, values: values) == nil)
        #expect(FacetQuery.complete("repo:in ", facets: facets, values: values) == nil)
        #expect(FacetQuery.complete("", facets: facets, values: values) == nil)
    }

    @Test func completionQuotesAValueWithASpace() {
        let values: (String) -> [String] = { _ in ["needs you", "working"] }
        #expect(FacetQuery.complete("state:n", facets: facets, values: values) == "state:\"needs you\"")
    }

    @Test func countsSortByCountThenName() {
        let rows: [FacetRow] = [
            ["repo": ["b"]],
            ["repo": ["a"]],
            ["repo": ["b"]],
            ["repo": ["c"]],
            ["label": ["x", "y"]],
        ]
        let counts = FacetCounts.values(rows, facet: "repo")
        #expect(counts.map(\.value) == ["b", "a", "c"])
        #expect(counts.map(\.count) == [2, 1, 1])
        #expect(FacetCounts.values(rows, facet: "label").map(\.value) == ["x", "y"])
    }

    @Test func everyScopeHasUniqueFacetKeysThatAreOneWord() {
        for scope in FilterScope.allCases {
            let keys = scope.facets.map(\.key)
            #expect(Set(keys).count == keys.count, "\(scope)")
            #expect(keys.allSatisfy { !$0.isEmpty && $0 == $0.lowercased() && !$0.contains(where: \.isWhitespace) })
        }
    }

    @Test func rowFacets() {
        let repo = Repo(org: "acme", name: "docs-toolkit")
        var session = Session(title: "Fix", repos: [repo], branch: "fix/a", agent: "claude", state: .init(.blocked))
        session.trackedPRs = [PullRef(repo: repo, number: 1)]
        let row = session.facetRow(goal: "Docs nav")
        #expect(row["state"] == ["blocked", "needs you"])
        #expect(row["repo"] == ["docs-toolkit"])
        #expect(row["host"] == ["this Mac"])
        #expect(row["pr"] == ["yes"])
        #expect(row["pinned"] == ["no"])
        #expect(row["goal"] == ["Docs nav"])
        let entry = LedgerEntry(
            id: "1",
            title: "t",
            repos: ["acme/docs-toolkit"],
            agent: "claude",
            startedAt: Date(),
            outcome: "merged",
            followUps: ["x"]
        )
        #expect(entry.facetRow()["repo"] == ["docs-toolkit"])
        #expect(entry.facetRow()["followups"] == ["yes"])
        #expect(entry.facetRow()["decisions"] == ["no"])
    }

    @Test func dayWords() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(FacetWords.day(now, now: now, calendar: calendar) == "today")
        #expect(FacetWords.day(now.addingTimeInterval(-86400), now: now, calendar: calendar) == "yesterday")
        #expect(FacetWords.day(now.addingTimeInterval(-86400 * 30), now: now, calendar: calendar).contains("-"))
        #expect(FacetWords.idle(days: 20) == ["1 day", "1 week", "2 weeks"])
        #expect(FacetWords.idle(days: nil).isEmpty)
    }
}
