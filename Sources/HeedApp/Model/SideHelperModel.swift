import Foundation
import HeedCore
import Observation

/// The Helpers card's state and the temporary pane beside the terminal: what each session has left (read in the
/// background, so the card draws at once from the last reading), which helpers you hid per session, the pane
/// that is open (one at a time) and its conversation with a helper over ACP. The domain is HeedCore's
/// (`SideLooseEnds`, `LooseEndsTalk`, `HelperCard`).
@MainActor
@Observable
final class SideHelperModel {
    /// A pane beside the terminal, for one session.
    struct Pane {
        var session: String
        var talk: LooseEndsTalk
        /// What you are typing to the helper; nil when the field is not taking keys.
        var typing: String?
        /// The message could not be sent: why. The pane stays, so no decision is lost.
        var notSent: String?
        /// Sending is under way.
        var sending = false
    }

    /// What each session has left, by session id: the last reading.
    var looseEnds: [String: [SideLooseEnd]] = [:]
    var pane: Pane?
    /// The helpers you said never to show, by session id.
    var hidden: [String: Set<SideHelper>] = [:] {
        didSet { if persists { save() } }
    }

    /// Sessions whose merged PRs are shown, not folded into a count.
    var mergedOpen: Set<String> = []
    /// The card's `⋯` menu is open.
    var menuOpen = false
    /// What is open inside the Sessions dock (`SessionsDock.Section`'s raw value); one list at a time.
    var dockOpen: String?
    /// The helper's ACP conversation for the open pane.
    var conversation: AgentConversation?

    @ObservationIgnored private var persists = false
    static let key = "sideHelpersHidden"

    /// Loads what was hidden, and keeps it from now on; never in the fake world.
    func load() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([String: Set<SideHelper>].self, from: data)
        {
            hidden = saved
        }
        persists = true
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(hidden) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    func hidden(for session: String) -> Set<SideHelper> { hidden[session] ?? [] }

    /// The pane is open for `session`.
    func isOpen(for session: String?) -> Bool { session != nil && pane?.session == session }

    /// Changes the open pane's talk.
    func edit(_ change: (inout LooseEndsTalk) -> Void) {
        guard var current = pane else { return }
        change(&current.talk)
        pane = current
    }
}
