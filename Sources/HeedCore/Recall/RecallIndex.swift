import Foundation

/// One match of a search: what the row is, how it matched, and the text around the match. It is built only from rows
/// the query layer let through, so holding one means the caller was allowed to read it.
public struct RecallHit: Hashable, Sendable {
    public var id: String
    public var kind: RecallDocument.Kind
    public var session: String?
    /// The org (or `@personal`) whose index holds it.
    public var org: String
    public var origin: RecallOrigin
    public var external: Bool
    public var at: Date
    public var title: String
    public var snippet: String
    /// FTS5's bm25 rank: lower is a better match, and comparable across indexes.
    public var score: Double
}

/// One org's full-text index (`recall/org-acme.sqlite`, `recall/personal.sqlite`): the ledger's versions, the timeline,
/// PR and issue text, and persona and helper talks, in SQLite FTS5. Like the Mindmap, an org's index is a file of its
/// own: no query can mix two orgs' rows by accident, and dropping an org is deleting its file.
///
/// The origin of a row is never passed in. The index works it out from the repos the row is about and the visibility
/// it has recorded for them (`record`), and `search` filters on it in the query, so the text of a row the caller may
/// not read is never selected, never mind handed on.
public actor RecallIndex {
    public nonisolated let instance: String
    let database: SQLiteDatabase

    /// `~/Library/Application Support/Heed/recall/`.
    public static func defaultDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed/recall", isDirectory: true)
    }

    public init(instance: String, path: String) throws {
        self.instance = instance
        database = try SQLiteDatabase(path: path)
        try database.migrate(Self.schema)
        // A file belongs to the org it was made for: opening it as another org's would show that org its rows.
        if let owner = try database.scalar("SELECT value FROM meta WHERE key = 'instance'")?.text {
            guard owner == instance else {
                throw SQLiteError(code: 1, message: "this index belongs to \(owner), not \(instance)", sql: "")
            }
        } else {
            try database.run("INSERT INTO meta (key, value) VALUES ('instance', ?)", [.text(instance)])
        }
    }

    public static func inMemory(instance: String) throws -> RecallIndex {
        try RecallIndex(instance: instance, path: ":memory:")
    }

    static let schema = [
        SQLiteMigration(sql: """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE repo_visibility (
            repo TEXT PRIMARY KEY,
            visibility TEXT NOT NULL CHECK (visibility IN ('public', 'private', 'unknown')),
            checked_at REAL NOT NULL
        );
        CREATE TABLE docs (
            n INTEGER PRIMARY KEY,
            id TEXT NOT NULL UNIQUE,
            kind TEXT NOT NULL,
            session TEXT,
            org TEXT NOT NULL,
            origin TEXT NOT NULL DEFAULT 'private' CHECK (origin IN ('private', 'public')),
            external INTEGER NOT NULL DEFAULT 0,
            at REAL NOT NULL,
            title TEXT NOT NULL,
            body TEXT NOT NULL
        );
        CREATE INDEX docs_session ON docs (session);
        CREATE TABLE doc_repos (
            doc INTEGER NOT NULL REFERENCES docs (n) ON DELETE CASCADE,
            repo TEXT NOT NULL,
            PRIMARY KEY (doc, repo)
        );
        CREATE INDEX doc_repos_repo ON doc_repos (repo);
        CREATE VIRTUAL TABLE docs_fts USING fts5(
            title, body, content = 'docs', content_rowid = 'n', tokenize = 'porter unicode61'
        );
        CREATE TRIGGER docs_after_insert AFTER INSERT ON docs BEGIN
            INSERT INTO docs_fts (rowid, title, body) VALUES (new.n, new.title, new.body);
        END;
        CREATE TRIGGER docs_after_delete AFTER DELETE ON docs BEGIN
            INSERT INTO docs_fts (docs_fts, rowid, title, body) VALUES ('delete', old.n, old.title, old.body);
        END;
        CREATE TRIGGER docs_after_update AFTER UPDATE OF title, body ON docs BEGIN
            INSERT INTO docs_fts (docs_fts, rowid, title, body) VALUES ('delete', old.n, old.title, old.body);
            INSERT INTO docs_fts (rowid, title, body) VALUES (new.n, new.title, new.body);
        END;
        """),
        SQLiteMigration(sql: RecallCardSchema.sql),
        SQLiteMigration(sql: RecallLogSchema.sql),
        SQLiteMigration(sql: RecallUndoesSchema.sql),
    ]

    // MARK: Visibility

    /// What is known of each repo (public or private), by lowercased slug. A repo that is unresolved is not here.
    public func visibility() throws -> [String: RepoVisibility] {
        var known: [String: RepoVisibility] = [:]
        for (repo, value) in try database.query("SELECT repo, visibility FROM repo_visibility", row: { row in
            (row[0].text ?? "", row[1].text ?? "")
        }) {
            if let visibility = RepoVisibility(rawValue: value) { known[repo] = visibility }
        }
        return known
    }

    /// When a repo was last asked about and what it answered (`nil`: unresolved).
    public func visibilityRecord(of repo: String) throws -> (visibility: RepoVisibility?, checkedAt: Date)? {
        try database.query(
            "SELECT visibility, checked_at FROM repo_visibility WHERE repo = ?", [.text(RepoVisibility.key(repo))]
        ) { row in
            (RepoVisibility(rawValue: row[0].text ?? ""), row[1].date ?? .distantPast)
        }.first
    }

    /// Records what GitHub says of `repo`. Going private applies to every row already about it, at once, in the same
    /// transaction; going public changes nothing already indexed (a private row stays private) and only the rows
    /// indexed after it. Returns how many rows turned private.
    @discardableResult
    public func record(_ visibility: RepoVisibility, of repo: String, at time: Date = Date()) throws -> Int {
        let key = RepoVisibility.key(repo)
        return try database.transaction {
            try database.run(
                "INSERT INTO repo_visibility (repo, visibility, checked_at) VALUES (?, ?, ?) "
                    + "ON CONFLICT (repo) DO UPDATE SET visibility = excluded.visibility, "
                    + "checked_at = excluded.checked_at",
                [.text(key), .text(visibility.rawValue), SQLiteValue(time)]
            )
            guard visibility == .private else { return 0 }
            try database.run(
                "UPDATE docs SET origin = 'private' WHERE origin = 'public' "
                    + "AND n IN (SELECT doc FROM doc_repos WHERE repo = ?)", [.text(key)]
            )
            return try database.scalar("SELECT changes()")?.int ?? 0
        }
    }

    /// Notes that `repo` could not be resolved. A repo with a known answer keeps it (a failed look-up says nothing
    /// new); the time only moves the next try.
    public func markUnresolved(_ repo: String, at time: Date = Date()) throws {
        let key = RepoVisibility.key(repo)
        try database.run(
            "INSERT INTO repo_visibility (repo, visibility, checked_at) VALUES (?, 'unknown', ?) "
                + "ON CONFLICT (repo) DO UPDATE SET checked_at = excluded.checked_at",
            [.text(key), SQLiteValue(time)]
        )
    }

    // MARK: Writing

    /// Indexes `documents`; one that is there already (same id) is replaced. A row's origin is the most restrictive of
    /// what the repos are now and what the row was: a private row never turns public by being written again.
    @discardableResult
    public func index(_ documents: [RecallDocument]) throws -> Int {
        try database.transaction { try indexLocked(documents) }
    }

    /// `index` inside a transaction the caller already holds (the cards write a row and its text together).
    @discardableResult
    func indexLocked(_ documents: [RecallDocument]) throws -> Int {
        let known = try visibility()
        do {
            for document in documents {
                let repos = Array(Set(document.repos.map(RepoVisibility.key))).sorted()
                var origin = RecallOrigin.of(repos: repos, visibility: known)
                let existing = try database.query(
                    "SELECT n, origin FROM docs WHERE id = ?", [.text(document.id)]
                ) { ($0[0].int64 ?? 0, $0[1].text ?? "private") }.first
                if let existing {
                    if existing.1 != RecallOrigin.public.rawValue { origin = .private }
                    try database.run(
                        "UPDATE docs SET kind = ?, session = ?, origin = ?, external = ?, at = ?, title = ?, body = ? "
                            + "WHERE n = ?",
                        [
                            .text(document.kind.rawValue), SQLiteValue(document.session), .text(origin.rawValue),
                            SQLiteValue(document.external), SQLiteValue(document.at), .text(document.title),
                            .text(document.body), .integer(existing.0),
                        ]
                    )
                    try database.run("DELETE FROM doc_repos WHERE doc = ?", [.integer(existing.0)])
                    try addRepos(repos, to: existing.0)
                } else {
                    try database.run(
                        "INSERT INTO docs (id, kind, session, org, origin, external, at, title, body) "
                            + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                        [
                            .text(document.id), .text(document.kind.rawValue), SQLiteValue(document.session),
                            .text(instance), .text(origin.rawValue), SQLiteValue(document.external),
                            SQLiteValue(document.at), .text(document.title), .text(document.body),
                        ]
                    )
                    let n = try database.scalar("SELECT last_insert_rowid()")?.int64 ?? 0
                    try addRepos(repos, to: n)
                }
            }
            return documents.count
        }
    }

    func addRepos(_ repos: [String], to doc: Int64) throws {
        for repo in repos {
            try database.run("INSERT INTO doc_repos (doc, repo) VALUES (?, ?)", [.integer(doc), .text(repo)])
        }
    }

    public func remove(ids: [String]) throws {
        try database.transaction {
            for id in ids {
                try database.run("DELETE FROM docs WHERE id = ?", [.text(id)])
            }
        }
    }

    // MARK: Reading

    /// The rows that match every word of `text`, best first, that `caller` may read: all of this org's rows for this
    /// org itself, and for any other org only the rows whose origin is public. The filter is part of the query, so a
    /// row `caller` may not read is never selected.
    public func search(_ text: String, as caller: String, limit: Int = 20) throws -> [RecallHit] {
        guard let match = Self.match(text), limit > 0 else { return [] }
        return try database.query(
            """
            SELECT d.id, d.kind, d.session, d.org, d.origin, d.external, d.at, d.title,
                   snippet(docs_fts, -1, '', '', '…', 14), bm25(docs_fts, 4.0, 1.0)
            FROM docs_fts JOIN docs d ON d.n = docs_fts.rowid
            WHERE docs_fts MATCH ? AND (d.org = ? OR d.origin = 'public')
            ORDER BY bm25(docs_fts, 4.0, 1.0), d.at DESC LIMIT ?
            """,
            [.text(match), .text(caller), .integer(Int64(limit))]
        ) { row in
            RecallHit(
                id: row[0].text ?? "", kind: RecallDocument.Kind(rawValue: row[1].text ?? "") ?? .ledgerVersion,
                session: row[2].text, org: row[3].text ?? instance,
                origin: RecallOrigin(rawValue: row[4].text ?? "") ?? .private, external: row[5].bool ?? false,
                at: row[6].date ?? .distantPast, title: row[7].text ?? "", snippet: row[8].text ?? "",
                score: row[9].double ?? 0
            )
        }
    }

    /// FTS5's syntax for "every word, each a prefix": each word quoted, so punctuation and operators in what was
    /// typed are only text. Nil when there is no word.
    static func match(_ text: String) -> String? {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map { $0.replacingOccurrences(of: "\"", with: "") }
            .filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.map { "\"\($0)\"*" }.joined(separator: " ")
    }

    public func count(origin: RecallOrigin? = nil) throws -> Int {
        if let origin {
            return try database.scalar("SELECT count(*) FROM docs WHERE origin = ?", [.text(origin.rawValue)])?.int ?? 0
        }
        return try database.scalar("SELECT count(*) FROM docs")?.int ?? 0
    }

    /// How many sessions this org's index knows of (the ledger's versions, counted once per session).
    public func sessionCount() throws -> Int {
        try database.scalar("SELECT count(DISTINCT session) FROM docs WHERE kind = 'ledger' AND session IS NOT NULL")?
            .int ?? 0
    }

    /// The origin of one row, for tests and the debug surface (the text stays in the database).
    public func origin(of id: String) throws -> RecallOrigin? {
        try database.scalar("SELECT origin FROM docs WHERE id = ?", [.text(id)])?.text.flatMap(RecallOrigin.init)
    }

    // MARK: Meta

    public func meta(_ key: String) throws -> String? {
        try database.scalar("SELECT value FROM meta WHERE key = ?", [.text(key)])?.text
    }

    public func setMeta(_ key: String, _ value: String) throws {
        try database.run(
            "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
            [.text(key), .text(value)]
        )
    }
}
