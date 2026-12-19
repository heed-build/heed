import AppKit
import Foundation
import HeedCore

/// "How we work here" in the app: the repo's tab, what feeds the detector (only your own answers, reviews and
/// prompts), the delivery to each worktree, what other agents are told at launch, and the edit sheet's keys. The
/// notes, the detector and the delivery are HeedCore's (`NotesBook`, `NoteDetector`, `NotesDelivery`); this wires them.
extension AppModel {
    // MARK: The tab

    /// The repo the tab is on: the repo Browse is scoped to.
    var notesRepo: Repo? {
        if case let .repo(repo)? = browse.scope { return repo }
        return nil
    }

    /// What the tab shows for its repo, from the notes as last read.
    var notesPage: NotesPage? {
        guard let repo = notesRepo, let notes = howWeWork.notes(of: repo.slug) else { return nil }
        return NotesPage.make(notes, settings: config.notes, importsAgents: howWeWork.importsAgents[repo.slug] ?? false)
    }

    /// The tab is open: read the repo's notes (and whether its delivery starts with `@AGENTS.md`).
    func refreshNotes(_ slug: String? = nil) {
        let slug = slug ?? notesRepo?.slug
        guard let slug else { return }
        if isFixture { return }
        let path = repos.first { $0.repo.slug == slug && $0.location.isLocal }?.path
        Task {
            let found = await howWeWork.book.notes(of: slug)
            let imports = await Task.detached(priority: .utility) { Self.startsWithAgents(path) }.value
            howWeWork.keep(found, importsAgents: imports)
            let count = (notesPage?.count ?? 0)
            if howWeWork.cursor >= count { howWeWork.cursor = max(0, count - 1) }
        }
    }

    /// Whether a worktree of this repo gets `@AGENTS.md` first: the repo has one and no CLAUDE.md.
    private nonisolated static func startsWithAgents(_ path: String?) -> Bool {
        guard let path else { return false }
        let manager = FileManager.default
        return manager.fileExists(atPath: path + "/AGENTS.md") && !manager.fileExists(atPath: path + "/CLAUDE.md")
    }

    /// The tab is the third of a repo's header (⇥, `:notes`).
    func showNotes(of repo: Repo?) {
        if let repo { browse.go(to: .repo(repo)) }
        view = .notes
        howWeWork.cursor = 0
        refreshNotes()
    }

    /// `notes.open` (zn in Sessions): the repo of the session under the cursor, on its notes.
    func openNotes() {
        let repo = (view == .sessions ? currentSession?.repos.first : notesRepo) ?? notesRepo
        guard let repo else { return flash = "Browse is on no repo yet" }
        showNotes(of: repo)
    }

    func moveNotesCursor(_ index: Int) {
        let count = notesPage?.count ?? 0
        guard count > 0 else { return }
        howWeWork.cursor = min(max(index, 0), count - 1)
    }

    // MARK: Signals: only your own actions

    /// A hook reported something you did in a session's agent: what you typed, or what you answered. What heed typed
    /// itself is never yours.
    func noteOwnerHook(_ kind: HookMessage.Kind, session: Session) {
        switch kind {
        case .prompt, .answered: break
        default: return
        }
        guard !isFixture, let slug = session.repos.first?.slug else { return }
        switch kind {
        case let .prompt(text):
            guard !howWeWork.isHeeds(text, session: session.id), !text.contains("<external") else { return }
            observeNotes([.prompted(text, repo: slug, session: session.id, at: Clock.now)])
        case let .answered(question, answer):
            observeNotes([.answered(question, with: answer, repo: slug, session: session.id, at: Clock.now)])
        default: break
        }
    }

    /// The reviews you wrote on a pull request, once its thread is read (`NoteSources.reviews`).
    func noteReviews(in conversation: ThreadConversation) {
        guard !isFixture else { return }
        let signals = NoteSources.reviews(in: conversation, viewer: github.viewer)
        if !signals.isEmpty { observeNotes(signals) }
    }

    private func observeNotes(_ signals: [NoteSignal]) {
        let perf = Perf.begin("notes.observe")
        let settings = config.notes
        Task {
            defer { perf.end() }
            guard let added = try? await howWeWork.book.observe(signals, settings: settings) else { return }
            let slugs = Set(signals.map(\.repo))
            for slug in slugs {
                await howWeWork.keep(howWeWork.book.notes(of: slug))
            }
            guard !added.isEmpty else { return }
            for slug in slugs {
                howWeWork.announce(added.filter { $0.repos.contains(slug) }, in: slug)
            }
            notesChanged(Set(added.flatMap(\.repos)))
        }
    }

    // MARK: Delivery

    /// The notes changed in these repos: every worktree of a session in them gets the file again, and other agents are
    /// told the new notes when a session starts.
    func notesChanged(_ slugs: Set<String>) {
        refreshNotes()
        deliverHowWeWork(to: slugs)
        refreshNoteBriefs()
    }

    /// Writes the notes into each local worktree of the sessions in these repos. Nothing is committed
    /// (`NotesDelivery`).
    private func deliverHowWeWork(to slugs: Set<String>) {
        guard !isFixture else { return }
        let targets = sessions.filter { $0.host == nil && $0.state.state != .exited }.flatMap { session in
            NotesTargets.pairs(repos: session.repos.map(\.slug), paths: session.worktreePaths)
                .filter { !Set($0.repos).isDisjoint(with: slugs) }
        }
        guard !targets.isEmpty else { return }
        let book = howWeWork.book
        Task {
            for target in targets {
                await Self.deliver(book, repos: target.repos, to: target.path)
            }
        }
    }

    /// The notes for these repos (one note read in two is written once), in one worktree.
    nonisolated static func deliver(_ book: NotesBook, repos: [String], to path: String) async {
        var seen: Set<String> = []
        var notes: [Note] = []
        for slug in repos {
            for note in await book.active(in: slug) where seen.insert(note.id).inserted {
                notes.append(note)
            }
        }
        await NotesDelivery.deliver(notes, toWorktree: path)
    }

    /// Before a new session's agent starts: its worktrees get the file, so Claude reads it from its first turn.
    func deliverHowWeWork(forNew changes: [DomainChange], plan: StartWorkPlan) async {
        guard !isFixture, plan.location.isLocal, plan.chat == nil else { return }
        for case let .sessionUpserted(session) in changes {
            for target in NotesTargets.pairs(repos: session.repos.map(\.slug), paths: session.worktreePaths) {
                await Self.deliver(howWeWork.book, repos: target.repos, to: target.path)
            }
        }
    }

    /// The first message a promoted session's agent gets is heed's.
    func rememberHeedTyped(_: String, forNew changes: [DomainChange]) {
        for case let .sessionUpserted(session) in changes {
            howWeWork.skipNextPrompt(session: session.id)
        }
    }

    /// What other agents are told at launch, by repo: kept in the work settings every launch reads.
    func refreshNoteBriefs() {
        guard !isFixture else { return }
        let slugs = Set(repos.map(\.repo.slug))
        let book = howWeWork.book
        Task {
            let perf = Perf.begin("howWeWork.briefs")
            defer { perf.end() }
            var briefs: [String: String] = [:]
            for slug in slugs.sorted() {
                if let text = await NotesBrief.text(for: book.active(in: slug), agent: "codex") { briefs[slug] = text }
            }
            howWeWork.briefs = briefs
            setNoteBriefs(briefs)
        }
    }

    // MARK: Commands

    func performNotes(_ command: CommandInvocation) {
        let name = command.name
        if name.hasPrefix("notes.sheet.") { return performNoteSheet(command) }
        if name.hasPrefix("notes.card.") { return performNoteCard(command) }
        guard !isFixture || ["notes.open", "notes.add", "notes.edit"].contains(name)
        else { return flash = "fixture: no IO" }
        switch name {
        case "notes.open": openNotes()
        case "notes.add": openNoteSheet(nil)
        case "notes.edit": editUnderCursor()
        case "notes.toggle": toggleUnderCursor()
        case "notes.addnow": addNoticedUnderCursor()
        case "notes.remove": removeUnderCursor()
        case "notes.more": setAfterSessions(config.notes.afterSessions + 1)
        case "notes.fewer": setAfterSessions(config.notes.afterSessions - 1)
        case "notes.auto": setConfig(["notes", "auto_add"], .bool(!config.notes.autoAdd))
        default: break
        }
    }

    private var noteUnderCursor: (note: NotesPage.Row, repo: String)? {
        guard let page = notesPage, page.rows.indices.contains(howWeWork.cursor) else { return nil }
        return (page.rows[howWeWork.cursor], page.repo)
    }

    private var noticedUnderCursor: (noticed: NotesPage.Noticed, repo: String)? {
        guard let page = notesPage else { return nil }
        let index = howWeWork.cursor - page.rows.count
        return page.noticed.indices.contains(index) ? (page.noticed[index], page.repo) : nil
    }

    private func editUnderCursor() {
        if let (row, repo) = noteUnderCursor { return openNoteSheet(row.id, in: repo) }
        if noticedUnderCursor != nil { addNoticedUnderCursor() }
    }

    private func toggleUnderCursor() {
        guard let (row, repo) = noteUnderCursor else { return }
        Task {
            try? await howWeWork.book.setOn(row.id, in: repo, !row.isOn)
            await howWeWork.keep(howWeWork.book.notes(of: repo))
            notesChanged([repo])
        }
    }

    private func addNoticedUnderCursor() {
        guard let (noticed, repo) = noticedUnderCursor else { return }
        Task {
            let note = try? await howWeWork.book.addNoticed(noticed.id, in: repo)
            await howWeWork.keep(howWeWork.book.notes(of: repo))
            if note != nil { flash = "added to how we work in \(repo)" }
            notesChanged([repo])
        }
    }

    private func removeUnderCursor() {
        guard let (row, repo) = noteUnderCursor else { return }
        removeNote(row.id, in: repo, text: row.text)
    }

    /// Removing asks first: the note goes from every agent's reading, and its pattern is not added again.
    func removeNote(_ id: String, in repo: String, text: String) {
        ask(Confirmation(
            title: "Remove this note?",
            lines: ["“\(text)” leaves how we work in \(repo), and agents stop reading it."],
            kept: ["Heed does not add the same pattern again."], accept: "Remove"
        ) { [weak self] in self?.dropNote(id, in: repo) })
    }

    private func dropNote(_ id: String, in repo: String) {
        Task {
            try? await howWeWork.book.remove(id, in: repo)
            await howWeWork.keep(howWeWork.book.notes(of: repo))
            howWeWork.dismiss(id)
            notesChanged([repo])
        }
    }

    private func setAfterSessions(_ value: Int) {
        let range = NotesSettings.sessionRange
        setConfig(["notes", "after_sessions"], .integer(min(max(value, range.lowerBound), range.upperBound)))
    }

    // MARK: The rail's card

    /// The note the session's rail card shows: the newest one added lately, unless you dismissed that card for this
    /// session and it has not changed since.
    func notesCard(for session: Session) -> NotesModel.Added? {
        howWeWork.card(for: session.repos.map(\.slug), now: Clock.now) {
            railDismissals.isDismissed(.noteAdded, session: session.id, fingerprint: $0.fingerprint)
        }
    }

    /// OK: the note stays as it is (on, read by agents), the card is accepted and hidden. Nothing is sent to anyone.
    private func okNoteCard(_ card: NotesModel.Added, in session: Session) {
        railDismissals.dismiss(.noteAdded, session: session.id, fingerprint: card.fingerprint)
        flash = "OK: the note stays on and the card is hidden"
    }

    /// Hides the card for this session until it changes. The note stays on and is still read: only the card goes.
    private func dismissNoteCard(_ card: NotesModel.Added, in session: Session) {
        railDismissals.dismiss(.noteAdded, session: session.id, fingerprint: card.fingerprint)
        flash = "card hidden for this session; the note stays on"
    }

    private func performNoteCard(_ command: CommandInvocation) {
        guard let session = currentSession, let card = notesCard(for: session) else {
            return flash = "nothing was added for you"
        }
        switch command.name {
        case "notes.card.edit": openNoteSheet(card.id, in: card.repo)
        case "notes.card.undo":
            howWeWork.dismiss(card.id)
            guard !isFixture else { return flash = "fixture: no IO" }
            dropNote(card.id, in: card.repo)
            flash = "removed from how we work in \(card.repo)"
        case "notes.card.dismiss": dismissNoteCard(card, in: session)
        case "notes.card.ok": okNoteCard(card, in: session)
        default: break
        }
    }

    // MARK: The edit sheet

    /// A new note (`id` nil), or the note `id` of `repo`. Starts in INSERT: the sentence is what you came for.
    func openNoteSheet(_ id: String?, in repo: String? = nil) {
        guard let slug = repo ?? notesRepo?.slug else { return flash = "Browse is on no repo yet" }
        let org = slug.split(separator: "/").first.map(String.init) ?? ""
        let others = repos.filter { $0.location.isLocal && $0.repo.org == org && $0.repo.slug != slug }
            .map(\.repo.slug).sorted().prefix(9)
        var sheet = NotesModel.Sheet(
            noteID: id, repo: slug, box: EditableText(""), repos: [slug], audience: .everyAgent,
            others: Array(others)
        )
        if let id, let note = howWeWork.notes(of: slug)?.notes.first(where: { $0.id == id }) {
            sheet.box = EditableText(note.text)
            sheet.repos = note.repos
            sheet.audience = note.audience
            sheet.origin = NotesPage.origin(note)
            sheet.others = Array(Set(sheet.others + note.repos).subtracting([slug]).sorted().prefix(9))
        }
        howWeWork.sheet = sheet
        updateScope()
    }

    /// A key while the sheet is open: typing goes to the sentence; otherwise the sheet's own keymap (`notesedit`) says
    /// what the key does, and every other key does nothing, as in any dialog.
    func answerNoteSheet(_ stroke: KeyStroke) {
        guard var sheet = howWeWork.sheet else { return }
        if sheet.typing {
            if stroke == .escape {
                sheet.typing = false
            } else if stroke == KeyStroke("CR") {
                howWeWork.sheet = sheet
                return finishNoteSheet()
            } else if stroke == KeyStroke("v", .command), let text = NSPasteboard.general.string(forType: .string) {
                sheet.box.paste(text)
            } else {
                _ = sheet.box.handle(stroke)
            }
            howWeWork.sheet = sheet
            return
        }
        if case let .command(name) = engine.scopedKeymaps["notesedit"]?.lookup([stroke]) ?? .none {
            performNotes(CommandInvocation(parsing: name))
        }
    }

    private func performNoteSheet(_ command: CommandInvocation) {
        guard var sheet = howWeWork.sheet else { return }
        switch command.name {
        case "notes.sheet.done": return finishNoteSheet()
        case "notes.sheet.edit": sheet.typing = true
        case "notes.sheet.every": sheet.audience = .everyAgent
        case "notes.sheet.claude": sheet.audience = .claudeOnly
        case "notes.sheet.repos": sheet.expanded.toggle()
        case "notes.sheet.repo":
            if let index = command.arguments.first.flatMap(Int.init), sheet.others.indices.contains(index - 1) {
                let slug = sheet.others[index - 1]
                if let at = sheet.repos.firstIndex(of: slug) {
                    if sheet.repos.count > 1 { sheet.repos.remove(at: at) }
                } else {
                    sheet.repos.append(slug)
                }
            }
        case "notes.sheet.remove":
            guard let id = sheet.noteID else { return howWeWork.sheet = nil }
            let text = sheet.box.text, repo = sheet.repo
            howWeWork.sheet = nil
            updateScope()
            return removeNote(id, in: repo, text: text)
        default: break
        }
        howWeWork.sheet = sheet
    }

    /// Done: a new note is added, a changed one is saved; an empty sentence adds nothing.
    private func finishNoteSheet() {
        guard let sheet = howWeWork.sheet else { return }
        howWeWork.sheet = nil
        updateScope()
        guard !isFixture else { return flash = "fixture: no IO" }
        let text = sheet.box.text
        Task {
            var touched = Set(sheet.repos + [sheet.repo])
            if let id = sheet.noteID {
                let before = howWeWork.notes(of: sheet.repo)?.notes.first { $0.id == id }
                touched.formUnion(before?.repos ?? [])
                _ = try? await howWeWork.book.edit(
                    id, in: sheet.repo, text: text, repos: sheet.repos, audience: sheet.audience
                )
            } else {
                _ = try? await howWeWork.book.add(text: text, repos: sheet.repos, audience: sheet.audience)
            }
            for slug in touched {
                await howWeWork.keep(howWeWork.book.notes(of: slug))
            }
            notesChanged(touched)
        }
    }
}
