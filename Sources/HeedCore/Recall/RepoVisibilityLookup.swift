import Foundation

/// What asking GitHub about one repo came to.
public enum RepoVisibilityAnswer: Sendable, Equatable {
    case found(RepoVisibility)
    /// Not answered (offline, no access, not found): the repo stays private.
    case unresolved
    /// GitHub's rate limit: the pass stops here and leaves the rest private until the next one.
    case rateLimited
}

public protocol RepoVisibilityLookup: Sendable {
    func visibility(of slug: String) async -> RepoVisibilityAnswer
}

/// Asks `gh repo view`, read only, one call per repo.
public struct GitHubRepoVisibility: RepoVisibilityLookup {
    public let caller: String

    public init(caller: String = "recall.visibility") { self.caller = caller }

    public static func arguments(for slug: String) -> [String] {
        ["repo", "view", slug, "--json", "visibility", "-q", ".visibility"]
    }

    public func visibility(of slug: String) async -> RepoVisibilityAnswer {
        do {
            let result = try await GitHub.gh(
                Self.arguments(for: slug), operation: "repo visibility", timeout: .seconds(20), caller: caller
            )
            return Self.answer(status: Int(result.status), stdout: result.stdout, stderr: result.stderr)
        } catch let error as ProcessError {
            return Self.answer(
                status: error.result.map { Int($0.status) } ?? 1, stdout: error.result?.stdout ?? "",
                stderr: error.result?.stderr ?? ""
            )
        } catch {
            return .unresolved
        }
    }

    static func answer(status: Int, stdout: String, stderr: String) -> RepoVisibilityAnswer {
        if status == 0, let visibility = RepoVisibility.parse(stdout) { return .found(visibility) }
        let text = (stderr + stdout).lowercased()
        if text.contains("rate limit") || text.contains("secondary rate") { return .rateLimited }
        return .unresolved
    }
}

/// Brings an index's record of repo visibility up to date, cheaply: a repo with a fresh answer is not asked again,
/// an unresolved one is retried only after a while, a pass asks about a bounded number of repos, and a rate limit
/// ends it. Whatever is left unresolved is private.
public enum RecallVisibility {
    /// How long an answer stands before the repo is asked about again (this is how public to private is noticed).
    public static let knownFor: TimeInterval = 24 * 3600
    /// How long before an unresolved repo is tried again.
    public static let retryAfter: TimeInterval = 3600
    public static let maxLookups = 30

    /// Whether `slug` can be asked about at all: `org/name`, and not heed's own `local/...` placeholder.
    static func askable(_ slug: String) -> Bool {
        let parts = slug.split(separator: "/", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty && parts[0].lowercased() != "local"
    }

    /// Returns how many repos were asked about.
    @discardableResult
    public static func refresh(
        _ repos: [String], in index: RecallIndex, lookup: RepoVisibilityLookup, now: Date = Date(),
        maxLookups: Int = RecallVisibility.maxLookups
    ) async throws -> Int {
        var asked = 0
        var seen: Set<String> = []
        for slug in repos where askable(slug) && seen.insert(RepoVisibility.key(slug)).inserted {
            if let record = try await index.visibilityRecord(of: slug) {
                let age = now.timeIntervalSince(record.checkedAt)
                if age < (record.visibility == nil ? retryAfter : knownFor) { continue }
            }
            guard asked < maxLookups else { break }
            asked += 1
            switch await lookup.visibility(of: slug) {
            case let .found(visibility): try await index.record(visibility, of: slug, at: now)
            case .unresolved: try await index.markUnresolved(slug, at: now)
            case .rateLimited: return asked
            }
        }
        return asked
    }
}
