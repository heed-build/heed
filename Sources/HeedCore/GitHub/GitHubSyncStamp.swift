import Foundation

/// What every GitHub sync changes, whether GitHub had news or not: when it synced. Kept apart from the data, so a sync
/// that brought nothing new changes nothing the window draws from the data (`GitHubState.sameData`).
public struct GitHubSyncStamp: Hashable, Sendable {
    public var syncedAt: Date?

    public init(syncedAt: Date? = nil) {
        self.syncedAt = syncedAt
    }

    /// The newer of two stamps (by when they synced); `a` when neither is newer.
    public static func newer(_ a: GitHubSyncStamp, _ b: GitHubSyncStamp?) -> GitHubSyncStamp {
        guard let b, let bAt = b.syncedAt else { return a }
        guard let aAt = a.syncedAt else { return b }
        return bAt > aAt ? b : a
    }
}

public extension GitHubState {
    /// This state's sync stamp.
    var stamp: GitHubSyncStamp { GitHubSyncStamp(syncedAt: syncedAt) }

    /// This state with `stamp` in place of its own.
    func stamped(_ stamp: GitHubSyncStamp) -> GitHubState {
        var state = self
        state.syncedAt = stamp.syncedAt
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
