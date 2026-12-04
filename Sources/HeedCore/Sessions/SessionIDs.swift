import Foundation

/// A constant two-letter id for every session (`ka`, `mo`, `ti`). Sessions are renamed by their summary and move
/// between groups as their state changes, so nothing else about a row is a stable handle; the id is. It is given when
/// the session starts, kept in its record, and never changes through a rename, a regroup, a reorder or a restart.
///
/// Rules:
/// - unique among the live sessions, and not reused while a session closed lately could still be recognised by it
///   (`reuseAfter`), so an id you remember does not point at a stranger;
/// - the first letter is never one a view key starts with (all of them start with `g`: `gs`, `gb`, `gG`), so a typed
///   id prefix and a typed view key never mean the same thing in HINT; two letters each, so the set stays
///   prefix-free (`HintLabels.clash`);
/// - pronounceable first: consonant then vowel (`ka`, `mo`) while those last, then any two letters;
/// - lower case, and matched ignoring case.
public enum SessionIDs {
    /// How long an id stays reserved after its session closed.
    public static let reuseAfter: TimeInterval = 14 * 24 * 3600

    /// Letters no id starts with: the first letters of the view keys.
    public static let defaultReservedFirst: Set<Character> = ["g"]

    private static let consonants = Array("kstdnhmrlfjpwbcvz")
    private static let vowels = Array("aeiou")
    private static let letters = Array("abcdefghijklmnopqrstuvwxyz")

    /// Every id that may be given, best first: consonant and vowel pairs, then the other pairs of letters.
    public static func candidates(reservedFirst: Set<Character> = defaultReservedFirst) -> [String] {
        var pairs: [String] = []
        var seen = Set<String>()
        func add(_ first: Character, _ second: Character) {
            guard !reservedFirst.contains(first) else { return }
            let id = String([first, second])
            if seen.insert(id).inserted { pairs.append(id) }
        }
        for consonant in consonants {
            for vowel in vowels {
                add(consonant, vowel)
            }
        }
        for first in letters {
            for second in letters {
                add(first, second)
            }
        }
        return pairs
    }

    /// The id for a session: the candidate its own identity points at, or the next free one after it. Nil only when
    /// every id is taken. The same session and the same taken set always give the same id.
    public static func assign(
        sessionID: String, taken: Set<String>, reservedFirst: Set<Character> = defaultReservedFirst
    ) -> String? {
        let all = candidates(reservedFirst: reservedFirst)
        guard !all.isEmpty else { return nil }
        let start = Int(fnv(sessionID) % UInt64(all.count))
        for offset in 0 ..< all.count {
            let id = all[(start + offset) % all.count]
            if !taken.contains(id) { return id }
        }
        return nil
    }

    /// The ids that are not free: the live sessions' (but `except`'s own), and those of sessions closed within
    /// `reuseAfter` of `now`.
    public static func taken(in domain: Domain, except sessionID: String? = nil, now: Date = Clock.now) -> Set<String> {
        var ids = Set(domain.sessions.lazy.filter { $0.id != sessionID }.compactMap(\.shortID))
        for entry in domain.history where now.timeIntervalSince(entry.closedAt) < reuseAfter {
            if let id = entry.session.shortID { ids.insert(id) }
        }
        return ids
    }

    /// The live session an id names, typed in any case; nil when none does.
    public static func session(named typed: String, in sessions: [Session]) -> Session? {
        let id = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard !id.isEmpty else { return nil }
        return sessions.first { $0.shortID == id }
    }

    /// `changes` with every upserted session carrying an id: the one it already has in `domain`, else the one it came
    /// with, else a new one. A session that arrives with an id another live session holds (a reopened one whose id
    /// was reused) gets a new id, so ids stay unique. Nothing else in `changes` is touched.
    public static func assigning(
        _ changes: [DomainChange], in domain: Domain, now: Date = Clock.now,
        reservedFirst: Set<Character> = defaultReservedFirst
    ) -> [DomainChange] {
        guard changes.contains(where: { if case .sessionUpserted = $0 { true } else { false } }) else { return changes }
        var live: [String: String] = Dictionary(
            domain.sessions.compactMap { session in session.shortID.map { (session.id, $0) } }
        ) { first, _ in first }
        let recent = taken(in: Domain(history: domain.history), now: now)
        return changes.map { change in
            guard case var .sessionUpserted(session) = change else { return change }
            if let known = live[session.id] {
                session.shortID = known
                return .sessionUpserted(session)
            }
            let others = Set(live.values)
            if let own = session.shortID, !others.contains(own) {
                live[session.id] = own
                return change
            }
            let id = assign(sessionID: session.id, taken: others.union(recent), reservedFirst: reservedFirst)
            session.shortID = id
            if let id { live[session.id] = id }
            return .sessionUpserted(session)
        }
    }

    /// FNV-1a, so an id depends on nothing but the session's identity (Swift's `hashValue` changes per launch).
    private static func fnv(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}

public extension Domain {
    /// The migration: gives every session without an id one, oldest first, and makes any repeated id unique (the
    /// older session keeps it). A domain whose sessions all have distinct ids comes back unchanged.
    func assigningSessionIDs(
        now: Date = Clock.now, reservedFirst: Set<Character> = SessionIDs.defaultReservedFirst
    ) -> Domain {
        var result = self
        let order = result.sessions.indices.sorted { result.sessions[$0].createdAt < result.sessions[$1].createdAt }
        var held = Set<String>()
        var pending: [Int] = []
        for index in order {
            if let id = result.sessions[index].shortID, held.insert(id).inserted { continue }
            pending.append(index)
        }
        let recent = SessionIDs.taken(in: Domain(history: history), now: now)
        for index in pending {
            let id = SessionIDs.assign(
                sessionID: result.sessions[index].id, taken: held.union(recent), reservedFirst: reservedFirst
            )
            result.sessions[index].shortID = id
            if let id { held.insert(id) }
        }
        return result
    }
}
