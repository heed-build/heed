import Foundation
import HeedCore

/// History's ledger: when an entry is written (`[summary] when`), what it is written from (git where the work lives,
/// its PRs, heed's timeline, the agent's last message), and the model call through `summarizer`. Fixtures never write.
extension AppModel {
    /// At launch: what the event log keeps, and an hourly look for idle sessions.
    func startLedger(log: EventLog?) {
        // History and the Mindmap narrow by `component:`, from what each entry says its work affects.
        ledger.onChange = { [weak self] in
            guard let self else { return }
            let components = ledger.components
            historyBrowser.setComponents(components)
            if mindmap.entryComponents != components { mindmap.entryComponents = components }
        }
        ledger.onVersions = { [weak self] versions in self?.recallIngest(versions: versions) }
        ledger.attach(log: log)
        ledger.onChange?()
        guard !isFixture else { return }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                guard let self else { return }
                let due = Ledger.idle(
                    sessions: sessions, entries: ledger.entries, settings: config.ledger, now: Date()
                )
                for id in due {
                    await writeLedger(id, trigger: .idle)
                }
            }
        }
    }

    /// After a commit: the summaries the change asks for (a PR opened or merged, a chat closed).
    func noticeLedger(before: Domain, after: Domain) {
        // With model calls off an entry still gets its facts, and the agent's sign-off when it gave one.
        guard !isFixture else { return }
        for (id, trigger) in Ledger.triggers(before: before, after: after, settings: config.ledger) {
            Task { await writeLedger(id, trigger: trigger) }
        }
    }

    /// The sessions working in these worktrees, open or closed.
    func ledgerSessions(of worktrees: [Worktree]) -> [String] {
        let all = sessions + history.map(\.session)
        return Array(Set(worktrees.flatMap { worktree in
            all.filter { $0.owns(worktree) }.map(\.id)
        })).sorted()
    }

    /// Removes after the summaries of the work in these worktrees were written, or `Ledger.removalWait` passed.
    func summarizingFirst(_ worktrees: [Worktree], remove: @escaping @MainActor @Sendable () async -> Void) async {
        let ids = ledgerSessions(of: worktrees)
        guard !isFixture, config.ledger.writes(on: .worktreeRemoved), !ids.isEmpty else {
            await remove()
            return
        }
        await Ledger.summarizeThenRemove {
            for id in ids {
                await self.writeLedger(id, trigger: .worktreeRemoved)
            }
        } remove: {
            await remove()
        }
    }

    /// `ledger.summarize`: the entry under the cursor (in the ledger), else the session in front.
    func summarizeLedgerNow() {
        guard !isFixture else {
            say("fixture: no IO")
            return
        }
        let id = view == .ledger ? ledger.selected?.id : (view == .history ? selectedHistory?.id : currentSession?.id)
        guard let id else {
            say("no session to summarize")
            return
        }
        say(config.llm.enabled ? "writing the summary…" : "model calls are off ([llm] enabled): the facts only")
        Task {
            await writeLedger(id, trigger: .onDemand)
            say(ledger.entries[id]?.failure.map { "summary failed: \($0)" } ?? "summary written")
        }
    }

    /// `ledger.edit [text]`: with text, the entry's summary becomes it; without, the command line opens with the
    /// summary typed, to change.
    func editLedger(_ words: [String]) {
        guard let entry = ledger.selected else {
            say("no ledger entry here")
            return
        }
        guard !words.isEmpty else {
            openCommandLine("ledger.edit " + (entry.what ?? entry.summary ?? ""))
            return
        }
        var edited = entry
        let text = words.joined(separator: " ")
        if edited.isStructured {
            // Your words are the what; the how stays, and the summary keeps mirroring both.
            edited.what = text
            edited.summary = [text, edited.how].compactMap(\.self).joined(separator: " ")
        } else {
            edited.summary = text
        }
        edited.source = .edited
        if let session = sessions.first(where: { $0.id == entry.id }) {
            titleFromWhat(&edited, previous: entry, session: session)
        }
        edited.summarizedAt = Clock.now
        ledger.upsert(edited, persist: !isFixture)
        say("summary edited")
    }

    /// Writes a session's entry: the facts, git's view of the work where it lives, its agent's working time, then
    /// what the model says. One at a time per session.
    func writeLedger(_ id: String, trigger: LedgerTrigger) async {
        guard !ledger.writing.contains(id) else { return }
        let closed = history.first { $0.id == id }
        guard let session = sessions.first(where: { $0.id == id }) ?? closed?.session else { return }
        ledger.setWriting(id, true)
        defer { ledger.setWriting(id, false) }
        let settings = config.ledger
        var entry = Ledger.facts(session: session, closed: closed, pulls: github, previous: ledger.entries[id])
        let git = await ledgerGit(session)
        if settings.include.contains(.files), let git {
            entry.diff = git.diff ?? entry.diff
            entry.files = git.files.isEmpty ? entry.files : git.files
        }
        if let log = ledger.log,
           let states = try? await log.events(session: id, kinds: [.state], limit: 5000), !states.isEmpty
        {
            let worked = Timeline.agentTime(states, now: closed?.closedAt ?? Date())
            entry.agentTime = worked.time
            entry.agentTimeEstimated = worked.estimated
        }
        // What happened since the last write, and whether it changes what, why or affects (`SummaryGate`).
        let previous = ledger.entries[id]
        let basis = await ledgerBasis(session, git: git)
        let events = SummaryGate.adding(
            trigger: trigger, pulls: session.trackedPRs.map(\.description),
            to: SummaryGate.events(since: previous?.basis, now: basis, idle: trigger == .idle)
        )
        let fresh = max(0, basis.commits - (previous?.basis?.commits ?? basis.commits))
        let newCommits = (git?.log ?? "").split(separator: "\n").prefix(fresh).map(String.init)
        // The agent's own sign-off is the what even with model calls off; the model writes only what is left.
        let signedOff = SignOff.extract(session.lastMessage)
        let include = config.llm.enabled ? settings.include : settings.include.intersection([.files])
        let asksModel = signedOff != nil || (config.llm.enabled && !include.isDisjoint(with: [
            .summary,
            .decisions,
            .followUps,
        ]))
        var refreshed = false
        var written: Ledger.Written?
        if asksModel {
            let verdict = await SummaryGate.verdict(
                previous: previous, events: events, newCommits: newCommits, onDemand: trigger == .onDemand,
                decider: decider(caller: "summary.gate")
            )
            if verdict == .refresh {
                // Nothing that changes what, why or affects: the quiet stamp moves, no version is written.
                entry.summarizedAt = Date()
                entry.basis = basis
                refreshed = true
            } else {
                let pulls = session.trackedPRs.compactMap { pullDetails[$0.description] }
                // The decisions on record for what it touches ride in this call: no second call for the cards.
                let known = await knownDecisions(for: session, previous: previous, candidates: git?.candidates ?? [])
                let context = await Ledger.Context(
                    reason: Ledger.reason(session: session, goal: goalReason(session)),
                    candidates: git?.candidates ?? [],
                    vocabulary: Components.vocabulary(
                        entries: Array(ledger.entries.values), repo: session.repos.first?.slug
                    ),
                    basis: basis, prompts: settings.prompts, decisions: known
                )
                let result = await Ledger.written(
                    entry, inputs: Ledger.inputs(session: session, git: git?.text, pulls: pulls),
                    include: include, trigger: trigger, summarizer: summarizer,
                    instructions: summaryInstructions(for: session.repos.first), context: context,
                    signedOff: signedOff, now: Date()
                )
                entry = result.entry
                written = result
                titleFromWhat(&entry, previous: previous, session: session)
            }
        } else {
            entry.basis = basis
        }
        ledger.upsert(entry)
        guard !refreshed else { return }
        learnFromLedger(entry)
        rememberSummary(entry, session: session, written: written)
        await placeInMindmap(entry, session: session)
        // Files touched are the best evidence of which goal the work is on.
        findGoal(id, trigger: .ledger)
    }

    /// The session's title becomes a short form of the new version's `what` (`SessionNaming.title(forWhat:)`): never
    /// one you gave it, only when the `what` moved, and at once when the title is a link. The entry keeps the title,
    /// so the version does too.
    private func titleFromWhat(_ entry: inout LedgerEntry, previous: LedgerEntry?, session: Session) {
        guard entry.failure == nil, let current = sessions.first(where: { $0.id == session.id }),
              let title = SessionNaming.title(forWhat: entry.what, previousWhat: previous?.what, session: current)
        else { return }
        var renamed = current
        SessionNaming.apply(title: title, to: &renamed)
        commit(.sessionUpserted(renamed))
        entry.title = renamed.title
        renameMindmapWork(renamed)
    }

    /// Where the work stands: commits, PR states, the asks you answered (`SummaryBasis`).
    private func ledgerBasis(_ session: Session, git: LedgerGit?) async -> SummaryBasis {
        var asks = 0
        if let log = ledger.log,
           let answered = try? await log.events(session: session.id, kinds: [.questionAnswered], limit: 5000)
        {
            asks = answered.count
        }
        return SummaryBasis.of(
            git: git?.log, pulls: session.trackedPRs.map { ($0, github.pull($0)) }, asks: asks
        )
    }

    /// The goal's title and what it is done when, read off the main actor; nil when the session is on no goal.
    private func goalReason(_ session: Session) async -> String? {
        guard let goal = goals.bySession[session.id] else { return nil }
        let file = goals.files.doc(goal.id)
        let text = await Task.detached { try? String(contentsOf: file, encoding: .utf8) }.value
        let criteria = text.map { GoalDoc.parse($0).doneWhen.map(\.text) } ?? []
        return ([goal.title] + (criteria.isEmpty ? [] : ["Done when: " + criteria.joined(separator: "; ")]))
            .joined(separator: ". ")
    }

    /// Git's view of the session's work in its first repo: its worktree when it is still there, else its branch,
    /// else what was saved when it was removed. Nil for a chat or when git cannot tell.
    private func ledgerGit(_ session: Session) async -> LedgerGit? {
        guard !session.isChat, let repo = session.repos.first,
              let record = repos.first(where: { $0.id == StartContext.id(repo, session.location) })
        else { return nil }
        let base = record.defaultBranch ?? "main"
        if let worktree = worktrees.first(where: { session.owns($0) && $0.repo == repo }) {
            return await LedgerGit.read(path: worktree.path, tip: "HEAD", base: base, on: record.location)
        }
        if let branch = await LedgerGit.read(path: record.path, tip: session.branch, base: base, on: record.location) {
            return branch
        }
        return await LedgerGit.read(
            path: record.path, tip: "heed/archive/\(session.branch)", base: base, on: record.location
        )
    }
}
