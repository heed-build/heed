import Foundation

enum RecallLogSchema {
    /// What a start brief gave a session and what the session then looked up, so the brief can be measured. Ids,
    /// names and counts only: no remembered text is kept here.
    static let sql = """
    CREATE TABLE briefs (
        session TEXT PRIMARY KEY,
        at REAL NOT NULL,
        cards INTEGER NOT NULL,
        components TEXT NOT NULL
    );
    CREATE TABLE brief_cards (
        session TEXT NOT NULL,
        card TEXT NOT NULL,
        PRIMARY KEY (session, card)
    );
    CREATE TABLE lookups (
        n INTEGER PRIMARY KEY,
        session TEXT NOT NULL,
        tool TEXT NOT NULL,
        target TEXT,
        results INTEGER NOT NULL,
        at REAL NOT NULL
    );
    CREATE INDEX lookups_session ON lookups (session);
    """
}

/// How a start brief did, over a window: how many sessions were briefed with how many cards, how many of those
/// sessions looked anything up afterwards, and how many brief cards a session went on to open.
public struct RecallBriefStats: Equatable, Sendable {
    public var briefs = 0
    public var cardsGiven = 0
    /// Briefed sessions that called a recall tool at least once.
    public var briefedSessionsThatLookedUp = 0
    /// Every tool call, by briefed sessions or not.
    public var lookups = 0
    /// Tool calls by briefed sessions.
    public var lookupsAfterBrief = 0
    /// Brief cards the same session opened with `recall_decision`.
    public var cardsUsed = 0

    public init() {}

    /// Three lines for `heed memory stats`.
    public var lines: [String] {
        [
            "briefs: \(briefs) sessions, \(cardsGiven) cards given",
            "cards used: \(cardsUsed) opened by the session they were given to",
            "extra lookups: \(lookupsAfterBrief) by briefed sessions (\(briefedSessionsThatLookedUp) of \(briefs) "
                + "sessions looked anything up), \(lookups) in all",
        ]
    }
}

public extension RecallIndex {
    /// Notes that `session` was briefed with `cards` for `components`. Written once per session: starting again with
    /// the same id (a resume) keeps the first brief.
    func recordBrief(session: String, cards: [String], components: [String], at time: Date = Date()) throws {
        try database.transaction {
            try database.run(
                "INSERT OR IGNORE INTO briefs (session, at, cards, components) VALUES (?, ?, ?, ?)",
                [
                    .text(session),
                    SQLiteValue(time),
                    .integer(Int64(cards.count)),
                    .text(components.joined(separator: ", ")),
                ]
            )
            for card in cards {
                try database.run(
                    "INSERT OR IGNORE INTO brief_cards (session, card) VALUES (?, ?)", [.text(session), .text(card)]
                )
            }
        }
    }

    /// Notes one tool call: which tool, what it was about (a card id or a component name; never the words searched
    /// for) and how many results it gave.
    func recordLookup(session: String, tool: String, target: String?, results: Int, at time: Date = Date()) throws {
        try database.run(
            "INSERT INTO lookups (session, tool, target, results, at) VALUES (?, ?, ?, ?, ?)",
            [.text(session), .text(tool), SQLiteValue(target), .integer(Int64(results)), SQLiteValue(time)]
        )
    }

    /// Every recorded call, oldest first: the tool and what it was about.
    func lookups() throws -> [(String, String)] {
        try database.query("SELECT tool, coalesce(target, '') FROM lookups ORDER BY n") {
            ($0[0].text ?? "", $0[1].text ?? "")
        }
    }

    func briefStats(since: Date = .distantPast) throws -> RecallBriefStats {
        var stats = RecallBriefStats()
        let since = SQLiteValue(since)
        stats.briefs = try database.scalar("SELECT count(*) FROM briefs WHERE at >= ?", [since])?.int ?? 0
        stats.cardsGiven = try database.scalar("SELECT coalesce(sum(cards), 0) FROM briefs WHERE at >= ?", [since])?
            .int ?? 0
        stats.lookups = try database.scalar("SELECT count(*) FROM lookups WHERE at >= ?", [since])?.int ?? 0
        stats.lookupsAfterBrief = try database.scalar(
            "SELECT count(*) FROM lookups l JOIN briefs b ON b.session = l.session WHERE b.at >= ?", [since]
        )?.int ?? 0
        stats.briefedSessionsThatLookedUp = try database.scalar(
            "SELECT count(*) FROM briefs b WHERE b.at >= ? AND EXISTS (SELECT 1 FROM lookups l WHERE l.session = b.session)",
            [since]
        )?.int ?? 0
        stats.cardsUsed = try database.scalar(
            """
            SELECT count(*) FROM brief_cards c JOIN briefs b ON b.session = c.session
            WHERE b.at >= ? AND EXISTS (
                SELECT 1 FROM lookups l WHERE l.session = c.session AND l.tool = 'recall_decision' AND l.target = c.card
            )
            """, [since]
        )?.int ?? 0
        return stats
    }
}
