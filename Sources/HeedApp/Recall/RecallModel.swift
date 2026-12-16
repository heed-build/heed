import Foundation
import HeedCore
import Observation

/// The Recall view's state: which page of it is open, the org it reads, the scope of its questions, the Ask
/// conversation with its evidence, and what it loaded from the Recall query API. Nothing here reads memory itself:
/// `AppModel+Recall` asks the library and sets what came back.
@MainActor
@Observable
final class RecallModel {
    /// The sidebar's pages: Ask, Browse knowledge, the Knowledge lists, the Lenses.
    enum Page: String, CaseIterable, Identifiable {
        case ask, browse, components, decisions, gotchas, neverTackled, revisit, changed, howYouWork

        var id: String { rawValue }

        var title: String {
            switch self {
            case .ask: "Ask"
            case .browse: "Browse knowledge"
            case .components: "Components"
            case .decisions: "Decisions"
            case .gotchas: "Gotchas"
            case .neverTackled: "Never tackled"
            case .revisit: "Worth revisiting"
            case .changed: "Changed this week"
            case .howYouWork: "How you work"
            }
        }

        var isLens: Bool { [.neverTackled, .revisit, .changed, .howYouWork].contains(self) }
        var isKnowledge: Bool { [.components, .decisions, .gotchas].contains(self) }
    }

    /// One turn of the Ask conversation.
    enum Turn: Identifiable, Equatable {
        case you(id: Int, text: String)
        case answer(id: Int, RecallAnswer, facts: [RecallEvidenceItem], followUps: [String])
        /// Nothing was found, or the agent could not answer: said in words, with the facts there were.
        case note(id: Int, text: String, facts: [RecallEvidenceItem])

        var id: Int {
            switch self {
            case let .you(id, _), let .answer(id, _, _, _), let .note(id, _, _): id
            }
        }
    }

    var page = Page.browse
    /// The org whose memory is read (an index's name, or `@personal`).
    var org = ""
    var orgs: [String] = []
    /// "Only <org>": nothing from other orgs is searched while it is on.
    var onlyOrg = true
    /// The component the next question is about (the scope token).
    var component: String?

    var home: RecallHome?
    /// The open component's page, or the name it was asked for while it loads.
    var componentPage: RecallComponentPage?
    var openedComponent: String?
    var cursor = 0
    var rememberOffset = 0
    var notes: [Note] = []

    var turns: [Turn] = []
    var working = false
    var problem: String?
    /// Typing in the ask box: its text, nil when it is not open.
    var typing: String?
    /// The fact shown in the Evidence panel, as an index into the last answer's facts.
    var evidenceIndex = 0
    /// A correction waiting for its second press: the card it would remove.
    var pendingCorrection: String?
    /// Set once the first load ran.
    var loaded = false
    /// Counts the turns so each has its own id.
    @ObservationIgnored var nextTurn = 1
    @ObservationIgnored var conversation: AgentConversation?
    @ObservationIgnored var asking = 0

    var scope: RecallAskScope { RecallAskScope(org: org, onlyOrg: onlyOrg, component: component) }

    /// The org as the sidebar shows it.
    var orgTitle: String { MindmapInstance.title(org) }

    /// The facts of the newest answer (or note): what the Evidence panel pages through.
    var facts: [RecallEvidenceItem] {
        for turn in turns.reversed() {
            switch turn {
            case let .answer(_, _, facts, _), let .note(_, _, facts): return facts
            case .you: continue
            }
        }
        return []
    }

    /// The facts an answer cites come first, as the panel pages them.
    var shownFacts: [RecallEvidenceItem] {
        for turn in turns.reversed() {
            if case let .answer(_, answer, facts, _) = turn {
                let cited = answer.cited.compactMap { number in facts.first { $0.number == number } }
                return cited + facts.filter { fact in !answer.cited.contains(fact.number) }
            }
        }
        return facts
    }

    var evidence: RecallEvidenceItem? {
        let facts = shownFacts
        return facts.indices.contains(evidenceIndex) ? facts[evidenceIndex] : nil
    }

    /// Where the Ask page is: empty (centred), a question sent, or answered (`RecallAskPhase`).
    var askPhase: RecallAskPhase {
        let answered = turns.contains { turn in
            if case .you = turn { return false }
            return true
        }
        return RecallAskPhase(turns: turns.count, answered: answered)
    }

    // MARK: The lists

    var rows: [RecallRow] {
        guard let home else { return [] }
        switch page {
        case .neverTackled: return home.neverTackledRows
        case .revisit: return home.revisit
        case .changed: return home.changedRows
        case .decisions: return home.decisionRows(scope: scope)
        case .howYouWork: return notes.map(Self.row)
        case .components, .browse, .gotchas, .ask: return []
        }
    }

    /// What the cursor moves over on the current page.
    var rowCount: Int {
        switch page {
        case .components, .browse: home?.constellation.count ?? 0
        case .ask: shownFacts.count
        case .gotchas: 0
        default: rows.count
        }
    }

    var selectedRow: RecallRow? { rows.indices.contains(cursor) ? rows[cursor] : nil }

    var selectedComponent: RecallComponent? {
        guard let components = home?.constellation, components.indices.contains(cursor) else { return nil }
        return components[cursor]
    }

    func count(_ page: Page) -> Int? {
        guard let home else { return nil }
        switch page {
        case .components: return home.components.count
        case .decisions: return home.standing.count
        case .gotchas: return nil
        case .neverTackled: return home.neverTackled.count
        case .revisit: return home.revisit.count
        case .changed: return home.changed.count
        case .howYouWork: return notes.count
        case .ask, .browse: return nil
        }
    }

    func move(_ delta: Int) {
        let count = rowCount
        guard count > 0 else { return }
        cursor = min(max(cursor + delta, 0), count - 1)
        if page == .ask { evidenceIndex = cursor }
    }

    func show(_ next: Page) {
        page = next
        cursor = 0
        componentPage = nil
        openedComponent = nil
        pendingCorrection = nil
        typing = nil
    }

    /// The sidebar's order, for `]s` and `[s`.
    func step(_ delta: Int) {
        let all = Page.allCases
        guard let index = all.firstIndex(of: page) else { return }
        show(all[(index + delta + all.count) % all.count])
    }

    /// A "How you work" note as a row: what heed noticed, read-only.
    static func row(_ note: Note) -> RecallRow {
        RecallRow(
            id: note.id, title: note.text,
            line: [note.repos.first, note.origin == .heed ? "noticed by heed" : "you wrote it"]
                .compactMap(\.self).joined(separator: " · "),
            trailing: RecallDay.text(note.addedAt), tone: .plain, note: note
        )
    }

    func nextID() -> Int {
        defer { nextTurn += 1 }
        return nextTurn
    }
}
