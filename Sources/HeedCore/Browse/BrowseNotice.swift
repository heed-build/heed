import Foundation

/// Something Browse tells you about a list that is true for as long as the list is on screen: GitHub left things
/// out, or answered "nothing" for a place it would not let the token read. The list says it in its banner; an empty
/// list that is empty because GitHub withheld the place is never drawn as an empty list.
public enum BrowseNotice: Equatable, Sendable {
    /// GitHub answers a search over an org this token is not SAML-authorised for with no results and no error, so the
    /// list would be empty without a word. `url` is where gh says to authorise it, when it said.
    case samlRequired(org: String, url: String?)
    /// Items the answer withheld, by why: an organisation's SAML enforcement, or its IP allow list.
    case withheld(saml: Int, ipAllowList: Int)
    /// The GraphQL allowance is nearly spent (`GitHubRateLimit`); `resetsAt` when GitHub said when it refills.
    case rateLimit(resetsAt: Date?)

    public var text: String {
        switch self {
        case let .rateLimit(resetsAt):
            "GitHub rate limit nearly used: " +
                (resetsAt.map { "resets at \(Self.clock($0))" } ?? "it refills within the hour")
        case let .samlRequired(org, url):
            "\(org) needs SAML authorization for this token. Authorize it: "
                + (url ?? "github.com/settings/applications, or gh auth refresh")
        case let .withheld(saml, ipAllowList):
            [
                saml > 0 ? Self.items(saml) + " hidden by SAML: authorize the GitHub CLI for that org"
                    + " (gh auth refresh, or github.com/settings/applications)" : nil,
                ipAllowList > 0 ? Self.items(ipAllowList) + " hidden by an IP allow list: reach GitHub from an"
                    + " address the org allows" : nil,
            ].compactMap(\.self).joined(separator: ". ")
        }
    }

    static func clock(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func items(_ count: Int) -> String { "\(count) item\(count == 1 ? "" : "s")" }

    /// What gh says when the token is not authorised for an org (`Resource protected by organization SAML
    /// enforcement`), and the address it gives to authorise it (`Authorize in your web browser:  https://…`); nil for
    /// any other message.
    public static func saml(in message: String, org: String) -> BrowseNotice? {
        guard message.contains("SAML enforcement") else { return nil }
        let url = message.split(whereSeparator: \.isNewline).lazy
            .compactMap { line -> String? in
                guard line.contains("Authorize in your web browser") else { return nil }
                return line.split(whereSeparator: \.isWhitespace).last { $0.hasPrefix("https://") }.map(String.init)
            }.first
        return .samlRequired(org: org, url: url)
    }

    /// The notices an answer's withheld entries make.
    static func withheld(saml: Int, ipAllowList: Int) -> [BrowseNotice] {
        saml + ipAllowList > 0 ? [.withheld(saml: saml, ipAllowList: ipAllowList)] : []
    }
}

/// Whether an org's SAML enforcement is what an empty search means. A search over an org the token may not read answers
/// with zero results and no error, so when a named place comes back empty, one cheap `gh repo list ORG --limit 1` asks
/// the question gh answers properly. The answer is kept for five minutes per org, so refreshing an empty scope does not
/// ask again each time.
public final class BrowseSAMLProbe: @unchecked Sendable {
    public static let shared = BrowseSAMLProbe()
    static let keep: TimeInterval = 300

    private let lock = NSLock()
    private var known: [String: (at: Date, notice: BrowseNotice?)] = [:]

    public init() {}

    func notice(for org: String, now: Date) async -> BrowseNotice? {
        let key = org.lowercased()
        let cached = lock.withLock { known[key] }
        if let cached, now.timeIntervalSince(cached.at) < Self.keep { return cached.notice }
        guard let result = try? await GitHub.gh(
            ["repo", "list", org, "--limit", "1"], operation: "repo list (SAML probe)", timeout: .seconds(20),
            caller: "browse.probe"
        ) else { return nil }
        let notice = result.succeeded ? nil : BrowseNotice.saml(in: result.stderr + "\n" + result.stdout, org: org)
        lock.withLock { known[key] = (now, notice) }
        return notice
    }
}

/// How much of GitHub's GraphQL allowance is left, as the last answer said (`rateLimit { remaining }`, which every
/// query asks for and the call log keeps). When it falls under `low` the list says so, once, until the allowance
/// refills: GitHub's reset time is asked for then, with `gh api rate_limit`, which does not spend any of it.
public final class GitHubRateLimit: @unchecked Sendable {
    public static let shared = GitHubRateLimit()
    public static let low = 100

    private let lock = NSLock()
    private var noticed: (resetsAt: Date?, until: Date)?

    public init() {}

    /// A query just answered with `remaining` left.
    func saw(remaining: Int?, now: Date = Date()) async {
        guard let remaining, remaining < Self.low else { return }
        let first = lock.withLock { () -> Bool in
            if let noticed, noticed.until > now { return false }
            noticed = (nil, now.addingTimeInterval(3600))
            return true
        }
        guard first else { return }
        let reset = try? await GitHub.gh(
            ["api", "rate_limit", "--jq", ".resources.graphql.reset"], operation: "GET rate_limit",
            timeout: .seconds(10),
            caller: "github.ratelimit"
        )
        guard let reset, reset.succeeded,
              let seconds = TimeInterval(reset.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return }
        let at = Date(timeIntervalSince1970: seconds)
        lock.withLock { noticed = (at, at) }
    }

    /// The notice while the allowance is short, until it refills.
    public func notice(now: Date = Date()) -> BrowseNotice? {
        lock.withLock {
            guard let noticed, noticed.until > now else { return nil }
            return .rateLimit(resetsAt: noticed.resetsAt)
        }
    }

    public func forget() { lock.withLock { noticed = nil } }
}
