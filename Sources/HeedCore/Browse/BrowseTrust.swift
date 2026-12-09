import Foundation

/// Whether heed runs an agent with its hands on an item. There is one rule for who is external (`BrowseOrigin`, asked
/// through `ExternalGate`); a run's verdict is that answer plus what only a run needs (whether its branch can be pushed
/// to, the head it was checked at): `ExternalGate.browseVerdict`. Someone's work is trusted when it is yours, or
/// someone
/// who can write to the repo wrote it, or `trusted_authors` names them. A pull request from a fork is never trusted
/// unless it is yours. From anyone else a Browse run is a Chat: it reads, edits nothing and runs none of the repo's
/// code, and says why.
public enum BrowseTrust {
    public struct Verdict: Equatable, Sendable {
        public var trusted: Bool
        /// In the words the run's header and feed use.
        public var text: String
        /// A pull request's head is this repo's own branch, so a push can go to it.
        public var canPush: Bool
        /// The pull request's head when its author was checked: the worktree is made from exactly it.
        public var headSHA: String?
    }

    /// An issue: `canWrite` is what `gh` said about the author's permission on the repo (nil: not asked or not known,
    /// which counts as no write access: the run acts, so it errs to Chat).
    public static func issue(
        _ item: BrowseItem, viewer: String?, canWrite: Bool?, trustedAuthors: [String]
    ) -> Verdict {
        ExternalGate.browseVerdict(
            for: item, viewer: viewer, trustedAuthors: trustedAuthors, memberCanWrite: canWrite ?? false
        )
    }

    /// A pull request, from what `gh pr view` said of its author (`PullAuthorship`). `ref` is the pull request when the
    /// caller has it; the rule never reads it.
    public static func pull(
        _ authorship: PullAuthorship, ref: PullRef? = nil, viewer: String?, trustedAuthors: [String]
    ) -> Verdict {
        ExternalGate.browseVerdict(
            for: authorship.browseItem(ref ?? PullRef(repo: Repo(org: "-", name: "-"), number: 0)),
            viewer: viewer, trustedAuthors: trustedAuthors, memberCanWrite: authorship.canWrite,
            canPush: !authorship.crossRepository, headSHA: authorship.headSHA
        )
    }

    /// The reason a Chat-only run gives.
    public static func chatOnly(_ verdict: Verdict) -> BrowseRun.Mode {
        verdict.trusted ? .full : .chatOnly(reason: verdict.text)
    }
}
