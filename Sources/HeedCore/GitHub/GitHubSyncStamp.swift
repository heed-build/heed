import Foundation

/// What every GitHub sync changes, whether GitHub had news or not: when it synced. Kept apart from the data, so a sync
/// that brought nothing new changes nothing the window draws from the data (`GitHubState.sameData`).
public struct GitHubSyncStamp: Hashable, Sendable {
    public var syncedAt: Date?
    /// When each tracked PR's summary was last read (`GitHubState.pullSyncedAt`).
    public var pullSyncedAt: [String: Date]

    public init(syncedAt: Date? = nil, pullSyncedAt: [String: Date] = [:]) {
        self.syncedAt = syncedAt
        self.pullSyncedAt = pullSyncedAt
    }

    /// The newer of two stamps (by when they synced); `a` when neither is newer. Each PR keeps the later of its two
    /// read times: a detail fetch can read a PR after the sync that the newer stamp comes from.
    public static func newer(_ a: GitHubSyncStamp, _ b: GitHubSyncStamp?) -> GitHubSyncStamp {
        guard let b else { return a }
        var winner = a
        if let bAt = b.syncedAt, a.syncedAt.map({ bAt > $0 }) ?? true { winner = b }
        winner.pullSyncedAt = a.pullSyncedAt.merging(b.pullSyncedAt) { max($0, $1) }
        return winner
    }
}

public extension GitHubState {
    /// This state's sync stamp.
    var stamp: GitHubSyncStamp { GitHubSyncStamp(syncedAt: syncedAt, pullSyncedAt: pullSyncedAt) }

    /// This state with `stamp` in place of its own.
    func stamped(_ stamp: GitHubSyncStamp) -> GitHubState {
        var state = self
        state.syncedAt = stamp.syncedAt
        state.pullSyncedAt = stamp.pullSyncedAt
        return state
    }

    /// This state with `stamp` in place of its own when `stamp` synced later: the newest of the two.
    func freshened(by stamp: GitHubSyncStamp?) -> GitHubState {
        stamped(GitHubSyncStamp.newer(self.stamp, stamp))
    }

    /// Whether the two hold the same data, whatever their sync stamps say.
    func sameData(as other: GitHubState) -> Bool {
        stamped(other.stamp) == other
    }
}
