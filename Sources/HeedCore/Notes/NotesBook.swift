import Foundation

/// The per-repo notes store: one JSON file per repo under `~/Library/Application Support/Heed/notes/<org>/<name>.json`.
/// Nothing here goes into a repo. Every change goes through this actor, which writes the file before it returns.
public actor NotesBook {
    private let root: URL
    private var cache: [String: RepoNotes] = [:]
    private let clock: @Sendable () -> Date

    public static func defaultRoot() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed/notes")
    }

    public init(root: URL = NotesBook.defaultRoot(), clock: @escaping @Sendable () -> Date = { Date() }) {
        self.root = root
        self.clock = clock
    }

    // MARK: Reading

    public func notes(of repo: String) -> RepoNotes { load(repo) }

    /// What agents in `repo` read: its notes that are on, for `audience`.
    public func active(in repo: String, audience: Note.Audience? = nil) -> [Note] {
        load(repo).active.filter { $0.isOn && (audience == nil || $0.audience == audience) }
    }

    // MARK: Changing

    /// Applies what you did. Returns the notes heed added because of it, for the "added for you" card.
    @discardableResult
    public func observe(_ signals: [NoteSignal], settings: NotesSettings) throws -> [Note] {
        var added: [Note] = []
        for repo in Set(signals.filter { $0.author == .you }.map(\.repo)).sorted() {
            var repoNotes = load(repo)
            added += NoteDetector.observe(signals, into: &repoNotes, settings: settings, now: clock())
            try save(repoNotes)
        }
        return added
    }

    /// Adds a note you wrote.
    @discardableResult
    public func add(text: String, repos: [String], audience: Note.Audience = .everyAgent) throws -> Note? {
        let line = NoteWords.line(text, limit: 500)
        guard !line.isEmpty, !repos.isEmpty else { return nil }
        let note = Note(text: line, repos: repos, audience: audience, origin: .you, addedAt: clock())
        for repo in repos {
            var repoNotes = load(repo)
            repoNotes.notes.append(note)
            try save(repoNotes)
        }
        return note
    }

    /// Adds a noticed pattern as a note now, instead of waiting for the count (or with auto-add off).
    @discardableResult
    public func addNoticed(_ candidateID: String, in repo: String) throws -> Note? {
        var repoNotes = load(repo)
        guard let index = repoNotes.candidates.firstIndex(where: { $0.id == candidateID }) else { return nil }
        var candidate = repoNotes.candidates[index]
        candidate.declined = false
        let note = NoteDetector.promote(
            &candidate, in: &repoNotes, settings: NotesSettings(), now: clock(), force: true
        )
        repoNotes.candidates[index] = candidate
        try save(repoNotes)
        return note
    }

    /// Changes a note's sentence, repos and audience. A note in several repos is kept in each one's file.
    @discardableResult
    public func edit(
        _ id: String, in repo: String, text: String? = nil, repos: [String]? = nil, audience: Note.Audience? = nil
    ) throws -> Note? {
        guard var note = load(repo).notes.first(where: { $0.id == id }), note.isActive else { return nil }
        if let text {
            let line = NoteWords.line(text, limit: 500)
            guard !line.isEmpty else { return nil }
            note.text = line
        }
        if let audience { note.audience = audience }
        let before = Set(note.repos)
        if let repos, !repos.isEmpty { note.repos = repos }
        for slug in before.union(note.repos) {
            var repoNotes = load(slug)
            repoNotes.notes.removeAll { $0.id == id }
            if note.repos.contains(slug) { repoNotes.notes.append(note) }
            try save(repoNotes)
        }
        return note
    }

    /// Switches a note on or off. Off, it stays on the page and no agent reads it.
    @discardableResult
    public func setOn(_ id: String, in repo: String, _ on: Bool) throws -> Note? {
        guard var note = load(repo).notes.first(where: { $0.id == id }), note.isActive else { return nil }
        note.pausedAt = on ? nil : clock()
        for slug in Set(note.repos + [repo]) {
            var repoNotes = load(slug)
            for index in repoNotes.notes.indices where repoNotes.notes[index].id == id {
                repoNotes.notes[index] = note
            }
            try save(repoNotes)
        }
        return note
    }

    /// Removes a note (Undo). The pattern it came from is not added again.
    public func remove(_ id: String, in repo: String) throws {
        let now = clock()
        guard let note = load(repo).notes.first(where: { $0.id == id }) else { return }
        for slug in Set(note.repos + [repo]) {
            var repoNotes = load(slug)
            for index in repoNotes.notes.indices where repoNotes.notes[index].id == id {
                repoNotes.notes[index].removedAt = now
            }
            for index in repoNotes.candidates.indices where repoNotes.candidates[index].noteID == id {
                repoNotes.candidates[index].declined = true
            }
            try save(repoNotes)
        }
    }

    // MARK: Files

    func file(for repo: String) -> URL {
        let parts = repo.split(separator: "/").map { part in
            String(part).map { $0.isLetter || $0.isNumber || "-_.".contains($0) ? $0 : "_" }
                .map(String.init).joined()
        }
        return parts.reduce(root) { $0.appendingPathComponent($1) }.appendingPathExtension("json")
    }

    private func load(_ repo: String) -> RepoNotes {
        if let cached = cache[repo] { return cached }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let loaded = (try? Data(contentsOf: file(for: repo))).flatMap { try? decoder.decode(RepoNotes.self, from: $0) }
        let value = loaded ?? RepoNotes(repo: repo)
        cache[repo] = value
        return value
    }

    private func save(_ repoNotes: RepoNotes) throws {
        let url = file(for: repoNotes.repo)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(repoNotes).write(to: url, options: .atomic)
        cache[repoNotes.repo] = repoNotes
    }
}
