import Foundation

/// A merged PR, as far as components care: what it changed.
public struct MergedPull: Hashable, Sendable {
    /// `org/repo#number`.
    public var ref: String
    public var files: [String]
    public var mergedAt: Date

    public init(ref: String, files: [String], mergedAt: Date) {
        self.ref = ref
        self.files = files
        self.mergedAt = mergedAt
    }
}

/// Components that are derived, never typed in: seeded from the summaries' Affects names, grouped by the paths that
/// change together in merged PRs, merged by an alias list so a rename never splits history, and shown only past a
/// minimum of evidence. Pure; `RecallIndex+Cards` keeps the result.
public enum RecallComponents {
    /// Evidence a component needs before it is shown: this many sessions, or this many merged PRs.
    public static let minimumSessions = 3
    public static let minimumPulls = 2

    /// Path groups that move together.
    public struct PathGroup: Hashable, Sendable {
        /// The most changed of the group's names, as the code spells it.
        public var name: String
        /// The other names in the group: the same component under what the folders are called.
        public var aliases: [String]
        public var pulls: [String]
    }

    /// The component names the code gives to the files of each merged PR (a package, a project or a folder, tests with
    /// their component, `Components.candidates`), joined when two of them change together: each is in at least two
    /// merged PRs, and nine in ten of the PRs that touch one touch the other. A name changed in a PR with many others
    /// stays alone: a sweeping rename says nothing of what belongs together.
    public static func groups(pulls: [MergedPull]) -> [PathGroup] {
        var touched: [String: Set<String>] = [:]
        var display: [String: String] = [:]
        var weight: [String: Int] = [:]
        for pull in pulls {
            let candidates = Components.candidates(files: pull.files)
            for candidate in candidates {
                let key = CardExtraction.key(candidate.name)
                guard !key.isEmpty else { continue }
                touched[key, default: []].insert(pull.ref)
                display[key] = display[key] ?? candidate.name
                weight[key, default: 0] += candidate.files
            }
        }
        // Union-find over names that co-change.
        var parent: [String: String] = Dictionary(uniqueKeysWithValues: touched.keys.map { ($0, $0) })
        func root(_ key: String) -> String {
            var key = key
            while let up = parent[key], up != key {
                key = up
            }
            return key
        }
        let sweeping = Set(pulls.filter { Components.candidates(files: $0.files).count > 4 }.map(\.ref))
        let keys = touched.keys.sorted()
        for (i, a) in keys.enumerated() {
            for b in keys[(i + 1)...] {
                let pa = touched[a]!.subtracting(sweeping), pb = touched[b]!.subtracting(sweeping)
                guard pa.count >= 2, pb.count >= 2 else { continue }
                let both = pa.intersection(pb).count
                if Double(both) / Double(max(pa.count, pb.count)) >= 0.9, Double(both) / Double(min(
                    pa.count,
                    pb.count
                )) >= 0.9 {
                    parent[root(a)] = root(b)
                }
            }
        }
        var members: [String: [String]] = [:]
        for key in keys {
            members[root(key), default: []].append(key)
        }
        return members.values.map { keys in
            let ordered = keys
                .sorted { (weight[$0] ?? 0) != (weight[$1] ?? 0) ? (weight[$0] ?? 0) > (weight[$1] ?? 0) : $0 < $1 }
            let pulls = Set(ordered.flatMap { touched[$0] ?? [] }).sorted()
            return PathGroup(
                name: display[ordered[0]] ?? ordered[0], aliases: ordered.dropFirst().compactMap { display[$0] },
                pulls: pulls
            )
        }.sorted { $0.name < $1.name }
    }

    /// Whether the evidence is enough to show a component.
    public static func isShown(sessions: Int, pulls: Int) -> Bool {
        sessions >= minimumSessions || pulls >= minimumPulls
    }
}

/// A component as the view reads it.
public struct RecallComponent: Hashable, Identifiable, Sendable {
    public var name: String
    public var aliases: [String]
    public var sessions: Int
    public var pulls: Int
    /// Cards about it that the caller may read, current ones.
    public var cards: Int
    public var lastAt: Date?

    public var id: String { CardExtraction.key(name) }
}
