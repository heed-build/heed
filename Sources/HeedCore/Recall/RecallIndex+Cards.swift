import Foundation

enum RecallCardSchema {
    /// Cards, components and loose ends. Each card and loose end also has a row in `docs`, which is what holds its
    /// origin, its repos and its text in the full-text index: one place decides who may read it.
    static let sql = """
    CREATE TABLE cards (
        id TEXT PRIMARY KEY,
        doc INTEGER NOT NULL REFERENCES docs (n) ON DELETE CASCADE,
        text TEXT NOT NULL,
        why TEXT NOT NULL,
        rejected TEXT,
        quote TEXT NOT NULL,
        valid_from REAL NOT NULL,
        valid_until REAL,
        superseded_by TEXT,
        tier INTEGER NOT NULL,
        confidence TEXT NOT NULL CHECK (confidence IN ('once', 'settled')),
        session TEXT,
        created_at REAL NOT NULL
    );
    CREATE INDEX cards_doc ON cards (doc);
    CREATE TABLE card_sources (
        card TEXT NOT NULL,
        session TEXT NOT NULL,
        tier INTEGER NOT NULL,
        quote TEXT NOT NULL,
        merged INTEGER NOT NULL DEFAULT 0,
        at REAL NOT NULL,
        PRIMARY KEY (card, session, tier)
    );
    CREATE TABLE components (key TEXT PRIMARY KEY, name TEXT NOT NULL);
    CREATE TABLE component_aliases (alias TEXT PRIMARY KEY, name TEXT NOT NULL, component TEXT NOT NULL);
    CREATE TABLE component_evidence (
        component TEXT NOT NULL,
        kind TEXT NOT NULL CHECK (kind IN ('session', 'pull')),
        ref TEXT NOT NULL,
        at REAL NOT NULL,
        PRIMARY KEY (component, kind, ref)
    );
    CREATE TABLE card_components (card TEXT NOT NULL, component TEXT NOT NULL, PRIMARY KEY (card, component));
    CREATE INDEX card_components_component ON card_components (component);
    CREATE TABLE loose_ends (
        id TEXT PRIMARY KEY,
        doc INTEGER NOT NULL REFERENCES docs (n) ON DELETE CASCADE,
        kind TEXT NOT NULL,
        text TEXT NOT NULL,
        session TEXT,
        pull TEXT,
        raised_at REAL NOT NULL,
        state TEXT NOT NULL DEFAULT 'open' CHECK (state IN ('open', 'tackled', 'dropped')),
        closed_at REAL,
        closed_by TEXT
    );
    CREATE INDEX loose_ends_state ON loose_ends (state, raised_at);
    CREATE TABLE loose_end_components (end TEXT NOT NULL, component TEXT NOT NULL, PRIMARY KEY (end, component));
    """
}

/// Everything one summary tells the memory: the session's entry, what it was written from, and what came with it.
public struct SummaryMemory: Sendable {
    public var entry: LedgerEntry
    /// When the summary was written.
    public var at: Date
    /// The call's decisions, before heed checks them against `evidence`.
    public var drafts: [DecisionDraft]
    public var evidence: RecallEvidence
    /// A PR of the session is merged: what it decided is settled.
    public var mergedPull: Bool
    /// Review threads that are open on the session's PRs.
    public var threads: [OpenThread]
    /// What you said that puts something off (`RecallLooseEnds.laterNotes`).
    public var laterNotes: [String]

    public init(
        entry: LedgerEntry, at: Date, drafts: [DecisionDraft] = [], evidence: RecallEvidence = RecallEvidence(),
        mergedPull: Bool = false, threads: [OpenThread] = [], laterNotes: [String] = []
    ) {
        self.entry = entry
        self.at = at
        self.drafts = drafts
        self.evidence = evidence
        self.mergedPull = mergedPull
        self.threads = threads
        self.laterNotes = laterNotes
    }
}

/// What `remember` did, for the debug surface and the tests.
public struct RememberResult: Equatable, Sendable {
    public var created: [String] = []
    /// Cards that already existed and gained a source.
    public var supported: [String] = []
    /// Drafts thrown away: no quote in the record, or third-party text alone.
    public var dropped = 0
    /// Replacements refused: the old card's id.
    public var refused: [String] = []
    public var superseded: [String] = []
    public var opened: [String] = []
    public var tackled: [String] = []
    public var droppedEnds: [String] = []
}

public extension RecallIndex {
    // MARK: Writing

    /// Remembers one summary: its decisions as cards, the components it touched, its loose ends, and which earlier
    /// loose ends it closes. Extraction ran in heed from the session record; nothing here is reachable by an agent.
    @discardableResult
    func remember(_ memory: SummaryMemory) throws -> RememberResult {
        try database.transaction {
            var result = RememberResult()
            let entry = memory.entry
            let scope = entry.repos.first
            let components = try (entry.affects ?? []).map { try componentKey($0) }
            for key in components {
                try database.run(
                    "INSERT OR IGNORE INTO component_evidence (component, kind, ref, at) VALUES (?, 'session', ?, ?)",
                    [.text(key), .text(entry.id), SQLiteValue(memory.at)]
                )
            }
            let candidates = CardExtraction.candidates(memory.drafts, evidence: memory.evidence)
            result.dropped += memory.drafts.count - candidates.count
            for candidate in candidates {
                try ingest(candidate, memory: memory, scope: scope, fallback: components, result: &result)
            }
            try ingestLooseEnds(memory, components: components, result: &result)
            return result
        }
    }

    private func ingest(
        _ candidate: CardCandidate, memory: SummaryMemory, scope: String?, fallback: [String],
        result: inout RememberResult
    ) throws {
        let draft = candidate.draft
        let id = CardExtraction.id(text: draft.text, scope: scope)
        let entry = memory.entry
        let existing = try database.query("SELECT doc FROM cards WHERE id = ?", [.text(id)]) { $0[0].int64 ?? 0 }.first
        let source: [SQLiteValue] = [
            .text(id), .text(entry.id), .integer(Int64(candidate.tier.rawValue)), .text(draft.quote),
            SQLiteValue(memory.mergedPull), SQLiteValue(memory.at),
        ]
        if let doc = existing {
            try database.run(
                "INSERT OR IGNORE INTO card_sources (card, session, tier, quote, merged, at) VALUES (?, ?, ?, ?, ?, ?)",
                source
            )
            try widen(doc: doc, repos: entry.repos)
            try settle(card: id)
            result.supported.append(id)
            return
        }
        // Other people's words can support a card that is there; they never make one.
        guard candidate.mayCreate else {
            result.dropped += 1
            return
        }
        var replaced: (id: String, doc: Int64)?
        if let old = draft.supersedes, old != id,
           let row = try database.query(
               "SELECT doc, tier, superseded_by FROM cards WHERE id = ?", [.text(old)],
               row: { ($0[0].int64 ?? 0, TrustTier(rawValue: $0[1].int ?? 0) ?? .thirdParty, $0[2].text) }
           ).first
        {
            // Replacing a decision needs equal or higher trust than the one it replaces, and only the current one
            // can be replaced.
            guard candidate.tier >= row.1, row.2 == nil else {
                result.refused.append(old)
                return
            }
            replaced = (old, row.0)
        }
        let body = [draft.why, draft.rejected.map { "Rejected: \($0)" }, "Quote: \(draft.quote)"]
            .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
        try indexLocked([RecallDocument(
            id: "card:\(id)", kind: .card, session: entry.id, repos: entry.repos, title: draft.text, body: body,
            at: memory.at
        )])
        let doc = try database.scalar("SELECT n FROM docs WHERE id = ?", [.text("card:\(id)")])?.int64 ?? 0
        let from = draft.validFrom ?? memory.at
        try database.run(
            "INSERT INTO cards (id, doc, text, why, rejected, quote, valid_from, valid_until, tier, confidence, session, "
                + "created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            [
                .text(id), .integer(doc), .text(draft.text), .text(draft.why), SQLiteValue(draft.rejected),
                .text(draft.quote), SQLiteValue(from), SQLiteValue(draft.validUntil),
                .integer(Int64(candidate.tier.rawValue)),
                .text(CardConfidence.of(tier: candidate.tier, mergedPull: memory.mergedPull).rawValue),
                .text(entry.id), SQLiteValue(memory.at),
            ]
        )
        try database.run(
            "INSERT OR IGNORE INTO card_sources (card, session, tier, quote, merged, at) VALUES (?, ?, ?, ?, ?, ?)",
            source
        )
        let named = try draft.components.map { try componentKey($0) }
        for key in named.isEmpty ? fallback : named {
            try database.run(
                "INSERT OR IGNORE INTO card_components (card, component) VALUES (?, ?)", [.text(id), .text(key)]
            )
        }
        if let replaced {
            // The new card is at least as private as the one it replaces, and keeps its repos so a repo going private
            // later reaches both.
            try database.run(
                "INSERT OR IGNORE INTO doc_repos (doc, repo) SELECT ?, repo FROM doc_repos WHERE doc = ?",
                [.integer(doc), .integer(replaced.doc)]
            )
            try database.run(
                "UPDATE docs SET origin = 'private' WHERE n = ? "
                    + "AND (SELECT origin FROM docs WHERE n = ?) = 'private'", [.integer(doc), .integer(replaced.doc)]
            )
            try database.run(
                "UPDATE cards SET superseded_by = ?, valid_until = min(coalesce(valid_until, ?), ?) WHERE id = ?",
                [.text(id), SQLiteValue(from), SQLiteValue(from), .text(replaced.id)]
            )
            result.superseded.append(replaced.id)
        }
        result.created.append(id)
    }

    /// Adds `repos` to a row's repos and keeps its origin at the most restrictive of them.
    private func widen(doc: Int64, repos: [String]) throws {
        for repo in Set(repos.map(RepoVisibility.key)) {
            try database.run("INSERT OR IGNORE INTO doc_repos (doc, repo) VALUES (?, ?)", [.integer(doc), .text(repo)])
        }
        let known = try visibility()
        let all = try database.query("SELECT repo FROM doc_repos WHERE doc = ?", [.integer(doc)]) { $0[0].text ?? "" }
        if RecallOrigin.of(repos: all, visibility: known) == .private {
            try database.run("UPDATE docs SET origin = 'private' WHERE n = ?", [.integer(doc)])
        }
    }

    /// Settled when a source that may create a card is yours, or is backed by a merged PR. It only ever rises.
    private func settle(card id: String) throws {
        let tiers = try database.query(
            "SELECT tier, merged FROM card_sources WHERE card = ?", [.text(id)]
        ) { (TrustTier(rawValue: $0[0].int ?? 0) ?? .thirdParty, $0[1].bool ?? false) }
        let tier = tiers.map(\.0).max() ?? .thirdParty
        let settled = tiers.contains { CardConfidence.of(tier: $0.0, mergedPull: $0.1) == .settled }
        try database.run(
            "UPDATE cards SET tier = max(tier, ?), confidence = CASE WHEN ? THEN 'settled' ELSE confidence END "
                + "WHERE id = ?", [.integer(Int64(tier.rawValue)), SQLiteValue(settled), .text(id)]
        )
    }

    /// A PR of `session` merged: the cards it backed are settled.
    func markMerged(session: String) throws {
        try database.transaction {
            try database.run("UPDATE card_sources SET merged = 1 WHERE session = ?", [.text(session)])
            let ids = try database.query(
                "SELECT DISTINCT card FROM card_sources WHERE session = ?", [.text(session)]
            ) { $0[0].text ?? "" }
            for id in ids {
                try settle(card: id)
            }
        }
    }

    /// Removes a card and what was built from it: its sources, its components, its text in the index, and the
    /// replacement mark it left on an older card.
    func removeCard(_ id: String) throws {
        try database.transaction {
            guard let doc = try database.scalar("SELECT doc FROM cards WHERE id = ?", [.text(id)])?.int64
            else { return }
            try database.run(
                "UPDATE cards SET superseded_by = NULL, valid_until = NULL WHERE superseded_by = ?", [.text(id)]
            )
            for table in ["card_sources", "card_components"] {
                try database.run("DELETE FROM \(table) WHERE card = ?", [.text(id)])
            }
            try database.run("DELETE FROM cards WHERE id = ?", [.text(id)])
            try database.run("DELETE FROM doc_repos WHERE doc = ?", [.integer(doc)])
            try database.run("DELETE FROM docs WHERE n = ?", [.integer(doc)])
        }
    }

    // MARK: Components

    /// The canonical key of a component name, made if it is new: aliases lead to what they were merged into.
    @discardableResult
    internal func componentKey(_ name: String) throws -> String {
        var key = CardExtraction.key(name)
        for _ in 0 ..< 4 {
            guard let next = try database.scalar(
                "SELECT component FROM component_aliases WHERE alias = ?", [.text(key)]
            )?.text, next != key else { break }
            key = next
        }
        try database.run(
            "INSERT OR IGNORE INTO components (key, name) VALUES (?, ?)",
            [.text(key), .text(name.trimmingCharacters(in: .whitespacesAndNewlines))]
        )
        return key
    }

    /// Derives components from merged PRs: names the code gives to paths that change together. The names join the
    /// components the summaries seeded, and each PR counts as evidence for its component. An alias you made stays.
    func recordMergedPulls(_ pulls: [MergedPull]) throws {
        let at = Dictionary(pulls.map { ($0.ref, $0.mergedAt) }) { first, _ in first }
        try database.transaction {
            for group in RecallComponents.groups(pulls: pulls) {
                let key = try componentKey(group.name)
                for alias in group.aliases {
                    let aliasKey = CardExtraction.key(alias)
                    guard aliasKey != key,
                          try database
                          .scalar("SELECT 1 FROM component_aliases WHERE alias = ?", [.text(aliasKey)]) == nil
                    else { continue }
                    try mergeKeys(aliasKey, into: key, name: alias)
                }
                for ref in group.pulls {
                    try database.run(
                        "INSERT OR IGNORE INTO component_evidence (component, kind, ref, at) VALUES (?, 'pull', ?, ?)",
                        [.text(key), .text(ref), SQLiteValue(at[ref] ?? Date())]
                    )
                }
            }
        }
    }

    /// `from` is the same thing as `into` from now on: its evidence, cards and loose ends move, and its name becomes
    /// an alias, so nothing recorded under either is split.
    private func mergeKeys(_ from: String, into: String, name: String) throws {
        guard from != into else { return }
        for (table, column) in [
            ("component_evidence", "component"), ("card_components", "component"), (
                "loose_end_components",
                "component"
            ),
        ] {
            try database.run(
                "UPDATE OR IGNORE \(table) SET \(column) = ? WHERE \(column) = ?",
                [.text(into), .text(from)]
            )
            try database.run("DELETE FROM \(table) WHERE \(column) = ?", [.text(from)])
        }
        try database.run("UPDATE component_aliases SET component = ? WHERE component = ?", [.text(into), .text(from)])
        let shown = try database.scalar("SELECT name FROM components WHERE key = ?", [.text(from)])?.text ?? name
        try database.run(
            "INSERT OR REPLACE INTO component_aliases (alias, name, component) VALUES (?, ?, ?)",
            [.text(from), .text(shown), .text(into)]
        )
        try database.run("DELETE FROM components WHERE key = ?", [.text(from)])
    }

    /// Merges `from` into `into` (an edit you make on the component's page).
    func mergeComponent(_ from: String, into: String) throws {
        try database.transaction {
            let target = try componentKey(into)
            try mergeKeys(CardExtraction.key(from), into: target, name: from)
        }
    }

    /// Gives a component another name. The old name stays as an alias, so history is not split.
    func renameComponent(_ from: String, to name: String) throws {
        try database.transaction {
            let old = try componentKey(from)
            let new = CardExtraction.key(name)
            guard !new.isEmpty else { return }
            if new != old {
                try database.run(
                    "INSERT OR IGNORE INTO components (key, name) VALUES (?, ?)", [.text(new), .text(name)]
                )
                // The new name is not an alias of anything any more.
                try database.run("DELETE FROM component_aliases WHERE alias = ?", [.text(new)])
                try mergeKeys(old, into: new, name: from)
            }
            try database.run("UPDATE components SET name = ? WHERE key = ?", [.text(name), .text(new)])
        }
    }

    // MARK: Loose ends

    private func ingestLooseEnds(_ memory: SummaryMemory, components: [String], result: inout RememberResult) throws {
        let entry = memory.entry
        var seen: Set<String> = []
        func open(_ kind: LooseEnd.Kind, _ text: String, pull: String?, at: Date) throws {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let scope = kind == .reviewThread ? (pull ?? entry.id) : entry.id
            let id = RecallLooseEnds.id(kind: kind, text: text, scope: scope)
            seen.insert(id)
            guard try database.scalar("SELECT 1 FROM loose_ends WHERE id = ?", [.text(id)]) == nil else { return }
            try indexLocked([RecallDocument(
                id: "loose:\(id)", kind: .looseEnd, session: entry.id, repos: entry.repos, title: text, at: at,
                external: kind == .reviewThread
            )])
            let doc = try database.scalar("SELECT n FROM docs WHERE id = ?", [.text("loose:\(id)")])?.int64 ?? 0
            try database.run(
                "INSERT INTO loose_ends (id, doc, kind, text, session, pull, raised_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                [
                    .text(id),
                    .integer(doc),
                    .text(kind.rawValue),
                    .text(text),
                    .text(entry.id),
                    SQLiteValue(pull),
                    SQLiteValue(at),
                ]
            )
            for key in components {
                try database.run(
                    "INSERT OR IGNORE INTO loose_end_components (end, component) VALUES (?, ?)", [.text(id), .text(key)]
                )
            }
            result.opened.append(id)
        }
        for text in entry.followUps {
            try open(.followUp, text, pull: entry.pulls.first?.description, at: memory.at)
        }
        for thread in memory.threads {
            try open(.reviewThread, thread.text, pull: thread.pull, at: thread.at)
        }
        for note in memory.laterNotes {
            try open(.laterNote, note, pull: nil, at: memory.at)
        }
        // A follow-up this session no longer lists was let go.
        let mine = try database.query(
            "SELECT id FROM loose_ends WHERE session = ? AND kind = ? AND state = 'open'",
            [.text(entry.id), .text(LooseEnd.Kind.followUp.rawValue)]
        ) { $0[0].text ?? "" }
        for id in mine where !seen.contains(id) {
            try close(id, as: .dropped, by: nil, at: memory.at)
            result.droppedEnds.append(id)
        }
        // A later session closes what it addresses.
        let record = RecallLooseEnds.Record(entry, at: memory.at)
        let rows = try database.query(
            "SELECT id, text, session, pull, raised_at FROM loose_ends WHERE state = 'open'"
        ) { ($0[0].text ?? "", $0[1].text ?? "", $0[2].text, $0[3].text, $0[4].date ?? .distantPast) }
        for row in rows {
            let keys = try database.query(
                "SELECT component FROM loose_end_components WHERE end = ?", [.text(row.0)]
            ) { $0[0].text ?? "" }
            if RecallLooseEnds.addresses(
                text: row.1, components: Set(keys), pull: row.3, raisedAt: row.4, session: row.2, by: record
            ) {
                try close(row.0, as: .tackled, by: entry.id, at: memory.at)
                result.tackled.append(row.0)
            }
        }
    }

    private func close(_ id: String, as state: LooseEndState, by session: String?, at: Date) throws {
        try database.run(
            "UPDATE loose_ends SET state = ?, closed_at = ?, closed_by = ? WHERE id = ? AND state = 'open'",
            [.text(state.rawValue), SQLiteValue(at), SQLiteValue(session), .text(id)]
        )
    }

    /// You let a loose end go (or say it is done): the only edit a loose end takes from a person.
    func setLooseEnd(_ id: String, _ state: LooseEndState, at time: Date = Date()) throws {
        try database.run(
            "UPDATE loose_ends SET state = ?, closed_at = ?, closed_by = NULL WHERE id = ?",
            [.text(state.rawValue), state == .open ? .null : SQLiteValue(time), .text(id)]
        )
    }

    /// The review threads that are open on `pull` now: a thread of its that is not among them was resolved, so its
    /// loose end is tackled.
    func syncReviewThreads(pull: String, open: [OpenThread], at time: Date = Date()) throws {
        try database.transaction {
            let ids = Set(open.map { RecallLooseEnds.id(
                kind: .reviewThread,
                text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines),
                scope: pull
            ) })
            let rows = try database.query(
                "SELECT id FROM loose_ends WHERE kind = ? AND pull = ? AND state = 'open'",
                [.text(LooseEnd.Kind.reviewThread.rawValue), .text(pull)]
            ) { $0[0].text ?? "" }
            for id in rows where !ids.contains(id) {
                try close(id, as: .tackled, by: nil, at: time)
            }
        }
    }

    // MARK: Reading

    /// The cards `caller` may read, newest first. This org's cards for this org; another org sees only public-origin
    /// ones. Replaced cards are left out unless asked for. `component` follows aliases.
    func cards(
        component: String? = nil, as caller: String, includeSuperseded: Bool = false, briefOnly: Bool = false,
        limit: Int = 50
    ) throws -> [RecallCard] {
        var clauses = ["(d.org = ? OR d.origin = 'public')"]
        var values: [SQLiteValue] = [.text(caller)]
        if let component {
            clauses.append("c.id IN (SELECT card FROM card_components WHERE component = ?)")
            try values.append(.text(resolvedKey(component)))
        }
        if !includeSuperseded { clauses.append("c.superseded_by IS NULL") }
        if briefOnly { clauses.append("(c.confidence = 'settled' OR c.tier = \(TrustTier.you.rawValue))") }
        values.append(.integer(Int64(limit)))
        return try cardRows(
            "WHERE " + clauses.joined(separator: " AND ") + " ORDER BY c.valid_from DESC, c.id LIMIT ?",
            values
        )
    }

    /// One card, when `caller` may read it.
    func card(_ id: String, as caller: String) throws -> RecallCard? {
        try cardRows("WHERE c.id = ? AND (d.org = ? OR d.origin = 'public')", [.text(id), .text(caller)]).first
    }

    /// What a session is told when it starts on `components`: current cards that are settled or yours, never the
    /// ones still seen once from an agent.
    func brief(components: [String], as caller: String, limit: Int = 12) throws -> [RecallCard] {
        var out: [RecallCard] = []
        var seen: Set<String> = []
        for component in components {
            for card in try cards(component: component, as: caller, briefOnly: true, limit: limit)
                where seen.insert(card.id).inserted
            {
                out.append(card)
            }
        }
        return Array(out.prefix(limit))
    }

    private func cardRows(_ tail: String, _ values: [SQLiteValue]) throws -> [RecallCard] {
        let rows = try database.query(
            """
            SELECT c.id, c.text, c.why, c.rejected, c.quote, c.valid_from, c.valid_until, c.superseded_by, c.tier,
                   c.confidence, c.session, d.origin, d.org,
                   (SELECT count(*) FROM card_sources s WHERE s.card = c.id),
                   (SELECT count(*) FROM card_sources s WHERE s.card = c.id AND s.tier = 0)
            FROM cards c JOIN docs d ON d.n = c.doc
            \(tail)
            """, values
        ) { row in
            RecallCard(
                id: row[0].text ?? "", text: row[1].text ?? "", why: row[2].text ?? "", rejected: row[3].text,
                quote: row[4].text ?? "", validFrom: row[5].date ?? .distantPast, validUntil: row[6].date,
                supersededBy: row[7].text, components: [], tier: TrustTier(rawValue: row[8].int ?? 0) ?? .thirdParty,
                confidence: CardConfidence(rawValue: row[9].text ?? "") ?? .once,
                origin: RecallOrigin(rawValue: row[11].text ?? "") ?? .private,
                org: row[12].text ?? instance, session: row[10].text, sources: row[13].int ?? 0,
                supportedByOthers: row[14].int ?? 0
            )
        }
        return try rows.map { card in
            var card = card
            card.components = try database.query(
                "SELECT c.name FROM card_components cc JOIN components c ON c.key = cc.component WHERE cc.card = ? ORDER BY c.name",
                [.text(card.id)]
            ) { $0[0].text ?? "" }
            return card
        }
    }

    private func resolvedKey(_ name: String) throws -> String {
        var key = CardExtraction.key(name)
        for _ in 0 ..< 4 {
            guard let next = try database.scalar(
                "SELECT component FROM component_aliases WHERE alias = ?", [.text(key)]
            )?.text, next != key else { break }
            key = next
        }
        return key
    }

    /// The components with enough evidence to show (3 sessions or 2 merged PRs), or `all`. Another org's caller sees
    /// only the components that have a public card, with no counts of the work behind them.
    func components(as caller: String, all: Bool = false) throws -> [RecallComponent] {
        let foreign = caller != instance
        let rows = try database.query(
            """
            SELECT k.key, k.name,
                   (SELECT count(*) FROM component_evidence e WHERE e.component = k.key AND e.kind = 'session'),
                   (SELECT count(*) FROM component_evidence e WHERE e.component = k.key AND e.kind = 'pull'),
                   (SELECT max(e.at) FROM component_evidence e WHERE e.component = k.key),
                   (SELECT count(*) FROM card_components cc JOIN cards c ON c.id = cc.card JOIN docs d ON d.n = c.doc
                    WHERE cc.component = k.key AND c.superseded_by IS NULL AND (d.org = ? OR d.origin = 'public'))
            FROM components k ORDER BY k.name
            """, [.text(caller)]
        ) { ($0[0].text ?? "", $0[1].text ?? "", $0[2].int ?? 0, $0[3].int ?? 0, $0[4].date, $0[5].int ?? 0) }
        return try rows.compactMap { key, name, sessions, pulls, last, cards in
            if foreign {
                guard cards > 0 else { return nil }
            } else if !all, !RecallComponents.isShown(sessions: sessions, pulls: pulls) {
                return nil
            }
            let aliases = try database.query(
                "SELECT name FROM component_aliases WHERE component = ? ORDER BY name", [.text(key)]
            ) { $0[0].text ?? "" }
            return RecallComponent(
                name: name, aliases: aliases, sessions: foreign ? 0 : sessions, pulls: foreign ? 0 : pulls,
                cards: cards,
                lastAt: foreign ? nil : last
            )
        }
    }

    /// Loose ends `caller` may read, newest first, in one state (or any).
    func looseEnds(state: LooseEndState? = nil, as caller: String, limit: Int = 100) throws -> [LooseEnd] {
        var clauses = ["(d.org = ? OR d.origin = 'public')"]
        var values: [SQLiteValue] = [.text(caller)]
        if let state {
            clauses.append("l.state = ?")
            values.append(.text(state.rawValue))
        }
        values.append(.integer(Int64(limit)))
        let rows = try database.query(
            """
            SELECT l.id, l.kind, l.text, l.session, l.pull, l.raised_at, l.state, l.closed_at, l.closed_by, d.origin,
                   d.external
            FROM loose_ends l JOIN docs d ON d.n = l.doc
            WHERE \(clauses.joined(separator: " AND ")) ORDER BY l.raised_at DESC, l.id LIMIT ?
            """, values
        ) { row in
            LooseEnd(
                id: row[0].text ?? "", kind: LooseEnd.Kind(rawValue: row[1].text ?? "") ?? .followUp,
                text: row[2].text ?? "", components: [], session: row[3].text, pull: row[4].text,
                raisedAt: row[5].date ?? .distantPast, state: LooseEndState(rawValue: row[6].text ?? "") ?? .open,
                closedAt: row[7].date, closedBy: row[8].text,
                origin: RecallOrigin(rawValue: row[9].text ?? "") ?? .private,
                external: row[10].bool ?? false
            )
        }
        return try rows.map { end in
            var end = end
            end.components = try database.query(
                "SELECT c.name FROM loose_end_components x JOIN components c ON c.key = x.component WHERE x.end = ? ORDER BY c.name",
                [.text(end.id)]
            ) { $0[0].text ?? "" }
            return end
        }
    }

    /// Never tackled: the open loose ends, oldest first, each with how much happened in its components since it was
    /// raised (sessions and merged PRs). Another org's caller gets the public ones with no counts.
    func neverTackled(as caller: String, now: Date = Date()) throws -> [NeverTackled] {
        let foreign = caller != instance
        return try looseEnds(state: .open, as: caller, limit: 1000).sorted { $0.raisedAt < $1.raisedAt }.map { end in
            var sessions = 0, pulls = 0
            if !foreign {
                for kind in ["session", "pull"] {
                    let count = try database.scalar(
                        """
                        SELECT count(DISTINCT e.ref) FROM component_evidence e
                        WHERE e.kind = ? AND e.at > ? AND e.ref != ?
                          AND e.component IN (SELECT component FROM loose_end_components WHERE end = ?)
                        """, [.text(kind), SQLiteValue(end.raisedAt), .text(end.session ?? ""), .text(end.id)]
                    )?.int ?? 0
                    if kind == "session" { sessions = count } else { pulls = count }
                }
            }
            return NeverTackled(
                end: end,
                days: Int(end.age(now: now) / 86400),
                sessionsSince: sessions,
                pullsSince: pulls
            )
        }
    }

    /// How many open loose ends are older than `days` (the Helpers card's "2 are over a week old").
    func staleLooseEnds(olderThan days: Int = 7, as caller: String, now: Date = Date()) throws -> Int {
        try looseEnds(state: .open, as: caller, limit: 1000).count(where: { $0.age(now: now) > Double(days) * 86400 })
    }
}
