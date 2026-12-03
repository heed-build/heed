import Foundation
@testable import HeedCore
import Testing

@Suite("Autopilot's facts")
struct AutopilotFactsTests {
    private let a = Repo(org: "acme", name: "a")
    private let b = Repo(org: "acme", name: "b")
    private let c = Repo(org: "acme", name: "c")

    @Test("a repo's auto-merge answer is the first one a PR detail gave; no answer stays unknown")
    func autoMerge() {
        let facts = AutopilotRepoFacts.build(
            repos: [a, b, c], autoMerge: [(a, nil), (a, false), (a, true), (b, true)], copilot: { _ in nil }
        )
        #expect(facts[a.slug]?.allowsAutoMerge == false)
        #expect(facts[b.slug]?.allowsAutoMerge == true)
        #expect(facts[c.slug]?.allowsAutoMerge == nil)
    }

    @Test("Copilot is asked once per repo, and only for the repos given")
    func copilot() {
        final class Asked: @unchecked Sendable { var slugs: [String] = [] }
        let asked = Asked()
        let facts = AutopilotRepoFacts.build(repos: [a, b], autoMerge: [(c, true)], copilot: { repo in
            asked.slugs.append(repo.slug)
            return repo == a
        })
        #expect(asked.slugs == [a.slug, b.slug])
        #expect(facts.keys.sorted() == [a.slug, b.slug])
        #expect(facts[a.slug]?.copilotAvailable == true)
        #expect(facts[b.slug]?.copilotAvailable == false)
    }

    @Test("the work of building them grows with repos plus PRs, not their product")
    func linear() {
        // Counted, never timed: how often the PR sequence is walked.
        final class Walks: @unchecked Sendable { var count = 0 }
        let walks = Walks()
        let repos = (0 ..< 40).map { Repo(org: "acme", name: "r\($0)") }
        let details = (0 ..< 200).map { (repos[$0 % 40], Optional(true)) }
        let sequence = details.lazy.map { (item: (Repo, Bool?)) -> (repo: Repo, allows: Bool?) in
            walks.count += 1
            return (item.0, item.1)
        }
        _ = AutopilotRepoFacts.build(repos: repos, autoMerge: sequence, copilot: { _ in true })
        #expect(walks.count == 200)
    }
}
