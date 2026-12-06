import Foundation
import HeedCore

/// The control socket's requests, answered on the main actor. Nothing here takes focus unless the request asks:
/// a session started from an editor starts off screen, as a resumed one does.
extension AppModel {
    func startControl() {
        guard !isFixture, controlServer == nil else { return }
        let server = ControlServer { [weak self] request in
            await self?.control(request) ?? .failure("Heed is closing")
        }
        // A permission hook the agent stopped (its own prompt was answered, the agent quit): it leaves the queue,
        // unless the hook comes back for it.
        server.permissionGone = { [weak self] id in
            Task { @MainActor in self?.permissionHookLeft(id) }
        }
        do {
            try server.start()
        } catch {
            flash = "control socket: \(error)"
            return
        }
        controlServer = server
        publishControl()
    }

    /// Every session as the socket describes it.
    var controlSessions: [ControlSession] {
        sessions.map { session in
            let pilot = sessionPilot(session)
            // A state heed no longer hears (`Unheard`) says nothing, as in the sidebar.
            let stale = session.unheard != nil
            let needsYou = !stale && session.state.state.needsYou || pilot.status?.needsYou == true
                || pilot.helperNeedsYou
            return ControlSession(session, needsYou: needsYou, group: SessionGroup.of(session, pilot: pilot))
        }
    }

    func publishControl() {
        guard let controlServer else { return }
        controlServer.publish(controlSessions)
    }

    /// One request, from the pane its token names or from outside heed's panes (`ControlCaller`). A request that names
    /// a session it cannot vouch for is refused (a permission ask gets a pass: the agent asks in its pane).
    func control(_ request: ControlRequest) async -> ControlReply {
        guard let (caller, request) = ControlCaller.of(request, keys: PaneTokens.keys) else {
            if request.method == .permission, let ask = request.permission {
                return ControlReply(permission: .pass, permissionID: ask.id)
            }
            return .failure("heed does not know this pane: run it in the pane heed started (\(HeedEnvironment.token))")
        }
        switch request.method {
        case .sessions, .watch: return ControlReply(sessions: controlSessions)
        case .start: return await controlStart(request, caller: caller)
        case .send: return await controlSend(request, caller: caller)
        case .show: return controlShow(request)
        case .goal: return await controlGoal(request)
        case .memory: return await controlMemory(request)
        case .recall: return await controlRecall(request)
        case .lead: return await controlLead(request)
        case .permission: return await controlPermission(request)
        }
    }

    /// Starts `agent` on `prompt` in `directory`: as work in that worktree when heed knows it, else as a chat in the
    /// folder. A worktree that already has a session is refused with that session's id, so the caller can send to it.
    /// The agent's command line is its config's: a request may not add words to it.
    private func controlStart(_ request: ControlRequest, caller: ControlCaller) async -> ControlReply {
        if let refusal = ControlStart.refusal(request) { return .failure(refusal) }
        guard let directory = request.directory, !directory.isEmpty else { return .failure("start needs a directory") }
        let path = Self.canonical(Paths.expand(directory))
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .failure("no folder at \(path)")
        }
        let name = request.agent.flatMap { $0.isEmpty ? nil : $0 } ?? settings.defaultAgent
        guard let agent = settings.agent(name) else {
            return .failure("no agent \(name) (\(settings.agents.map(\.name).joined(separator: ", ")))")
        }
        let prompt = request.prompt ?? ""
        let changes: [DomainChange]
        if let worktree = worktrees.first(where: { $0.location.isLocal && Self.canonical($0.path) == path }) {
            if let existing = session(for: worktree) {
                return ControlReply(ok: false, error: "\(existing.title) already works there", session: existing.id)
            }
            changes = Import.session(
                for: worktree, agent: agent, resume: nil, integration: integration, prompt: prompt
            )
        } else {
            var plan = StartWorkPlan(prompt: prompt, repos: [], name: "", agent: agent, integration: integration)
            plan.chat = ChatPlan(kind: .folder, name: path)
            do {
                changes = try await StartWork.execute(plan, settings: settings, hosts: config.hosts)
            } catch {
                return .failure("start failed: \(error)")
            }
        }
        guard case let .sessionUpserted(session)? = changes.first(where: {
            if case .sessionUpserted = $0 { true } else { false }
        }) else { return .failure("start made no session") }
        var panes: [PaneSpec] = []
        for case let .layoutChanged(_, layout) in changes {
            for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                panes.append(pane)
            }
        }
        commit(changes)
        controlStarters[session.id] = caller
        // Started now, on or off screen; heed comes forward only when asked.
        for pane in panes {
            TerminalSurfaces.shared.prepare(pane, sessionID: session.id)
        }
        if request.focus == true { show(sessionID: session.id) }
        flash = "started \(session.title) from another app"
        return ControlReply(session: session.id)
    }

    /// Hands `text` to the session's agent: through its channel when it has one (`sendToAgent`), else typed and
    /// Return pressed, only when the agent is idle or done and you have not just typed there yourself. Only to a
    /// session the caller may reach (`ControlSend`).
    private func controlSend(_ request: ControlRequest, caller: ControlCaller) async -> ControlReply {
        guard let id = request.session, let session = sessions.first(where: { $0.id == id }) else {
            return .failure("no session \(request.session ?? "")")
        }
        guard ControlSend.allows(caller, target: id, links: goals.snapshot.links, starters: controlStarters) else {
            return .failure(
                "\(session.title) is not this caller's to type into: a pane reaches its own session, the sessions on "
                    + "its goals and the ones it started; from outside heed, the sessions heed start started"
            )
        }
        guard let text = request.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure("nothing to send")
        }
        guard let layout = layouts[id], let (_, paneID) = agentPane(in: layout),
              TerminalSurfaces.shared.hasTerminal(paneID: paneID)
        else { return .failure("\(session.title) has no running agent pane: open it in Heed") }
        let outcome = await sendToAgent(
            .owner(text),
            pane: paneID,
            state: session.state.state,
            lastTyped: lastTyped[id]
        )
        guard outcome.sent else { return .failure("not sent: \(outcome.why ?? "unknown")") }
        if var sent = sessions.first(where: { $0.id == id }) {
            sent.record("sent \(text.count) characters from another app"
                + (outcome == .typed(fallback: nil) ? "" : " · \(outcome.summary)"))
            commit(.sessionUpserted(sent))
        }
        if request.focus == true { show(sessionID: id) }
        var reply = ControlReply(session: id)
        reply.delivery = outcome.summary
        return reply
    }

    private func controlShow(_ request: ControlRequest) -> ControlReply {
        guard let id = request.session, sessions.contains(where: { $0.id == id }) else {
            return .failure("no session \(request.session ?? "")")
        }
        if request.focus == true {
            show(sessionID: id)
        } else {
            view = .sessions
            select(sessionID: id)
        }
        return ControlReply(session: id)
    }

    /// A path as the file system names it: symlinks resolved (`/tmp` is `/private/tmp`), no trailing slash.
    nonisolated static func canonical(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }
}
