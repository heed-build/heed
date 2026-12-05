@testable import HeedCore
import Testing

/// The hidden rail's glyph strip shows a dot only where something wants a look.
struct RailNewsTests {
    private let repo = Repo(org: "acme", name: "docs-toolkit")
    private func triage(_ whys: [PullTriage.Why], finished: Int = 0) -> PullTriage {
        PullTriage(
            open: whys.enumerated().map { (PullRef(repo: repo, number: $0.offset + 1), $0.element) },
            finished: (0 ..< finished).map { PullRef(repo: repo, number: 100 + $0) }
        )
    }

    private func news(_ triage: PullTriage, issues: Int = 0, helpers: Int = 0, older: Bool = false) -> RailNews {
        RailNews.of(triage: triage, openIssues: issues, helperRows: helpers, olderVersionShown: older)
    }

    @Test func aQuietSessionHasNoDots() {
        #expect(!news(triage([.green, .running, .waiting], finished: 3)).any)
        #expect(!news(triage([])).any)
    }

    @Test func aFailingOrReviewedOrUnknownPullIsNews() {
        for why in [PullTriage.Why.failing, .review, .unknown] {
            #expect(news(triage([.green, why])).pulls, "\(why)")
        }
    }

    @Test func eachPartHasItsOwnDot() {
        #expect(news(triage([]), issues: 1) == RailNews(summary: false, pulls: false, issues: true, helpers: false))
        #expect(news(triage([]), helpers: 2) == RailNews(summary: false, pulls: false, issues: false, helpers: true))
        #expect(news(triage([]), older: true) == RailNews(summary: true, pulls: false, issues: false, helpers: false))
    }
}
