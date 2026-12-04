import Foundation
import HeedCore
import Observation

/// What the app holds for "Undoes a decision": the call-out each session shows in the right rail, and what was last
/// looked at so a session whose paths did not change is not looked at again. The decisions, the limits and the answers
/// live in the recall index (`UndoesDecision`); this is what the views read.
@MainActor @Observable
final class UndoesModel {
    /// The call-out of each session, by session id.
    private(set) var flags: [String: UndoesFlag] = [:]
    /// The sessions whose call-out shows the decision in full (Open).
    private(set) var opened: Set<String> = []
    /// The paths each session was last looked at with, and the sessions being looked at now.
    @ObservationIgnored private var seen: [String: Set<String>] = [:]
    @ObservationIgnored private var looking: Set<String> = []

    func flag(for session: String) -> UndoesFlag? { flags[session] }

    func show(_ flag: UndoesFlag) {
        if flags[flag.session] != flag { flags[flag.session] = flag }
    }

    func clear(_ session: String) {
        if flags[session] != nil { flags[session] = nil }
        opened.remove(session)
    }

    func toggleOpen(_ session: String) {
        if opened.contains(session) { opened.remove(session) } else { opened.insert(session) }
    }

    /// Whether the session's changed paths are not the ones it was last looked at with, and none is under way.
    func needsLook(_ session: String, paths: Set<String>) -> Bool {
        !looking.contains(session) && seen[session] != paths
    }

    func begin(_ session: String, paths: Set<String>) {
        looking.insert(session)
        seen[session] = paths
    }

    func finish(_ session: String) { looking.remove(session) }
}
