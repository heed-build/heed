/// Which of the right rail's parts have news, for the glyph strip that stands in for the rail while it is hidden
/// (`zi`). A dot means something there wants a look, never that it exists: a green PR is not news.
public struct RailNews: Equatable, Sendable {
    public var summary: Bool
    public var pulls: Bool
    public var issues: Bool
    public var helpers: Bool

    public var any: Bool { summary || pulls || issues || helpers }

    /// - Parameters:
    ///   - triage: the session's tracked PRs; news is an open one that is failing or waits on a review, or one heed
    ///     has no facts of yet.
    ///   - openIssues: how many linked issues are open.
    ///   - helperRows: how many rows the Helpers card would show.
    ///   - olderVersionShown: the Summary is on an older version than the newest.
    public static func of(triage: PullTriage, openIssues: Int, helperRows: Int, olderVersionShown: Bool) -> RailNews {
        RailNews(
            summary: olderVersionShown,
            pulls: triage.open.contains { $0.why == .failing || $0.why == .review || $0.why == .unknown },
            issues: openIssues > 0,
            helpers: helperRows > 0
        )
    }
}
