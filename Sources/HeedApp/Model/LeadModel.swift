import Foundation
import HeedCore
import Observation

/// L0 spike: what the Lead page shows of a goal's ACP lead (`LeadSession`), kept on the main actor. The session is an
/// actor off the main actor; its changes are copied here, so only the feed and the phase redraw.
@MainActor
@Observable
final class LeadModel {
    var items: [LeadItem] = []
    var phase: LeadSession.Phase = .idle
    var usage = LeadSession.Usage()
    var typing = ""
    var failure: String?
    /// The goal the lead runs for.
    var goal: String?

    @ObservationIgnored private(set) var session: LeadSession?
    @ObservationIgnored private var generation = 0

    /// The lead page is on for this run (`HEED_LEAD_CHAT=1`; L5 turns it into `[goals] lead_chat`).
    static var enabled: Bool { ProcessInfo.processInfo.environment["HEED_LEAD_CHAT"] == "1" }

    func attach(_ session: LeadSession, goal: String) async {
        self.session = session
        self.goal = goal
        failure = nil
        generation += 1
        let mine = generation
        await session.observe { [weak self] in
            Task { @MainActor in await self?.refresh(mine) }
        }
    }

    func refresh(_ mine: Int) async {
        guard mine == generation, let session else { return }
        items = await session.feed.items
        phase = await session.phase
        usage = await session.usage
    }

    func send() {
        let text = typing.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let session else { return }
        typing = ""
        let urgent = ["stop", "pause"].contains(text.lowercased())
        Task { await session.steer(text, urgent: urgent) }
    }

    func tap(_ question: Int, _ option: String) {
        guard let session else { return }
        Task { await session.answer(question: question, with: option) }
    }

    func stop() {
        guard let session else { return }
        generation += 1
        Task { await session.stop() }
        self.session = nil
        phase = .idle
    }
}
