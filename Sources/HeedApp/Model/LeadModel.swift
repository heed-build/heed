import Foundation
import HeedCore
import Observation

/// What the Lead page shows of one swarm's chat lead (`LeadSession`), kept on the main actor. The session is an actor
/// off the main actor; its changes are copied here, so only what changed redraws. The view reads these, and acts only
/// through `send`, `tap`, `confirm`, `dismiss`, `raiseCap`, and `restart`.
///
/// This is the surface the Goals views read: `items` (bubbles, event lines, question and approval cards, status cards,
/// proposals with their confirm chips), `phase`, `spend` with `cap`, `needYou`, and `fallback` (why another agent
/// leads, when so).
@MainActor
@Observable
final class LeadModel {
    var items: [LeadItem] = []
    var phase: LeadSession.Phase = .idle
    /// Dollars the lead has cost (every session it had); its own line in the goal's spend.
    var spend = 0.0
    /// Its cap in dollars; 0: none.
    var cap = 0.0
    var input = EditableText()
    /// The field owns the keyboard (`lead.say`); ⎋ leaves it.
    var editing = false
    /// Scrolls the feed to this card once (the header's `N need you` chip sets it).
    var scrollTo: String?
    /// The four facts as heed last counted them, for the newest status card.
    var pulse: LeadPulse?
    /// Why the chat lead did not start, or stopped: the page says so and offers Restart the lead.
    var failure: String?
    /// Why another agent leads than the one the goal asked for ("codex has no chat lead, so claude leads"), when so.
    var fallback: String?
    /// The lead is being started: the page is not the legacy one yet.
    var starting = false
    /// What waits for you on this page: open questions and proposals.
    var needYou: Int { items.count { item in
        switch item {
        case let .question(question): question.answer == nil
        case let .proposal(proposal): proposal.state == .pending
        default: false
        }
    } }

    @ObservationIgnored private(set) var session: LeadSession?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var store: LeadFeedStore?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var syncing: Task<Void, Never>?

    var isRunning: Bool { session != nil }

    /// Opens the feed kept on disk, so the page draws at once (before the lead is back).
    func open(store: LeadFeedStore) -> LeadFeed? {
        self.store = store
        let feed = store.load()
        if let feed, items.isEmpty { items = feed.items }
        return feed
    }

    func attach(_ session: LeadSession, cap: Double) async {
        self.session = session
        self.cap = cap
        failure = nil
        generation += 1
        let mine = generation
        await session.observe { [weak self] in
            Task { @MainActor in await self?.refresh(mine) }
        }
        syncing?.cancel()
        syncing = Task { [weak session] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                await session?.sync()
            }
        }
    }

    func refresh(_ mine: Int) async {
        guard mine == generation, let session else { return }
        let feed = await session.feed
        items = feed.items
        phase = await session.phase
        pulse = feed.lastPulse
        spend = await session.spend
        save(feed)
    }

    /// Writes the feed a second after it last changed: a streaming bubble is not written a chunk at a time.
    private func save(_ feed: LeadFeed) {
        guard let store else { return }
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            store.save(feed)
        }
    }

    func send() {
        let text = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let session else { return }
        input.set("")
        editing = false
        // Pause and stop cancel the turn under way first (`urgent`); the rest waits its turn.
        let urgent = ["stop", "pause", "stop it", "wait"].contains(text.lowercased())
        Task { await session.steer(text, urgent: urgent) }
    }

    func tap(_ question: Int, _ option: String) {
        guard let session else { return }
        Task { await session.answer(question: question, with: option) }
    }

    func confirm(_ proposal: Int) {
        guard let session else { return }
        Task { await session.settle(proposal: proposal, confirm: true) }
    }

    func dismiss(_ proposal: Int) {
        guard let session else { return }
        Task { await session.settle(proposal: proposal, confirm: false) }
    }

    func raiseCap(to dollars: Double) {
        guard let session else { return }
        cap = dollars
        Task { await session.raiseCap(to: dollars) }
    }

    /// An approval a worker asked, as a card (the approvals modal stays the place that answers it).
    func approval(id: String, text: String, state: String) {
        guard let session else { return }
        Task { await session.approval(id: id, text: text, state: state) }
    }

    func stop() {
        generation += 1
        syncing?.cancel()
        let ended = session
        session = nil
        phase = .idle
        Task { await ended?.stop() }
    }
}
