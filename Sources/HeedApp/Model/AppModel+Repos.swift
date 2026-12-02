import Foundation
import HeedCore

/// What the Worktrees tab and a repo's header show about each repo and worktree, from what heed already has (no IO).
extension AppModel {
    /// One repo's summary: the header of a repo in Browse reads this, not every repo's.
    func repoSummary(of record: RepoRecord) -> RepoSummary {
        repoSummary(of: record, lastWorked: StartWork.lastWorked(sessions: sessions, closed: history), now: Clock.now)
    }

    private func repoSummary(of record: RepoRecord, lastWorked: [String: Date], now: Date) -> RepoSummary {
        let main = worktrees.first {
            $0.isMain && $0.repo == record.repo && $0.location == record.location && $0.path == record.path
        } ?? worktrees.first { $0.isMain && $0.repo == record.repo && $0.location == record.location }
        let hosts = repos.filter { $0.repo == record.repo }.compactMap(\.location.hostName)
            .filter { $0 != record.location.hostName }
        let setup = record.repo.org == "local" ? nil : setupStatus(for: record.repo)
        return RepoSummary.of(
            record, main: main, lastWorked: lastWorked[record.id], hosts: Array(Set(hosts)).sorted(),
            setup: setup, now: now
        )
    }

    /// Whether a session in `repo` is blocked or asking: the rail's amber diamond.
    func repoNeedsYou(_ repo: Repo) -> Bool {
        BrowseRailNeeds.repos(sessions: sessions).contains(repo.slug.lowercased())
    }

    /// When a worktree was last touched, for the table: your last keystroke in its session (or the session's
    /// start), else its last commit.
    func worktreeAge(_ worktree: Worktree) -> String? {
        let since = session(for: worktree)?.touched ?? lastCommits[worktree.path]
        return since.map { RepoSummary.age($0, now: Clock.now) }
    }
}
