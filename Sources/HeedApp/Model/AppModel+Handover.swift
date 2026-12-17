import AppKit
import Foundation
import HeedCore

/// Handing a session's work to a different agent in a new session (`session.handover`, `Handover`): the picker, the
/// brief's preview and copy, the offer over a session that ran out of its limit, and the start itself.
extension AppModel {
    /// The sheet that shows a brief as it would be sent.
    struct HandoverPreview {
        var sessionID: String
        var agent: String
        var text: String
        var scroll = 0
    }

    // MARK: Dialogs

    var handoverForm: HandoverForm? {
        get { if case let .handover(value) = dialogs[.handover] { value } else { nil } }
        set { setDialog(.handover, newValue.map(Modal.handover)) }
    }

    var handoverPreview: HandoverPreview? {
        get { if case let .handoverPreview(value) = dialogs[.handoverPreview] { value } else { nil } }
        set { setDialog(.handoverPreview, newValue.map(Modal.handoverPreview)) }
    }

    // MARK: Choices and the offer

    /// The agents the session can be handed to, with why some cannot start (`HandoverChoices`).
    func handoverChoices(for session: Session) -> [HandoverChoice] {
        HandoverChoices.choices(
            current: session.agent, agents: settings.agents, statuses: llmStatuses,
            limited: LLMRunner.limits(of: sessions)
        )
    }

    /// The strip over the session whose agent ran out of its limit, or nil: not one, the setting is off, you dismissed
    /// it
    /// or the tutor's scripted sessions are on.
    func handoverOffer(for session: Session) -> HandoverOffer? {
        guard tutor == nil, !isFixture || session.state.state == .limited, !handoverDismissed.contains(session.id),
              session.state.state != .working
        else { return nil }
        var evidence = HandoverOffer.Evidence()
        if !isFixture, let layout = layouts[session.id], let (_, pane) = agentPane(in: layout) {
            evidence.screen = TerminalSurfaces.shared.visibleText(paneID: pane)
        }
        return HandoverOffer.offer(
            session: session, enabled: settings.offerHandover, evidence: evidence,
            choices: handoverChoices(for: session)
        )
    }

    // MARK: Commands

    private func handoverSubject(_ target: CommandTarget?) -> Session? {
        if case let .session(id) = target { return sessions.first { $0.id == id } }
        return currentSession
    }

    /// `session.handover [agent] [note…]`: no agent opens the picker; an agent starts the handover on it (the command
    /// line
    /// is the explicit act), with the words after it as the note.
    func handOver(_ command: CommandInvocation) {
        guard let session = handoverSubject(command.target) else { return flash = "no session to hand over" }
        guard session.agent != "shell" else { return flash = "\(session.title) has no agent to hand over from" }
        guard session.host == nil else { return flash = "handing over a session on a host is not built yet" }
        let choices = handoverChoices(for: session)
        guard !choices.isEmpty else { return flash = "no other agent to hand over to (Settings, Agents)" }
        guard let name = command.arguments.first else {
            var form = HandoverForm(
                sessionID: session.id, from: session.agent, title: session.title, choices: choices,
                preferred: handoverOffer(for: session)?.suggested
            )
            if let preferred = HandoverChoices.suggested(choices) { form.move(to: preferred) }
            handoverForm = form
            return
        }
        guard let choice = choices.first(where: { $0.agent == name }) else {
            return flash = "no agent \(name) to hand over to (\(choices.map(\.agent).joined(separator: ", ")))"
        }
        guard choice.available else { return flash = "\(name): \(choice.note ?? "not available")" }
        startHandover(session.id, to: name, note: command.arguments.dropFirst().joined(separator: " "))
    }

    /// `session.handover.preview [agent]` and `session.handover.copy [agent]`: the brief for the agent named, else the
    /// one
    /// the picker would put the cursor on, else any.
    func handoverBrief(_ command: CommandInvocation, copy: Bool) {
        guard let session = handoverSubject(command.target) else { return flash = "no session to hand over" }
        let choices = handoverChoices(for: session)
        let agent = command.arguments.first ?? HandoverChoices.suggested(choices) ?? choices.first?.agent ?? "another agent"
        showBrief(session.id, agent: agent, note: command.arguments.dropFirst().joined(separator: " "), copy: copy)
    }

    func closeHandover() { handoverForm = nil }

    func closeHandoverPreview() { handoverPreview = nil }

    func copyHandoverPreview() {
        guard let preview = handoverPreview else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(preview.text, forType: .string)
        flash = "copied the handover brief (\(preview.text.count) characters)"
    }

    /// The picker's keys.
    func answerHandover(_ stroke: KeyStroke) {
        guard var form = handoverForm else { return }
        if let text = pasted(stroke) {
            form.paste(text)
            handoverForm = form
            return
        }
        let outcome = form.handle(stroke)
        handoverForm = form
        switch outcome {
        case .handled: break
        case .cancel: handoverForm = nil
        case let .refused(why): flash = why
        case let .start(agent, note):
            handoverForm = nil
            startHandover(form.sessionID, to: agent, note: note)
        case let .preview(agent, note): showBrief(form.sessionID, agent: agent, note: note, copy: false)
        case let .copy(agent, note): showBrief(form.sessionID, agent: agent, note: note, copy: true)
        }
    }

    /// The preview sheet's keys: ⎋ or q closes, y copies, j k scroll.
    func answerHandoverPreview(_ stroke: KeyStroke) {
        guard var preview = handoverPreview else { return }
        switch stroke {
        case .escape, KeyStroke("q"), KeyStroke("CR"): handoverPreview = nil
        case KeyStroke("y"): copyHandoverPreview()
        case KeyStroke("j"), KeyStroke("Down"):
            preview.scroll += 1
            handoverPreview = preview
        case KeyStroke("k"), KeyStroke("Up"):
            preview.scroll = max(preview.scroll - 1, 0)
            handoverPreview = preview
        default: break
        }
    }

    /// `agent.resume.dismiss` also hides the handover strip.
    func dismissHandoverOffer(_ target: CommandTarget?) {
        guard let session = handoverSubject(target) else { return }
        handoverDismissed.insert(session.id)
    }

    // MARK: The brief

    /// What heed knows of the session, read off the main actor where it is IO (git, the transcript), and the brief
    /// built
    /// from it. `to` names the agent the brief is for.
    func makeBrief(for id: String, to agent: String, note: String) async -> (Prompt, HandoverInput)? {
        guard let session = sessions.first(where: { $0.id == id }) else { return nil }
        var input = HandoverInput(from: session.agent, to: agent, title: session.title, task: session.prompt)
        input.taskIsExternal = session.origin != nil
        input.note = note
        input.branch = session.branch
        input.isChat = session.isChat
        input.lastMessage = session.lastMessage
        input.timeline = session.timeline.suffix(6).map(\.text)
        let layout = layouts[id]
        let pane = layout.flatMap { layout in
            agentPane(in: layout).flatMap { _, paneID in layout.tabs.flatMap(\.tree.panes).first { $0.id == paneID } }
        }
        let directory = pane?.directory ?? session.directory
        input.directory = directory
        input.pulls = session.trackedPRs.map { ref in
            let pull = github.pull(ref)
            return HandoverPull(ref, title: pull?.title, state: pull?.state.rawValue.lowercased())
        }
        if let goal = goals.bySession[id] {
            input.goal = goal.title
            input.plan = planItems(of: goal.id).map(\.title)
        }
        let repo = session.repos.first
        let record = repo.flatMap { repo in repos.first { $0.repo == repo && $0.location == session.location } }
        let base = record?.defaultBranch.map { "origin/\($0)" }
        input.instructions = repo.map { config.pilot.resolve($0).startInstructions } ?? ""
        let screen = pane.flatMap { isFixture ? nil : TerminalSurfaces.shared.visibleText(paneID: $0.id) }
        let agentName = session.agent, sessionID = session.agentSessionID, location = session.location
        let branch = session.branch, isChat = session.isChat
        let gathered = await Task.detached(priority: .userInitiated) { () -> (TranscriptDigest?, String?, GitFacts?) in
            let path = TranscriptLocator.path(agent: agentName, sessionID: sessionID, directory: directory)
            let digest = path.flatMap { TranscriptReader.digest(agent: agentName, path: $0) }
            let git: GitFacts? = if let directory, !isChat {
                await HandoverGit.read(at: directory, on: location, branch: branch, base: base)
            } else {
                nil
            }
            return (digest, path == nil ? TranscriptLocator.note(agent: agentName) : nil, git)
        }.value
        input.transcript = gathered.0
        input.transcriptNote = gathered.1
        input.git = gathered.2
        input.stall = HandoverOffer.signal(
            for: session, evidence: HandoverOffer.Evidence(screen: screen, transcriptError: gathered.0?.endedOnError)
        )
        return (HandoverBrief.build(input), input)
    }

    private func showBrief(_ id: String, agent: String, note: String, copy: Bool) {
        Task { @MainActor in
            guard let (brief, _) = await makeBrief(for: id, to: agent, note: note) else { return }
            let text = brief.text
            if copy {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                flash = "copied the handover brief (\(text.count) characters): paste it into any agent"
            } else {
                handoverPreview = HandoverPreview(sessionID: id, agent: agent, text: text)
            }
        }
    }

    // MARK: Starting

    /// Starts the handover: checks the target again, builds the brief, and makes the new session in the same worktree.
    /// Nothing is made unless every step before it worked, so a refusal leaves the old session as it was.
    func startHandover(_ id: String, to name: String, note: String) {
        guard !isFixture, tutor == nil else { return flash = "fixture: no IO" }
        guard let session = sessions.first(where: { $0.id == id }) else { return }
        guard let agent = settings.agent(name) else { return flash = "no agent \(name)" }
        guard let choice = handoverChoices(for: session).first(where: { $0.agent == name }), choice.available else {
            return flash = "\(name) cannot start: \(handoverChoices(for: session).first { $0.agent == name }?.note ?? "not available")"
        }
        if let directory = session.directory, !FileManager.default.fileExists(atPath: directory) {
            return flash = "\(Paths.tilde(directory)) is not there any more: nothing to hand over in"
        }
        flash = "handing \(session.title) over to \(name)…"
        Task { @MainActor in
            guard let (brief, _) = await makeBrief(for: id, to: name, note: note),
                  let current = sessions.first(where: { $0.id == id })
            else { return flash = "the session is gone" }
            let plan: Handover.Plan
            do {
                plan = try Handover.plan(
                    old: current, layout: layouts[id], to: agent, brief: brief, integration: integration,
                    signOff: settings.signOffArguments(
                        agent: agent, repo: current.repos.first, session: nil, host: current.host
                    ),
                    shellSplit: settings.shellSplit, model: nil, effort: nil
                )
            } catch {
                return flash = "\(error)"
            }
            for path in plan.session.worktreePaths {
                try? AgentIntegration.installCursorHooks(worktree: path, heed: integration.heedBinary)
            }
            let pane = plan.layout.tabs.flatMap(\.tree.panes).first { $0.role == .agent }
            howWeWork.skipNextPrompt(session: plan.session.id)
            if let pane { auditPrompt(brief, pane: pane.id, session: plan.session.id) }
            commit(plan.changes)
            if let pane {
                if let typed = plan.typed { handoverTyping[plan.session.id] = typed }
                agentPresence.started(pane.id)
                TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                TerminalSurfaces.shared.prepare(pane, sessionID: plan.session.id)
            }
            select(sessionID: plan.session.id)
            flash = "handed over to \(name): \(plan.session.title)"
        }
    }

    /// The brief of a paste-delivery agent, typed once it is idle (as the continue prompt is).
    func deliverHandoverBrief(session id: String, pane: String) {
        guard let brief = handoverTyping.removeValue(forKey: id) else { return }
        Task { @MainActor in
            let outcome = await sendToAgent(brief, pane: pane, state: .idle, lastTyped: nil, viaChannel: false)
            guard var sent = sessions.first(where: { $0.id == id }) else { return }
            sent
                .record(outcome
                    .sent ? "sent the handover brief" : "did not send the handover brief · \(outcome.summary)")
            commit(.sessionUpserted(sent))
        }
    }
}
