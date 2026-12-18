import CryptoKit
import Foundation

/// Which right-rail cards you dismissed, per session. A dismissed card is hidden for that session until the card
/// changes: the key is the card's kind, the session and a fingerprint of what the card says, so a card with other words
/// (the decision was replaced, the note was seen in one more session) is a new card and shows again.
///
/// This is only a "do not draw" list. It holds no text (the fingerprint is a hash) and it never touches what the card
/// is
/// about: dismissing "Undoes a decision" keeps the decision and what you answered about it, dismissing "Added to how we
/// work here" keeps the note on. It lives in `Heed/rail-card-dismissals.json` under Application Support, so a dismissed
/// card stays gone after a restart, and it keeps the newest `limit` entries.
public struct RailCardDismissals: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// "Undoes a decision".
        case undoes
        /// "Added to how we work here".
        case noteAdded = "note_added"
    }

    /// How many dismissals are kept; the oldest go first.
    public static let limit = 200

    /// `kind|session|fingerprint` to when it was dismissed.
    public private(set) var entries: [String: Date]

    public init(entries: [String: Date] = [:]) { self.entries = entries }

    /// A short, stable hash of what a card says. It is not a secret, only a way to notice that the card changed
    /// without keeping its words.
    public static func fingerprint(_ parts: String...) -> String {
        let digest = SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func key(_ kind: Kind, session: String, fingerprint: String) -> String {
        "\(kind.rawValue)|\(session)|\(fingerprint)"
    }

    public func isDismissed(_ kind: Kind, session: String, fingerprint: String) -> Bool {
        entries[Self.key(kind, session: session, fingerprint: fingerprint)] != nil
    }

    public mutating func dismiss(_ kind: Kind, session: String, fingerprint: String, now: Date) {
        entries[Self.key(kind, session: session, fingerprint: fingerprint)] = now
        if entries.count > Self.limit {
            let oldest = entries.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.prefix(entries.count - Self.limit)
            for (key, _) in oldest {
                entries[key] = nil
            }
        }
    }

    /// Puts back an entry read from another copy of the file, keeping the later of the two.
    public mutating func restore(_ key: String, _ at: Date) {
        if let have = entries[key], have >= at { return }
        entries[key] = at
    }

    /// Forgets every dismissal of a session (it was deleted).
    public mutating func forget(session: String) {
        for key in entries.keys where key.split(separator: "|", omittingEmptySubsequences: false).dropFirst().first
            .map(String.init) == session
        {
            entries[key] = nil
        }
    }

    // MARK: On disk

    public static func defaultURL() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed/rail-card-dismissals.json")
    }

    /// What is on disk; nothing when the file is missing or unreadable (a card shows again, which is harmless).
    public static func load(from url: URL) -> RailCardDismissals {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder.iso.decode(RailCardDismissals.self, from: data)
        else { return RailCardDismissals() }
        return decoded
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

private extension JSONDecoder {
    static var iso: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

public extension UndoesFlag {
    /// What the call-out says: another decision, or the same one reworded, is a new call-out.
    var fingerprint: String { RailCardDismissals.fingerprint(card, text, why) }
}
