@testable import HeedCore
import Testing

struct FilterCompletionTests {
    private let repos: [(value: String, count: Int)] = [("docs-builder", 2), ("snapshots", 2), ("silk", 1), ("judy", 1)]
    private let states: [(value: String, count: Int)] = [("working", 3), ("asking", 1), ("stalled", 1)]

    private func schema(recent: [String] = []) -> FilterSchema {
        FilterSchema(
            facets: [.init("repo", "Repositories"), .init("state", "State"), .init("review", "Review")],
            recent: recent
        ) { key in
            switch key {
            case "repo": repos
            case "state": states
            default: []
            }
        }
    }

    @Test func `an empty field offers every field in order`() {
        let found = FilterCompletion.suggestions("", schema: schema())
        #expect(found?.heading == "Fields")
        #expect(found?.items.map(\.title) == ["repo:", "state:", "review:"])
    }

    @Test func `a field already used is not offered again`() {
        let found = FilterCompletion.suggestions("repo:silk ", schema: schema())
        #expect(found?.items.map(\.title) == ["state:", "review:"])
    }

    @Test func `a typed start lists the fields that begin with it`() {
        let found = FilterCompletion.suggestions("re", schema: schema())
        #expect(found?.items.map(\.title) == ["repo:", "review:"])
    }

    @Test func `a value typed without its field is offered as a token`() {
        let found = FilterCompletion.suggestions("stal", schema: schema())
        #expect(found?.items.map(\.title) == ["stalled"])
        #expect(found?.items.first?.insertion == "state:stalled ")
        #expect(found?.items.first?.count == 1)
    }

    @Test func `after the colon the values come with their counts`() {
        let found = FilterCompletion.suggestions("repo:", schema: schema())
        #expect(found?.heading == "Repositories")
        #expect(found?.items.map(\.title) == ["docs-builder", "snapshots", "judy", "silk"])
        #expect(found?.items.map(\.count) == [2, 2, 1, 1])
    }

    @Test func `a value start keeps prefix matches ahead of contains matches`() {
        let found = FilterCompletion.suggestions("repo:s", schema: schema())
        // snapshots and silk start with s; docs-builder holds an s but does not start with it.
        #expect(found?.items.map(\.title) == ["snapshots", "silk", "docs-builder"])
    }

    @Test func `a value used before ranks ahead of a busier one`() {
        let found = FilterCompletion.suggestions("repo:", schema: schema(recent: ["repo:judy"]))
        #expect(found?.items.first?.title == "judy")
    }

    @Test func `recent use never beats a prefix match`() {
        let found = FilterCompletion.suggestions("repo:sn", schema: schema(recent: ["repo:docs-builder"]))
        #expect(found?.items.first?.title == "snapshots")
    }

    @Test func `a field used lately comes first among fields`() {
        let found = FilterCompletion.suggestions("", schema: schema(recent: ["state:working"]))
        #expect(found?.items.first?.title == "state:")
    }

    @Test func `values already chosen in the token are not offered again`() {
        let found = FilterCompletion.suggestions("repo:silk,", schema: schema())
        #expect(found?.items.map(\.title).contains("silk") == false)
        #expect(found?.items.first?.insertion.hasPrefix("repo:silk,") == true)
    }

    @Test func `an unknown field offers nothing and plain words offer nothing`() {
        #expect(FilterCompletion.suggestions("nope:x", schema: schema()) == nil)
        #expect(FilterCompletion.suggestions("zzz", schema: schema()) == nil)
        #expect(FilterCompletion.suggestions("repo:zzz", schema: schema()) == nil)
    }

    @Test func `accepting a field replaces the word being typed`() throws {
        let found = try #require(FilterCompletion.suggestions("docs re", schema: schema()))
        #expect(FilterCompletion.accepting(found.items[0], in: "docs re") == "docs repo:")
    }

    @Test func `accepting a value finishes the token with a space`() throws {
        let found = try #require(FilterCompletion.suggestions("state:st", schema: schema()))
        #expect(FilterCompletion.accepting(found.items[0], in: "state:st") == "state:stalled ")
    }

    @Test func `a value with a space is quoted`() throws {
        let spaced = FilterSchema(facets: [.init("repo", "Repo")]) { _ in [("my repo", 1)] }
        let found = try #require(FilterCompletion.suggestions("repo:", schema: spaced))
        #expect(found.items[0].insertion == "repo:\"my repo\" ")
    }

    @Test func `backspace after a token and a space removes the token`() {
        let facets = schema().facets
        #expect(FilterCompletion.removingLastToken("repo:silk ", facets: facets) == "")
        #expect(FilterCompletion.removingLastToken("docs repo:silk ", facets: facets) == "docs ")
        #expect(FilterCompletion.removingLastToken("repo:silk state:idle ", facets: facets) == "repo:silk ")
    }

    @Test func `backspace edits the text when it does not end in a token`() {
        let facets = schema().facets
        #expect(FilterCompletion.removingLastToken("repo:silk", facets: facets) == nil)
        #expect(FilterCompletion.removingLastToken("docs ", facets: facets) == nil)
        #expect(FilterCompletion.removingLastToken("", facets: facets) == nil)
        #expect(FilterCompletion.removingLastToken("repo: ", facets: facets) == nil)
    }

    @Test func `remembering keeps the newest first without repeats and stays bounded`() {
        var recent: [String] = []
        for index in 0 ..< 10 {
            recent = FilterCompletion.remembering("repo:r\(index)", in: recent, bound: 5)
        }
        recent = FilterCompletion.remembering("repo:R8", in: recent, bound: 5)
        #expect(recent == ["repo:r8", "repo:r9", "repo:r7", "repo:r6", "repo:r5"])
    }

    @Test func `the list is bounded`() {
        let many = FilterSchema(facets: [.init("repo", "Repo")]) { _ in (0 ..< 30).map { ("r\($0)", 1) } }
        #expect(FilterCompletion.suggestions("repo:", schema: many)?.items.count == FilterCompletion.limit)
    }
}

struct FilterUnfinishedTests {
    private let facets: [FilterFacet] = [.init("repo", "Repo"), .init("state", "State")]

    private func rest(_ text: String) -> String { FacetQuery.unfinished(text, facets: facets) }

    @Test func `finished tokens leave the field and the words stay`() {
        #expect(rest("repo:silk st") == "st")
        #expect(rest("repo:silk ") == "")
        #expect(rest("docs repo:silk state:idle ") == "docs ")
    }

    @Test func `the token being typed stays in the field`() {
        #expect(rest("repo:si") == "repo:si")
        #expect(rest("docs repo:") == "docs repo:")
        #expect(rest("repo:") == "repo:")
    }

    @Test func `a space after a word keeps the cursor on a new word`() {
        #expect(rest("docs ") == "docs ")
    }
}
