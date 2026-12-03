import Foundation

/// Whether a piece of remembered text may leave its org. Every source and every indexed row carries one, and the
/// search layer filters on it before any text is read, so a model never sees what the flag keeps back.
///
/// The rules, in one place:
/// - A row is `public` only when every repo it is about is known to be public; any private, unknown or missing repo
///   (a chat with no remote) makes it `private`. The most restrictive wins.
/// - Going public to private applies to the rows already indexed at once. Going private to public changes only what
///   is indexed afterwards: a row that was private stays private.
public enum RecallOrigin: String, Codable, Hashable, Sendable {
    case `private`
    case `public`

    /// The most restrictive of `origins`; `private` for none.
    public static func combined(_ origins: [RecallOrigin]) -> RecallOrigin {
        origins.isEmpty || origins.contains(.private) ? .private : .public
    }

    /// The origin of text about `repos`, given what is known of each one's visibility. A repo that is not in
    /// `visibility`, or is there as unknown, counts as private; no repos at all is private.
    public static func of(repos: [String], visibility: [String: RepoVisibility]) -> RecallOrigin {
        combined(repos.map { visibility[RepoVisibility.key($0)] == .public ? .public : .private })
    }
}

/// What GitHub says of a repo. Internal repos are private here: they are not public to anyone outside the org.
public enum RepoVisibility: String, Codable, Hashable, Sendable {
    case `public`
    case `private`

    /// The key a repo is kept under: GitHub's names are case-insensitive.
    public static func key(_ slug: String) -> String { slug.lowercased() }

    /// `PUBLIC`, `PRIVATE` and `INTERNAL` as `gh repo view --json visibility` spells them; nil for anything else.
    public static func parse(_ text: String) -> RepoVisibility? {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "public": .public
        case "private", "internal": .private
        default: nil
        }
    }
}
