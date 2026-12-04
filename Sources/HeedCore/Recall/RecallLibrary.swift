import Foundation

/// Every org's index, and the one place a search crosses from one org to another.
///
/// A caller is always an org (or `@personal`), worked out from the verified session token and never from what a
/// request says. The caller's own index answers in full; any other org's index answers only with its public-origin
/// rows, and the filter is the query's own (`RecallIndex.search`), so nothing private is selected before a model
/// could see it.
public actor RecallLibrary {
    private let directory: URL?
    private var indexes: [String: RecallIndex] = [:]

    /// Indexes kept in `directory`, one file per org; nil keeps them in memory (tests, fixtures).
    public init(directory: URL?) { self.directory = directory }

    public func index(for instance: String) throws -> RecallIndex {
        if let open = indexes[instance] { return open }
        let made: RecallIndex = if let directory {
            try RecallIndex(
                instance: instance, path: directory.appendingPathComponent(MindmapInstance.fileName(instance)).path
            )
        } else {
            try RecallIndex.inMemory(instance: instance)
        }
        indexes[instance] = made
        return made
    }

    /// The orgs that have an index: open now or a file in the directory.
    public func instances() -> [String] {
        var all = Set(indexes.keys)
        if let directory { all.formUnion(MindmapStore.instances(in: directory)) }
        return all.sorted()
    }

    /// The orgs a search by `caller` consults: its own, and with `everywhere` every other one that has an index. This
    /// is the one place the reach of a search is decided, so "Only <org>" is a list with one name in it, and nothing
    /// else is opened, searched or read.
    public func reachable(caller: String, everywhere: Bool) -> [String] {
        [caller] + (everywhere ? instances().filter { $0 != caller } : [])
    }

    /// The other orgs that have public-origin rows a search by `caller` could add, for "Plus public facts from ...".
    public func publicOrgs(for caller: String) async -> [String] {
        var found: [String] = []
        for other in instances() where other != caller {
            guard let open = try? index(for: other), let count = try? await open.count(origin: .public), count > 0
            else { continue }
            found.append(other)
        }
        return found
    }

    /// `text` as `caller`: its own org's rows, and with `everywhere` the other orgs' public-origin rows too, best
    /// first. An org's index that cannot be opened is skipped (and says nothing of its rows).
    public func search(_ text: String, as caller: String, everywhere: Bool, limit: Int = 20) async throws
        -> [RecallHit]
    {
        var hits = try await index(for: caller).search(text, as: caller, limit: limit)
        if everywhere {
            for other in instances() where other != caller {
                guard let found = try? await index(for: other).search(text, as: caller, limit: limit) else { continue }
                hits += found
            }
        }
        return Array(hits.sorted { ($0.score, $1.at) < ($1.score, $0.at) }.prefix(limit))
    }

    /// The loose ends still open in `instance`'s own index, as `instance` may read them (the origin filter is the
    /// query's own): what a session's loose-ends helper reads.
    public func openLooseEnds(in instance: String, limit: Int = 200) async throws -> [LooseEnd] {
        try await index(for: instance).looseEnds(state: .open, as: instance, limit: limit)
    }

    /// You settled a loose end (tackled, or dropped); it stays in the store in that state and does not come back.
    public func settleLooseEnd(_ id: String, as state: LooseEndState, in instance: String, at time: Date = Date())
        async throws
    {
        try await index(for: instance).setLooseEnd(id, state, at: time)
    }

    /// Indexes `documents` in the index of the org each belongs to (`route`), after refreshing what is known of
    /// their repos' visibility.
    public func ingest(
        _ documents: [RecallDocument], route: @Sendable (RecallDocument) -> String, lookup: RepoVisibilityLookup?,
        now: Date = Date()
    ) async throws {
        var byOrg: [String: [RecallDocument]] = [:]
        for document in documents {
            byOrg[route(document), default: []].append(document)
        }
        for (org, documents) in byOrg {
            let target = try index(for: org)
            if let lookup {
                try await RecallVisibility.refresh(
                    documents.flatMap(\.repos), in: target, lookup: lookup, now: now
                )
            }
            try await target.index(documents)
        }
    }

    /// The one-time backfill: everything heed already keeps (`gather`) goes into the indexes, each row's origin seeded
    /// from its repos' visibility as GitHub says it now (cached, rate-limit friendly; a repo that does not answer
    /// stays private, and stays so). Runs once per org index; nil when every org it would touch has had it.
    public func backfill(
        _ documents: [RecallDocument], route: @Sendable (RecallDocument) -> String, lookup: RepoVisibilityLookup?,
        now: Date = Date()
    ) async throws -> Int? {
        var byOrg: [String: [RecallDocument]] = [:]
        for document in documents {
            byOrg[route(document), default: []].append(document)
        }
        var written: Int?
        for (org, documents) in byOrg {
            let target = try index(for: org)
            guard try await target.meta(RecallBackfill.key) == nil else { continue }
            if let lookup {
                try await RecallVisibility.refresh(
                    documents.flatMap(\.repos), in: target, lookup: lookup, now: now
                )
            }
            try await target.index(documents)
            try await target.setMeta(RecallBackfill.key, "done")
            written = (written ?? 0) + documents.count
        }
        return written
    }
}

public enum RecallBackfill {
    /// The meta key that says an index has had its backfill.
    public static let key = "backfill.v1"
}

/// Where a document goes: the org of its first repo (the way a ledger entry is placed), `@personal` when it has none.
public struct RecallRouting: Sendable {
    public var context: MindmapInstance.Context

    public init(context: MindmapInstance.Context = .init()) { self.context = context }

    public func instance(of document: RecallDocument) -> String { instance(ofRepos: document.repos) }

    public func instance(ofRepos repos: [String]) -> String {
        guard let first = repos.first else { return MindmapInstance.personal }
        return MindmapInstance.owner(of: first, context: context)
    }
}
