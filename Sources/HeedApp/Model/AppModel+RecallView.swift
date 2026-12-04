import AppKit
import Foundation
import HeedCore

/// The Recall view (`gr`): ask your history, browse what heed remembered, one org at a time. Everything it shows
/// comes from the Recall query API (`RecallLibrary`, its org and origin filter), and what a model reads is only what
/// that filter returned: `RecallAsk.gather` builds the facts, `RecallAsk.prompt` fences them, the agent answers with
/// no tool allowed, and the answer's citations are checked against the facts it was given.
extension AppModel {
    /// The view opened: load what it shows, once, and again when the org or the scope changes.
    func enterRecall() {
        guard !recallUI.loaded else { return }
        recallUI.loaded = true
        recallPending = Task { [weak self] in
            guard let self else { return }
            if isFixture { try? await RecallFixtures.seed(into: recall, now: Clock.now) }
            await chooseRecallOrg()
            await reloadRecall()
        }
    }

    /// The org Recall opens on: the one with the most sessions (or the first), unless one was chosen.
    private func chooseRecallOrg() async {
        let instances = await recall.instances()
        recallUI.orgs = instances
        guard recallUI.org.isEmpty || !instances.contains(recallUI.org) else { return }
        var best: (org: String, sessions: Int)?
        for instance in instances {
            let sessions = await (try? recall.index(for: instance).sessionCount()) ?? 0
            if best == nil || sessions > best!.sessions { best = (instance, sessions) }
        }
        recallUI.org = best?.org ?? mindmap.instance
        if recallUI.orgs.isEmpty { recallUI.orgs = [recallUI.org] }
    }

    func reloadRecall() async {
        let scope = recallUI.scope
        guard !scope.org.isEmpty else { return }
        let perf = Perf.begin("recall.load")
        defer { perf.end() }
        do {
            recallUI.home = try await RecallHome.load(scope: scope, library: recall, now: Clock.now)
            if let name = recallUI.openedComponent {
                recallUI.componentPage = try await RecallComponentPage.load(
                    name, scope: scope, library: recall, now: Clock.now
                )
            }
            recallUI.problem = nil
        } catch {
            recallUI.problem = "\(error)"
            NSLog("heed: recall could not read its memory: \(error)")
        }
        recallUI.notes = await recallNotes(org: scope.org)
        recallUI.cursor = min(recallUI.cursor, max(recallUI.rowCount - 1, 0))
    }

    /// "How you work": the notes the repos of this org carry, read-only (the repo's "How we work" tab edits them).
    private func recallNotes(org: String) async -> [Note] {
        if isFixture { return RecallFixtures.notes(now: Clock.now) }
        let slugs = repos.filter { MindmapInstance.name($0.repo.org) == org }.map(\.repo.slug)
        let book = NotesBook()
        var found: [Note] = []
        var seen: Set<String> = []
        for slug in slugs {
            for note in await book.active(in: slug) where seen.insert(note.id).inserted {
                found.append(note)
            }
        }
        return found.sorted { $0.addedAt > $1.addedAt }
    }

    // MARK: Commands

    func performRecall(_ command: CommandInvocation) {
        let ui = recallUI
        let words = command.arguments
        switch command.name {
        case "view.recall":
            view = .recall
            enterRecall()
        case "recall.ask": beginRecallTyping()
        case "recall.page.next": ui.step(1)
        case "recall.page.prev": ui.step(-1)
        case "recall.page":
            if let page = RecallModel.Page(rawValue: words.first ?? "") { ui.show(page) } else { say("no such page") }
        case "recall.org.next": cycleRecallOrg(by: 1)
        case "recall.org.prev": cycleRecallOrg(by: -1)
        case "recall.only":
            ui.onlyOrg.toggle()
            say(ui.onlyOrg
                ? "Only \(ui.orgTitle): nothing from other orgs is searched"
                : "Public facts from your other orgs are included, and labelled")
            Task { await reloadRecall() }
        case "recall.scope":
            if let name = ui.componentPage?.component.name ?? ui.selectedComponent?.name {
                ui.component = name
                say("questions are about \(name)")
            } else {
                ui.component = nil
                say("questions are about everything")
            }
        case "recall.scope.clear": ui.component = nil
        case "recall.open": openRecallSelection()
        case "recall.back": recallBack()
        case "recall.another": ui.rememberOffset += 1
        case "recall.outdated": recallOutdated()
        case "recall.rename": recallRename(words)
        case "recall.merge": recallMerge(words)
        case "recall.end.dropped": recallDismissEnd()
        case "recall.session": recallOpenSession()
        case "recall.notes": perform(CommandInvocation(name: "notes.open"))
        case "recall.component": if !words.isEmpty { openRecallComponent(words.joined(separator: " ")) }
        case "recall.chip":
            let chips = ui.turns.reversed().lazy.compactMap { turn -> [String]? in
                if case let .answer(_, _, _, followUps) = turn { return followUps }
                return nil
            }.first ?? []
            if let number = words.first.flatMap(Int.init), chips.indices.contains(number - 1) {
                askRecall(chips[number - 1])
            }
        case "recall.follow": if !words.isEmpty { askRecall(words.joined(separator: " ")) }
        default: break
        }
    }

    private func cycleRecallOrg(by delta: Int) {
        let ui = recallUI
        guard ui.orgs.count > 1, let index = ui.orgs.firstIndex(of: ui.org) else { return say("only one org") }
        ui.org = ui.orgs[(index + delta + ui.orgs.count) % ui.orgs.count]
        ui.component = nil
        ui.turns = []
        ui.show(ui.page)
        say("Recall: \(ui.orgTitle)")
        Task { await reloadRecall() }
    }

    /// ↩: the component's page from the constellation or the components list; a card's evidence from a decision.
    private func openRecallSelection() {
        let ui = recallUI
        switch ui.page {
        case .browse, .components:
            guard let component = ui.selectedComponent else { return }
            openRecallComponent(component.name)
        case .decisions, .changed, .revisit:
            guard let name = ui.selectedRow?.card?.components.first else { return }
            openRecallComponent(name)
        default: break
        }
    }

    func openRecallComponent(_ name: String) {
        let ui = recallUI
        ui.openedComponent = name
        ui.componentPage = nil
        if ui.page == .ask || ui.page.isLens { ui.page = .components }
        Task { await reloadRecall() }
    }

    private func recallBack() {
        let ui = recallUI
        if ui.typing != nil {
            ui.typing = nil
            textInputActive = false
        } else if ui.openedComponent != nil {
            ui.openedComponent = nil
            ui.componentPage = nil
        } else if ui.pendingCorrection != nil {
            ui.pendingCorrection = nil
        } else if ui.component != nil {
            ui.component = nil
        } else {
            view = .sessions
        }
    }

    // MARK: Outdated or wrong, and the edits

    /// "Outdated or wrong?": the only correction. It removes the card in front (and what was built from it) from this
    /// org's memory, after a second press. Another org's public card is not this org's to remove.
    private func recallOutdated() {
        let ui = recallUI
        let card = ui.evidence?.card ?? ui.selectedRow?.card
        guard let card else { return say("no decision here to correct") }
        guard card.org == ui.org else { return say("that decision belongs to \(card.org)") }
        guard ui.pendingCorrection == card.id else {
            ui.pendingCorrection = card.id
            return say(
                "\"\(card.text)\" will be removed from memory: \(keyText(for: "recall.outdated")) again to confirm"
            )
        }
        ui.pendingCorrection = nil
        Task {
            do {
                try await recall.index(for: card.org).removeCard(card.id)
                say("removed: \(card.text)")
                dropRecallFact(card.id)
                await reloadRecall()
            } catch {
                say("could not remove it: \(error)")
            }
        }
    }

    /// An answer that cited a removed card no longer stands on it: its facts lose the card.
    private func dropRecallFact(_ card: String) {
        let ui = recallUI
        ui.turns = ui.turns.map { turn in
            switch turn {
            case let .answer(id, answer, facts, followUps):
                .answer(id: id, answer, facts: facts.filter { $0.card?.id != card }, followUps: followUps)
            case let .note(id, text, facts): .note(id: id, text: text, facts: facts.filter { $0.card?.id != card })
            case .you: turn
            }
        }
        ui.evidenceIndex = 0
    }

    private func recallRename(_ words: [String]) {
        let ui = recallUI
        guard let page = ui.componentPage else { return say("open a component first") }
        guard !words.isEmpty else { return openCommandLine("recall.rename " + page.component.name) }
        let name = words.joined(separator: " ")
        let from = page.component.name
        Task {
            do {
                try await recall.index(for: ui.org).renameComponent(from, to: name)
                ui.openedComponent = name
                say("\(from) is now \(name); the old name stays as an alias")
                await reloadRecall()
            } catch {
                say("could not rename it: \(error)")
            }
        }
    }

    private func recallMerge(_ words: [String]) {
        let ui = recallUI
        guard let page = ui.componentPage else { return say("open a component first") }
        guard !words.isEmpty else { return openCommandLine("recall.merge ") }
        let target = words.joined(separator: " ")
        let from = page.component.name
        guard CardExtraction.key(target) != page.component.id else { return say("that is the same component") }
        Task {
            do {
                try await recall.index(for: ui.org).mergeComponent(from, into: target)
                ui.openedComponent = target
                say("\(from) is merged into \(target)")
                await reloadRecall()
            } catch {
                say("could not merge it: \(error)")
            }
        }
    }

    /// "Not needed" on a loose end: it was wrong, so it is dropped. Nothing else about a loose end is edited by hand.
    private func recallDismissEnd() {
        let ui = recallUI
        guard let end = ui.selectedRow?.end?.end, end.state == .open else { return }
        Task {
            try? await recall.index(for: ui.org).setLooseEnd(end.id, .dropped)
            say("dropped: \(end.text)")
            await reloadRecall()
        }
    }

    private func recallOpenSession() {
        let ui = recallUI
        guard let id = ui.selectedRow?.end?.end.session ?? ui.selectedRow?.card?.session ?? ui.evidence?.session else {
            return say("no session behind this")
        }
        if sessions.contains(where: { $0.id == id }) {
            view = .sessions
            select(sessionID: id)
        } else {
            say("that session is closed: its summary is in Insights' ledger")
        }
    }

    // MARK: Asking

    /// `i`: the ask box takes your keys (↩ asks, ⎋ leaves it).
    func beginRecallTyping() {
        guard view == .recall else { return }
        recallUI.typing = recallUI.typing ?? ""
        textInputActive = true
    }

    func answerRecallText(_ stroke: KeyStroke) -> Bool {
        guard recallUI.typing != nil else { return false }
        switch stroke {
        case .escape:
            recallUI.typing = nil
            textInputActive = false
        case KeyStroke("CR", .command), KeyStroke("CR"): submitRecallTyping()
        default: return false
        }
        return true
    }

    func submitRecallTyping() {
        guard let text = recallUI.typing?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        recallUI.typing = nil
        textInputActive = false
        askRecall(text)
    }

    /// Asks `question`: the facts come from the filter, then an agent turns them into an answer with citations.
    @discardableResult
    func askRecall(_ question: String) -> Task<Void, Never>? {
        let ui = recallUI
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !ui.working else { return nil }
        ui.page = .ask
        ui.componentPage = nil
        ui.openedComponent = nil
        ui.turns.append(.you(id: ui.nextID(), text: question))
        ui.working = true
        ui.problem = nil
        ui.evidenceIndex = 0
        ui.cursor = 0
        let scope = ui.scope
        return Task { [weak self] in
            guard let self else { return }
            let perf = Perf.begin("recall.ask")
            defer { perf.end() }
            do {
                let facts = try await RecallAsk.gather(question, scope: scope, library: recall)
                guard !facts.isEmpty else {
                    return finishRecall(.note(id: ui.nextID(), text: RecallAsk.nothingFound(scope: scope), facts: []))
                }
                let prompt = RecallAsk.prompt(question: question, facts: facts, scope: scope)
                if isFixture {
                    return finishRecall(fixtureRecallAnswer(question, facts: facts))
                }
                recallAgentTurn(prompt, facts: facts)
            } catch {
                finishRecall(.note(id: ui.nextID(), text: "Recall could not read its memory: \(error)", facts: []))
            }
        }
    }

    private func finishRecall(_ turn: RecallModel.Turn) {
        recallUI.turns.append(turn)
        recallUI.working = false
        recallUI.evidenceIndex = 0
        recallUI.cursor = 0
    }

    private func recallAgentTurn(_ prompt: Prompt, facts: [RecallEvidenceItem]) {
        let ui = recallUI
        guard let adapter = ACPAgents.chosen(config.helpers, defaultAgent: settings.defaultAgent) else {
            return finishRecall(.note(
                id: ui.nextID(),
                text: "No agent is set up to write the answer. These are the facts that match.", facts: facts
            ))
        }
        // The agent works in an empty folder and is refused every tool: it has the facts in front of it and nothing
        // else.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("heed-recall", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let slot: ConversationSlot = \.recallUI.conversation
        let handlers = ConversationHandlers(
            failed: { [weak self] why in
                guard let self else { return }
                closeAgentConversation(slot)
                finishRecall(.note(id: ui.nextID(), text: "The agent could not answer: \(why)", facts: facts))
            },
            reads: { _, _ in },
            cost: { _ in },
            permission: RecallPolicy.answer
        )
        openAgentConversation(slot, adapter: adapter, directory: directory.path, handlers: handlers) { [weak self] in
            guard let self else { return }
            agentConversationTurn(slot, prompt: prompt, handlers: handlers) { [weak self] reply in
                guard let self else { return }
                closeAgentConversation(slot)
                let answer = RecallAnswer.parse(reply, facts: facts.count)
                finishRecall(.answer(
                    id: ui.nextID(), answer, facts: facts, followUps: RecallAsk.followUps(for: answer, facts: facts)
                ))
            }
        }
    }

    /// What a fixture "answers", from the facts the filter returned: the same shape a real answer has.
    private func fixtureRecallAnswer(_: String, facts: [RecallEvidenceItem]) -> RecallModel.Turn {
        let text = facts.prefix(2).map { fact in
            "\(fact.title) [\(fact.number)]. " +
                (fact.lines.first.map { $0.replacingOccurrences(of: "Why: ", with: "") + " [\(fact.number)]." } ?? "")
        }.joined(separator: "\n\n")
        let answer = RecallAnswer.parse(text, facts: facts.count)
        return .answer(
            id: recallUI.nextID(), answer, facts: facts, followUps: RecallAsk.followUps(for: answer, facts: facts)
        )
    }
}

/// What the agent that writes an answer may do: nothing. It reads the facts in its prompt; a tool request of any kind
/// is refused.
enum RecallPolicy {
    static func answer(_ request: ACPPermissionRequest) -> String? {
        (request.option(.rejectOnce) ?? request.option(.rejectAlways))?.id
    }
}

extension AppModel {
    /// Screenshots: Recall on `page` with the fake world's memory, a question asked or a component open, waited for.
    func showRecallForShot(
        _ page: RecallModel.Page, question: String? = nil, component: String? = nil, openComponent: String? = nil,
        onlyOrg: Bool = true, typing: String? = nil, cursor: Int = 0
    ) {
        view = .recall
        let ui = recallUI
        ui.page = page
        ui.component = component
        ui.openedComponent = openComponent
        ui.onlyOrg = onlyOrg
        ui.typing = typing
        enterRecall()
        let loading = recallPending
        recallPending = Task { [weak self] in
            await loading?.value
            guard let self else { return }
            if let question { await askRecall(question)?.value }
            ui.cursor = cursor
            if question != nil { ui.evidenceIndex = 0 }
        }
    }
}
