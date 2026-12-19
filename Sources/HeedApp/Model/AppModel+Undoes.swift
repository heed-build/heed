import Foundation
import HeedCore

/// "Undoes a decision" in the app: a session's changed paths are looked at when they change, and when they touch a
/// component with a settled decision of the session's org, the decider is asked whether the change undoes it. The
/// call-out in the right rail answers with glyphs and no default: restore (the agent is told), replace (the decision
/// gives way) and a menu (not related, open). Everything that decides is HeedCore's (`UndoesDecision`).
extension AppModel {
    // MARK: Looking

    /// Sessions whose changed paths changed are looked at, a few seconds after the last change.
    func noticeUndoes() {
        guard !isFixture, config.recall.undoes, config.llm.enabled, config.decisions.effective != .off else { return }
        for session in sessions where !session.isChat && session.state.state != .exited && session.host == nil {
            let paths = changedPaths(of: session)
            guard !paths.isEmpty, undoes.needsLook(session.id, paths: Set(paths)) else { continue }
            lookForUndoes(session, paths: paths)
        }
    }

    /// The files a session's worktrees differ from their base in.
    func changedPaths(of session: Session) -> [String] {
        var paths: Set<String> = []
        for worktree in worktrees where session.owns(worktree) {
            paths.formUnion(worktree.status?.paths ?? [])
        }
        return paths.sorted()
    }

    private func lookForUndoes(_ session: Session, paths: [String]) {
        undoes.begin(session.id, paths: Set(paths))
        let org = memoryInstance(forSession: session.id)
        let what = ledger.entries[session.id]?.what
        let decider = decider(caller: "recall.undoes", priority: .background)
        let library = recall
        Task { [weak self] in
            defer { self?.undoes.finish(session.id) }
            // A change in a hurry is looked at once it has settled.
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let index = try? await library.index(for: org) else { return }
            let perf = Perf.begin("undoes.look")
            let flag = await UndoesDecision.check(
                session: session.id, paths: paths, what: what, index: index, decider: decider
            )
            perf.end()
            guard let self else { return }
            if let flag { undoes.show(flag) } else { undoes.clear(session.id) }
        }
    }

    // MARK: Commands

    /// The call-out under the cursor's session, for the keys.
    private var undoesUnderCursor: UndoesFlag? {
        currentSession.flatMap { undoesCard(for: $0.id) }
    }

    /// The call-out a session's rail draws: the flag, unless you dismissed it and it has not changed since.
    func undoesCard(for session: String) -> UndoesFlag? {
        guard let flag = undoes.flag(for: session),
              !railDismissals.isDismissed(.undoes, session: session, fingerprint: flag.fingerprint)
        else { return nil }
        return flag
    }

    func performUndoes(_ command: CommandInvocation) {
        guard let flag = undoesUnderCursor, let session = sessions.first(where: { $0.id == flag.session }) else {
            return flash = "nothing here undoes a decision"
        }
        switch command.name {
        case "undoes.ok":
            railDismissals.dismiss(.undoes, session: flag.session, fingerprint: flag.fingerprint)
            flash = "OK: the change stands as it is, the decision is kept and the card is hidden"
        case "undoes.restore": restoreDecision(flag, in: session)
        case "undoes.replace": replaceDecision(flag, in: session)
        case "undoes.notrelated": answerUndoes(flag, .notRelated)
        case "undoes.open": openDecision(flag)
        case "undoes.dismiss":
            railDismissals.dismiss(.undoes, session: flag.session, fingerprint: flag.fingerprint)
            flash = "hidden for this session until it changes; the decision is kept"
        default: break
        }
    }

    /// Restore: the agent is told which decision the change undoes, with the decision and why, and puts it back or
    /// says why it should change.
    private func restoreDecision(_ flag: UndoesFlag, in session: Session) {
        guard let layout = layouts[session.id], let (_, paneID) = agentPane(in: layout) else {
            return flash = "\(session.title) has no agent pane to tell"
        }
        let agent = session.agent
        Task { @MainActor in
            let outcome = await self.sendToAgent(
                UndoesDecision.restorePrompt(flag), pane: paneID, state: session.state.state,
                lastTyped: self.lastTyped[session.id], typingGrace: 20
            )
            guard outcome.sent else { return self.flash = "not now: \(outcome.why ?? "not sent")" }
            self.flash = "told \(outcome.target(agent)) which decision to restore"
            self.answerUndoes(flag, .restored)
        }
    }

    /// Replace: changed on purpose. The old decision is marked replaced by this session's change.
    private func replaceDecision(_ flag: UndoesFlag, in session: Session) {
        let library = recall
        Task { @MainActor in
            guard let index = try? await library.index(for: flag.org),
                  await (try? index.supersede(card: flag.card, bySession: session.id, now: Clock.now)) == true
            else { return self.flash = "that decision was already replaced" }
            self.undoes.clear(session.id)
            self.flash = "the decision gives way to \(session.title)"
        }
    }

    /// Not related, or answered some other way: recorded, so it is not flagged again.
    private func answerUndoes(_ flag: UndoesFlag, _ state: UndoesState) {
        undoes.clear(flag.session)
        let library = recall
        Task {
            guard let index = try? await library.index(for: flag.org) else { return }
            try? await index.undoesAnswer(session: flag.session, card: flag.card, state, now: Clock.now)
        }
    }

    /// Open: the decision in full, in the call-out (there is no Recall view to open it in yet).
    private func openDecision(_ flag: UndoesFlag) { undoes.toggleOpen(flag.session) }
}
