import Foundation

/// The notice for a write to `browse.sqlite` that failed (a saved query, a pinned scope, a read): the first one in a
/// session becomes a persistent line, the rest only reach the log, so a failing disk is not a stream of notices.
public struct BrowseWriteNotice: Equatable, Sendable {
    public private(set) var reported = false

    public init() {}

    public static func text(what: String, reason: String) -> String {
        "Browse could not save \(what): \(reason.trimmingCharacters(in: CharacterSet(charactersIn: " .")))."
            + " It will be gone when heed restarts."
    }

    /// The line to show, for the first failure only.
    public mutating func failed(what: String, reason: String) -> String? {
        guard !reported else { return nil }
        reported = true
        return Self.text(what: what, reason: reason)
    }
}

/// When the rail's counts are asked again, and which ones could not be had. A count is "asked" only once GitHub
/// answers: a failure leaves it due (after a pause, so a failing one is not hammered) and says why.
public struct BrowseCountLedger: Equatable, Sendable {
    public private(set) var countedAt: [String: Date] = [:]
    public private(set) var failures: [String: (reason: String, at: Date)] = [:]

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.countedAt == rhs.countedAt && lhs.failures.mapValues(\.reason) == rhs.failures.mapValues(\.reason)
    }

    public init() {}

    /// How long a failed count waits before it is asked again.
    public static let retryAfter: TimeInterval = 120

    public mutating func succeeded(_ id: String, at time: Date) {
        countedAt[id] = time
        failures[id] = nil
    }

    public mutating func failed(_ id: String, reason: String, at time: Date) { failures[id] = (reason, time) }

    /// Forget every answer: the checkouts changed, so every count is asked again.
    public mutating func reset() {
        countedAt = [:]
        failures = [:]
    }

    public func problem(_ id: String) -> String? { failures[id]?.reason }

    /// Whether `id`'s count is older than `stale` seconds (or never had) and not just failed.
    public func isDue(_ id: String, now: Date, stale: TimeInterval) -> Bool {
        if let failure = failures[id], now.timeIntervalSince(failure.at) <= Self.retryAfter { return false }
        return now.timeIntervalSince(countedAt[id] ?? .distantPast) > stale
    }

    /// The tooltip of a count that could not be had.
    public static func unavailable(_ reason: String) -> String { "count unavailable: \(reason)" }
}

public extension BrowseOpen {
    /// The pages of `items`, and the urls that were not a url: nothing is dropped without being said.
    static func resolve(_ items: [BrowseItem]) -> (urls: [URL], skipped: [String]) {
        var urls: [URL] = []
        var skipped: [String] = []
        for item in items {
            if let url = URL(string: item.url),
               url.scheme == "https" || url.scheme == "http" { urls.append(url) } else
            {
                skipped.append(item.place)
            }
        }
        return (urls, skipped)
    }

    /// What the status line says after opening: only what was opened, and what was not.
    static func openedMessage(_ items: [BrowseItem], opened: Int, skipped: [String]) -> String {
        var text = switch opened {
        case 0: "opened nothing"
        case 1: "opened \(items.count == 1 ? items[0].place : "1 item") on GitHub"
        default: "opened \(opened) items on GitHub"
        }
        if !skipped.isEmpty { text += "; no usable link for \(skipped.joined(separator: ", "))" }
        return text
    }

    /// An org's page, only for a name GitHub could have (letters, digits and hyphens): nothing else becomes a url.
    static func orgURL(_ org: String) -> URL? {
        guard !org.isEmpty, org.count <= 39,
              org.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
        else { return nil }
        return URL(string: "https://github.com/\(org)")
    }
}
