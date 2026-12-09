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
    public var text: String {
        switch self {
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
