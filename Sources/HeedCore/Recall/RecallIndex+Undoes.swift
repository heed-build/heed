import Foundation

enum RecallUndoesSchema {
    /// What heed asked and found about a session's change and a settled decision: one row for each pair. `asked` is a
    /// look that found nothing, `flagged` a change found to undo the decision and not yet answered, and the rest are
    /// what you answered. An answered pair is never flagged again. Ids, a state and times only: no remembered text.
    static let sql = """
    CREATE TABLE undoes (
        session TEXT NOT NULL,
        card TEXT NOT NULL,
        state TEXT NOT NULL CHECK (state IN ('asked', 'flagged', 'not_related', 'restored', 'replaced')),
        asked_at REAL NOT NULL,
        at REAL NOT NULL,
        PRIMARY KEY (session, card)
    );
    CREATE INDEX undoes_session ON undoes (session, asked_at);
    """
}

/// Where a session's change and one settled decision stand.
public enum UndoesState: String, Sendable, Equatable {
    case asked
    case flagged
    /// A false alarm: you said the change has nothing to do with the decision.
    case notRelated = "not_related"
    /// You sent the decision back to the agent.
    case restored
    /// You changed it on purpose: the decision gave way to the session's change.
    case replaced

    /// Answered by you: heed does not look at this pair again.
    public var isAnswered: Bool { self == .notRelated || self == .restored || self == .replaced }
}

public extension RecallIndex {
    /// Whether heed may spend a decider call on this session and this decision now. Not when you answered the pair,
    /// not when it looked at the pair lately (`UndoesLimits.card`), not when it looked at anything of the session
    /// lately (`UndoesLimits.session`), and not when it has looked at `UndoesLimits.sessionTotal` pairs of it already.
    func undoesMayAsk(session: String, card: String, now: Date = Date()) throws -> Bool {
        if let row = try database.query(
            "SELECT state, asked_at FROM undoes WHERE session = ? AND card = ?", [.text(session), .text(card)],
            row: { (UndoesState(rawValue: $0[0].text ?? "") ?? .asked, $0[1].date ?? .distantPast) }
        ).first {
            if row.0.isAnswered || row.0 == .flagged { return false }
            if now.timeIntervalSince(row.1) < UndoesLimits.card { return false }
        }
        let latest = try database.scalar("SELECT max(asked_at) FROM undoes WHERE session = ?", [.text(session)])?.date
        if let latest, now.timeIntervalSince(latest) < UndoesLimits.session { return false }
        let total = try database.scalar("SELECT count(*) FROM undoes WHERE session = ?", [.text(session)])?.int ?? 0
        return total < UndoesLimits.sessionTotal
    }

    /// Notes that heed looked: the pair was found to undo the decision (`flagged`) or not (`asked`). An answered pair
    /// keeps what you answered.
    func undoesAsked(session: String, card: String, flagged: Bool, now: Date = Date()) throws {
        let state = flagged ? UndoesState.flagged : .asked
        try database.run(
            """
            INSERT INTO undoes (session, card, state, asked_at, at) VALUES (?, ?, ?, ?, ?)
            ON CONFLICT (session, card) DO UPDATE SET asked_at = excluded.asked_at,
                state = CASE WHEN undoes.state IN ('not_related', 'restored', 'replaced') THEN undoes.state
                             ELSE excluded.state END,
                at = CASE WHEN undoes.state IN ('not_related', 'restored', 'replaced') THEN undoes.at
                          ELSE excluded.at END
            """,
            [.text(session), .text(card), .text(state.rawValue), SQLiteValue(now), SQLiteValue(now)]
        )
    }

    /// The decisions still flagged on a session, oldest first.
    func undoesOpen(session: String) throws -> [String] {
        try database.query(
            "SELECT card FROM undoes WHERE session = ? AND state = 'flagged' ORDER BY at, card", [.text(session)]
        ) { $0[0].text ?? "" }
    }

    /// What you answered about a pair. Nothing changes for a pair that heed never flagged.
    func undoesAnswer(session: String, card: String, _ state: UndoesState, now: Date = Date()) throws {
        guard state.isAnswered else { return }
        try database.run(
            "UPDATE undoes SET state = ?, at = ? WHERE session = ? AND card = ? AND state = 'flagged'",
            [.text(state.rawValue), SQLiteValue(now), .text(session), .text(card)]
        )
    }

    /// The state of a pair, nil when heed never looked.
    func undoesState(session: String, card: String) throws -> UndoesState? {
        try database.scalar(
            "SELECT state FROM undoes WHERE session = ? AND card = ?", [.text(session), .text(card)]
        )?.text.flatMap(UndoesState.init(rawValue:))
    }

    /// Changed on purpose: the session's change replaces the decision. The card is marked replaced by the session
    /// (`session:<id>`, a source and not a card) and ends at `now`, as a later card that supersedes it would end it,
    /// and for the same reasons: only a current decision of this org can be replaced, and the pair is marked answered.
    /// The session is your own work, so it needs no more trust than any card has. False when the card is not
    /// there, is another org's, or is already replaced.
    @discardableResult
    func supersede(card id: String, bySession session: String, now: Date = Date()) throws -> Bool {
        try database.transaction {
            guard let found = try card(id, as: instance), found.org == instance, found.isCurrent else { return false }
            try database.run(
                "UPDATE cards SET superseded_by = ?, valid_until = min(coalesce(valid_until, ?), ?) "
                    + "WHERE id = ? AND superseded_by IS NULL",
                [.text("session:" + session), SQLiteValue(now), SQLiteValue(now), .text(id)]
            )
            try database.run(
                "UPDATE undoes SET state = 'replaced', at = ? WHERE session = ? AND card = ?",
                [SQLiteValue(now), .text(session), .text(id)]
            )
            return true
        }
    }

    /// Settled cards of this org about `components` (names or aliases), current ones, for the cheap first look.
    func undoesCards(components: [String]) throws -> [RecallCard] {
        var seen: Set<String> = []
        var out: [RecallCard] = []
        for name in components {
            for card in try cards(component: name, as: instance, limit: 20) where seen.insert(card.id).inserted {
                out.append(card)
            }
        }
        return out
    }
}
