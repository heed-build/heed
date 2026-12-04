import AppKit
import Foundation
import HeedCore

/// The Helpers card in the right rail and the pane that opens beside the terminal: one row per helper (a name, a
/// count, one button), and for the loose-ends helper a temporary pane where it works through what is left with you
/// (ask the agent, open an issue, dismiss). Send and close sends one combined message to the agent's inbox, closes the
/// pane, leaves a line in the session's timeline, writes the decisions to the ledger and marks what was settled done
/// or dropped, which is what stops it coming back. The domain is HeedCore's (`LooseEndsTalk`, `LooseEndsFinish`); this
/// reads the sources, runs the helper over ACP and does the writes.
extension AppModel {
    // MARK: The card

    /// The rows the session's Helpers card shows; none, no card.
    func helperRows(for session: Session) -> [HelperRow] {
        guard !session.isChat else { return [] }
        return HelperCard.rows(
            looseEnds: sideHelper.looseEnds[session.id] ?? [], opinions: personaOpinions(for: session),
            hidden: sideHelper.hidden(for: session.id), now: Clock.now
        )
    }

    /// What the Second opinions row knows: only while `[personas] offers` is not never, and only when personas may
    /// look at the session. The personas' content stays behind that setting.
    private func personaOpinions(for session: Session) -> HelperCard.Opinions? {
        guard config.personas.offers != .never else { return nil }
        let faces = panelAvatars(for: session).map { HelperRow.Face(id: $0.id, name: $0.name) }
        guard !faces.isEmpty else { return nil }
        var opinions = HelperCard.Opinions(faces: faces)
        switch panelLine(for: session) {
        case let .offer(milestone): opinions.offer = milestone.kind.title.lowercased()
        case .looking: opinions.reading = true
        case let .verdict(look): opinions.concerns = look.count(.concern) + look.count(.not)
        case let .holding(hold):
            opinions.reading = hold.look == nil
            opinions.concerns = hold.look.map { $0.count(.concern) + $0.count(.not) }
        case nil: break
        }
        return opinions
    }

    /// What decides whether the card's loose ends are read again: the session, what the Mindmap and the ledger hold
    /// of it, and its PRs' facts.
    func sideLooseEndsKey(_ session: Session) -> String {
        let pulls = session.trackedPRs.compactMap { github.pull($0) }.map {
            "\($0.ref.number):\($0.state.rawValue):\($0.unresolvedThreads):\($0.checks.failed):\($0.updatedAt.timeIntervalSince1970)"
        }
        let mind = looseEnds(of: session).map(\.item.text).joined(separator: "|")
        let followUps = ledger.entries[session.id]?.followUps.joined(separator: "|") ?? ""
        return [session.id, mind, followUps, pulls.joined(separator: ",")].joined(separator: "\n")
    }

    /// Reads what is left on the session: the Mindmap's open items, the ledger's follow-ups and Recall's open loose
    /// ends in the session's org (through its origin filter). Off the main actor where it waits on the store.
    func refreshSideLooseEnds(_ session: Session) async {
        guard !isFixture, !session.isChat else { return }
        let instance = recallRouting.instance(ofRepos: session.repos.map(\.slug))
        let recalled = await (try? recall.openLooseEnds(in: instance)) ?? []
        let entry = ledger.entries[session.id]
        let found = SideLooseEnds.gather(
            mind: looseEnds(of: session), recall: recalled, entry: entry, session: session.id,
            pulls: Set(session.trackedPRs.map(\.description)), components: entry?.affects ?? [], now: Clock.now
        )
        guard sideHelper.looseEnds[session.id] != found else { return }
        sideHelper.looseEnds[session.id] = found
    }

    /// A session's merged PRs open or fold into their count (a click; there is no key for it).
    func toggleMergedPulls(_ session: String) {
        if sideHelper.mergedOpen.contains(session) { sideHelper.mergedOpen.remove(session) } else {
            sideHelper.mergedOpen.insert(session)
        }
    }

    // MARK: Commands

    func performSideHelpers(_ command: CommandInvocation) -> Bool {
        let words = command.arguments
        switch command.name {
        case "helpers.loose": toggleLooseEndsPane(target: command.target)
        case "helpers.never": hideHelper(words.first, hidden: true)
        case "helpers.back": hideHelper(words.first, hidden: false)
        case "helpers.menu": sideHelper.menuOpen.toggle()
        case "side.move": sideHelper.edit { $0.move(by: Int(words.first ?? "") ?? 1) }
        case "side.ask": answerLooseEnd(.askAgent)
        case "side.issue": answerLooseEnd(.openIssue)
        case "side.dismiss": answerLooseEnd(.dismiss)
        case "side.undo": sideHelper.edit { $0.undo() }
        case "side.type": startSideTyping()
        case "side.go": sideGo()
        case "side.tick":
            sideHelper.edit { talk in
                guard talk.stage == .review, let end = talk.current else { return }
                talk.toggle(end.id)
            }
        case "side.close": sideBack()
        default: return false
        }
        updateScope()
        return true
    }

    private func hideHelper(_ name: String?, hidden: Bool) {
        sideHelper.menuOpen = false
        guard let session = currentSession, let helper = name.flatMap(SideHelper.init(rawValue:)) else { return }
        var set = sideHelper.hidden(for: session.id)
        if hidden { set.insert(helper) } else { set.remove(helper) }
        sideHelper.hidden[session.id] = set.isEmpty ? nil : set
        if hidden, helper == .looseEnds, sideHelper.isOpen(for: session.id) { closeSidePane() }
        say(hidden
            ? "\(helper.name) stays out of \(session.title): the menu brings it back"
            : "\(helper.name) is back on \(session.title)")
    }

    /// The scope the pane's keys live in while it is open beside the session you are on.
    var sideScope: String? {
        guard view == .sessions, sideHelper.isOpen(for: currentSession?.id) else { return nil }
        return "sessionsside"
    }

    /// The pane is open: the sidebar folds to its slim rail.
    var sidePaneOpen: Bool { view == .sessions && sideHelper.isOpen(for: currentSession?.id) }

    /// The sidebar draws as the slim rail: you folded it, or the pane needs the room.
    var railShown: Bool { sidebarCollapsed || sidePaneOpen }

    // MARK: Opening and closing

    /// `helpers.loose` (`ge`, and the card's Tackle): the pane for the session you are on; again closes it.
    private func toggleLooseEndsPane(target: CommandTarget?) {
        let session: Session? = if case let .session(id) = target { sessions.first { $0.id == id } } else {
            view == .sessions ? currentSession : nil
        }
        guard let session, !session.isChat else { return say("no session here with loose ends") }
        if sideHelper.isOpen(for: session.id) { return closeSidePane() }
        Task {
            await refreshSideLooseEnds(session)
            let items = sideHelper.looseEnds[session.id] ?? []
            guard !items.isEmpty else { return say("nothing is left on \(session.title)") }
            openLooseEndsPane(session, items: items)
        }
    }

    /// The pane, with the helper reading what is left. In the fake world the helper's reading is scripted.
    func openLooseEndsPane(_ session: Session, items: [SideLooseEnd]) {
        closeSidePane()
        sideHelper.pane = SideHelperModel.Pane(session: session.id, talk: LooseEndsTalk(items: items))
        updateScope()
        guard !isFixture else { return }
        connectHelper(session, items: items)
    }

    func closeSidePane() {
        endSideTyping()
        sideHelper.pane = nil
        closeAgentConversation(\.sideHelper.conversation)
        updateScope()
    }

    // MARK: The helper, over ACP

    private var sideHandlers: ConversationHandlers {
        ConversationHandlers(
            failed: { [weak self] why in
                self?.sideHelper.edit {
                    $0.working = false
                    $0.problem = why
                }
            },
            reads: { _, _ in },
            cost: { _ in }
        )
    }

    private func connectHelper(_ session: Session, items: [SideLooseEnd]) {
        guard let adapter = ACPAgents.chosen(config.helpers, defaultAgent: settings.defaultAgent) else {
            return sideHelper.edit { $0.problem = "heed knows no ACP way to your agent: [helpers] agent" }
        }
        guard session.host == nil, let directory = session.worktreePaths.first else {
            return sideHelper.edit { $0.problem = "its folder is not on this Mac, so the helper cannot read it" }
        }
        let opening = LooseEndsHelperPrompt.opening(session: session.title, items: items, now: Clock.now)
        sideHelper.edit { $0.working = true }
        openAgentConversation(
            \.sideHelper.conversation, adapter: adapter, directory: directory, handlers: sideHandlers
        ) { [weak self] in
            self?.sideTurn(opening)
        }
    }

    private func sideTurn(_ prompt: Prompt) {
        sideHelper.edit { $0.working = true }
        agentConversationTurn(\.sideHelper.conversation, prompt: prompt, handlers: sideHandlers) { [weak self] reply in
            let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            self?.sideHelper.edit { talk in
                talk.working = false
                if !text.isEmpty { talk.lines.append(.init(fromYou: false, text: text)) }
            }
        }
    }

    // MARK: Talking

    private func startSideTyping() {
        guard sideHelper.pane != nil, sideHelper.pane?.talk.stage == .talk else { return }
        sideHelper.pane?.typing = ""
        textInputActive = true
    }

    func endSideTyping() {
        guard sideHelper.pane?.typing != nil else { return }
        sideHelper.pane?.typing = nil
        textInputActive = false
    }

    /// The field's text, sent to the helper.
    func submitSideTyping() {
        let text = (sideHelper.pane?.typing ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        endSideTyping()
        updateScope()
        guard !text.isEmpty else { return }
        sideHelper.edit { $0.lines.append(.init(fromYou: true, text: text)) }
        guard !isFixture else { return }
        sideTurn(.owner(text))
    }

    private func answerLooseEnd(_ answer: LooseEndAnswer) {
        guard let pane = sideHelper.pane, pane.talk.stage == .talk, let end = pane.talk.current else { return }
        sideHelper.edit { $0.answer(answer) }
        if answer == .openIssue { openIssuePage(for: end, session: pane.session) }
    }

    /// The new-issue page, filled in; nothing is created until you send it there.
    private func openIssuePage(for end: SideLooseEnd, session id: String) {
        guard let session = sessions.first(where: { $0.id == id }),
              let url = end.issueURL(session: session.title, fallback: session.repos.first).flatMap(URL.init(string:))
        else { return say("no repository to open an issue in") }
        if !isFixture { NSWorkspace.shared.open(url) }
        say("opened a new issue page: nothing is created until you send it")
    }

    // MARK: Going on

    /// ↩: with every one answered, the review of what the agent will read; in the review, send and close; when
    /// nothing is for the agent, close.
    private func sideGo() {
        guard let pane = sideHelper.pane else { return }
        if pane.sending { return }
        switch pane.talk.stage {
        case .talk:
            guard pane.talk.done else { return say("\(pane.talk.waiting) still without an answer") }
            if !(sideHelper.pane?.talk.review() ?? false) { sendAndClose() }
        case .review:
            sendAndClose()
        }
    }

    /// ⎋: back out of the typing, then the review, then close the pane without sending (nothing is settled).
    private func sideBack() {
        guard let pane = sideHelper.pane else { return }
        if pane.typing != nil { return endSideTyping() }
        if pane.talk.stage == .review {
            sideHelper.edit { $0.back() }
            sideHelper.pane?.notSent = nil
            return
        }
        closeSidePane()
    }

    /// Send and close: the one message to the agent's inbox; then the pane closes, the session's timeline gets its
    /// line, the ledger the decisions, and what was settled is done or dropped where it is kept. A message that could
    /// not be sent leaves the pane open and says why, so no decision is lost.
    func sendAndClose() {
        guard let pane = sideHelper.pane, let session = sessions.first(where: { $0.id == pane.session }) else { return }
        let finish = pane.talk.finish(agent: session.agent)
        sideHelper.pane?.sending = true
        sideHelper.pane?.notSent = nil
        Task {
            if let message = finish.message {
                let outcome = await notify(session: session.id, text: message)
                guard outcome.sent else {
                    sideHelper.pane?.sending = false
                    sideHelper.pane?.notSent = outcome.why ?? outcome.summary
                    return
                }
            }
            settle(finish, in: session)
            closeSidePane()
            say(finish.closings.isEmpty ? "nothing settled" : finish.timeline)
        }
    }

    /// What was settled is written where it is kept: the session's timeline, the ledger, the Mindmap and Recall.
    private func settle(_ finish: LooseEndsFinish, in session: Session) {
        guard !finish.closings.isEmpty else { return }
        if var current = sessions.first(where: { $0.id == session.id }) {
            current.record(finish.timeline)
            commit(.sessionUpserted(current))
        }
        if let entry = ledger.entries[session.id] {
            ledger.upsert(LooseEndsLedger.apply(finish, to: entry, now: Clock.now), persist: !isFixture)
        }
        let placed = placement(of: session)?.instance
        let instance = recallRouting.instance(ofRepos: session.repos.map(\.slug))
        let now = Clock.now
        var remaining = sideHelper.looseEnds[session.id] ?? []
        let closed = Set(finish.closings.map(\.end.id))
        remaining.removeAll { closed.contains($0.id) }
        sideHelper.looseEnds[session.id] = remaining
        guard !isFixture else { return }
        Task {
            for closing in finish.closings {
                for source in closing.end.sources {
                    switch source {
                    case let .mindmap(node, text):
                        guard let placed else { continue }
                        await mindmap.change(placed) { $0.resolve(text, in: node, now: now) }
                    case let .recall(id):
                        try? await recall.settleLooseEnd(id, as: closing.state, in: instance, at: now)
                    case .ledger:
                        break
                    }
                }
            }
        }
    }
}

// MARK: The fake world

extension AppModel {
    /// Where the fixture's loose-ends pane is: closed (the card only), talking, with every one answered, or in the
    /// review.
    enum SideFixture { case card, talk, answered, review }

    /// The anchors session with seven PRs, the Helpers card, and the loose-ends pane at one of the designs' moments.
    func loadSideHelperFixture(_ moment: SideFixture, many: Bool = true) {
        guard isFixture else { return }
        loadSessionPanelFixture(.quiet)
        if many { loadManyPullsFixture() }
        let id = SessionPanelFixtures.session
        select(sessionID: id)
        let items = Fixtures.sideLooseEnds()
        sideHelper.looseEnds[id] = items
        guard moment != .card, let session = sessions.first(where: { $0.id == id }) else { return }
        openLooseEndsPane(session, items: items)
        sideHelper.edit { talk in
            talk.lines = [.init(fromYou: false, text: Fixtures.sideHelperReading)]
            guard moment != .talk else { return }
            talk.answers[items[0].id] = .askAgent
            talk.answers[items[1].id] = .dismiss
            talk.answers[items[2].id] = .openIssue
            talk.answers[items[3].id] = .askAgent
            talk.cursor = 3
            if moment == .review { talk.review() }
        }
    }
}
