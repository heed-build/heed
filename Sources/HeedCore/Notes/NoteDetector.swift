import Foundation

/// One repo's notes and what heed has noticed toward the next one. Saved by `NotesBook`.
public struct RepoNotes: Equatable, Sendable, Codable {
    public var repo: String
    public var notes: [Note] = []
    public var candidates: [NoteCandidate] = []

    public init(repo: String) { self.repo = repo }

    public var active: [Note] { notes.filter(\.isActive).sorted { $0.addedAt < $1.addedAt } }
}

/// Turns signals into notes: a pattern seen in enough different sessions becomes one. Pure; `NotesBook` keeps what it
/// returns.
public enum NoteDetector {
    /// Candidates kept per repo; the oldest unadded ones go first.
    public static let candidateLimit = 200
    /// Signals are matched when their words are this alike.
    public static let likeness = 0.6
    /// A prompt or comment of fewer meaningful words than this is too short to be a pattern.
    public static let minimumWords = 3

    /// Applies `signals` (any repos; only `repoNotes.repo`'s count) and returns the notes it added.
    @discardableResult
    public static func observe(
        _ signals: [NoteSignal], into repoNotes: inout RepoNotes, settings: NotesSettings, now: Date
    ) -> [Note] {
        var added: [Note] = []
        for signal in signals.sorted(by: { $0.at < $1.at }) {
            guard signal.author == .you, signal.repo == repoNotes.repo, !signal.session.isEmpty else { continue }
            let tokens = NoteWords.tokens(signal.subject)
            let answer = signal.kind == .answer ? NoteWords.normalised(signal.answer) : ""
            switch signal.kind {
            case .answer: guard !tokens.isEmpty, !answer.isEmpty else { continue }
            case .review, .prompt: guard tokens.count >= minimumWords else { continue }
            }
            let index = repoNotes.candidates.firstIndex {
                $0.kind == signal.kind && $0.answer == answer
                    && NoteWords.similarity($0.tokens, tokens) >= likeness
            }
            var candidate = index.map { repoNotes.candidates[$0] } ?? NoteCandidate(
                id: UUID().uuidString, kind: signal.kind, repo: signal.repo, tokens: tokens, answer: answer,
                sentence: "", sessions: [], firstAt: signal.at, lastAt: signal.at
            )
            if !candidate.sessions.contains(signal.session) { candidate.sessions.append(signal.session) }
            candidate.lastAt = max(candidate.lastAt, signal.at)
            candidate.sentence = sentence(for: signal)
            if let note = promote(&candidate, in: &repoNotes, settings: settings, now: now) { added.append(note) }
            if let index { repoNotes.candidates[index] = candidate } else { repoNotes.candidates.append(candidate) }
        }
        trim(&repoNotes)
        return added
    }

    /// Turns a candidate into a note when it is time (or when you ask: `force`).
    static func promote(
        _ candidate: inout NoteCandidate, in repoNotes: inout RepoNotes, settings: NotesSettings, now: Date,
        force: Bool = false
    ) -> Note? {
        guard candidate.noteID == nil, !candidate.declined else { return nil }
        guard force || (settings.autoAdd && candidate.sessions.count >= settings.afterSessions) else { return nil }
        let note = Note(
            text: candidate.sentence, repos: [candidate.repo], origin: .heed, addedAt: now,
            sessions: candidate.sessions, why: why(candidate)
        )
        candidate.noteID = note.id
        repoNotes.notes.append(note)
        return note
    }

    static func sentence(for signal: NoteSignal) -> String {
        switch signal.kind {
        case .answer:
            "When asked “\(NoteWords.line(signal.subject, limit: 120))”, the answer here is “"
                + NoteWords.line(signal.answer, limit: 80) + "”."
        case .review, .prompt: NoteWords.line(signal.subject)
        }
    }

    static func why(_ candidate: NoteCandidate) -> String {
        let count = candidate.sessions.count
        return switch candidate.kind {
        case .answer: "You gave this answer in \(count) sessions."
        case .review: "You made this point in reviews in \(count) sessions."
        case .prompt: "You typed this in \(count) sessions."
        }
    }

    private static func trim(_ repoNotes: inout RepoNotes) {
        guard repoNotes.candidates.count > candidateLimit else { return }
        // Added and declined ones stay (they are what stops a repeat); the oldest others go.
        var excess = repoNotes.candidates.count - candidateLimit
        let order = repoNotes.candidates.enumerated().filter { $0.element.noteID == nil && !$0.element.declined }
            .sorted { $0.element.lastAt < $1.element.lastAt }
        var drop: Set<Int> = []
        for entry in order where excess > 0 {
            drop.insert(entry.offset)
            excess -= 1
        }
        repoNotes.candidates = repoNotes.candidates.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
    }
}
