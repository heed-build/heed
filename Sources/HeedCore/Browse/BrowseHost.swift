import Foundation

/// Which Git host a remote is on. Browse asks github.com's search and `gh` is called with no host, so a checkout whose
/// `origin` is on GitHub Enterprise (or GitLab, or anywhere else) is not one of Browse's: it must not become
/// `Repo(acme, app)` and be searched on github.com, where another `acme/app` may exist.
public enum BrowseHost {
    /// The host of a remote URL, lowercased, without user, password or port: `https://u@ghe.corp:8443/a/b.git`,
    /// `ssh://git@ghe.corp/a/b`, `git@ghe.corp:a/b`, `ghe.corp:a/b`. Nil for a path or anything with no host.
    public static func host(of remote: String) -> String? {
        let text = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        var authority: Substring
        if let range = text.range(of: "://") {
            if text[..<range.lowerBound].lowercased() == "file" { return nil }
            let after = text[range.upperBound...]
            authority = after.prefix { $0 != "/" }
        } else if let colon = text.firstIndex(of: ":"), !text.hasPrefix("/"), !text.hasPrefix(".") {
            let before = text[..<colon]
            guard !before.contains("/") else { return nil }
            authority = before
        } else {
            return nil
        }
        if let at = authority.lastIndex(of: "@") { authority = authority[authority.index(after: at)...] }
        if authority.hasPrefix("["), let close = authority.firstIndex(of: "]") {
            authority = authority[authority.index(after: authority.startIndex) ..< close]
        } else if let colon = authority.firstIndex(of: ":") {
            authority = authority[..<colon]
        }
        let host = authority.lowercased()
        return host.isEmpty ? nil : host
    }

    /// Whether `host` is github.com as far as heed can tell. An SSH alias (`github.com-work`, `gh`) names github.com in
    /// the user's ssh config and cannot be told from here, so a host with no dot, or one that starts `github.com`, is
    /// taken to be github.com: refusing it would drop a real checkout.
    public static func isGitHub(_ host: String?) -> Bool {
        guard let host else { return true }
        return host.hasPrefix("github.com") || host.hasSuffix(".github.com") || !host.contains(".")
    }

    /// The host of `remote` when it is not github.com; nil for github.com, an alias, or no host.
    public static func otherHost(of remote: String) -> String? {
        let found = host(of: remote)
        return isGitHub(found) ? nil : found
    }

    /// What a repo on another host says in Browse.
    public static func reason(repo: String, host: String) -> String {
        "\(repo) is on \(host), not github.com: Browse only searches github.com"
    }
}
