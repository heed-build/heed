import Foundation

/// The picker `session.handover` opens: the agents to hand over to (those that cannot start listed with why), a note,
/// and what ↩, p and y do on the one under the cursor. Pure state; the app draws it and acts on its outcomes.
public struct HandoverForm: Equatable, Sendable {
    public enum Focus: Equatable, Sendable { case agents, note }

    public enum Outcome: Equatable, Sendable {
        case handled
        case cancel
        /// ↩: start `agent` on the brief, with `note`.
        case start(agent: String, note: String)
        /// p: show the brief as it would be sent to `agent`.
        case preview(agent: String, note: String)
        /// y: copy the brief for `agent`.
        case copy(agent: String, note: String)
        /// Nothing happens, and why (the agent under the cursor cannot start).
        case refused(String)
    }

    public let sessionID: String
    public let from: String
    public let title: String
    public let choices: [HandoverChoice]
    public private(set) var cursor = 0
    public private(set) var note = EditableText("")
    public private(set) var focus = Focus.agents

    /// `preferred`: the agent the cursor starts on (the offer's), when it is in the list.
    public init(
        sessionID: String,
        from: String,
        title: String,
        choices: [HandoverChoice],
        preferred: String? = nil,
        note: String = ""
    ) {
        self.sessionID = sessionID
        self.from = from
        self.title = title
        self.choices = choices
        self.note = EditableText(note)
        cursor = preferred.flatMap { name in choices.firstIndex { $0.agent == name && $0.available } } ?? 0
    }

    public var current: HandoverChoice? { choices.indices.contains(cursor) ? choices[cursor] : nil }
    public var noteText: String { note.text }
    public var noteInput: EditableText { note }

    /// Moves the cursor onto `agent`, and says whether it was there.
    @discardableResult
    public mutating func move(to agent: String) -> Bool {
        guard let index = choices.firstIndex(where: { $0.agent == agent }) else { return false }
        cursor = index
        return true
    }

    public mutating func handle(_ stroke: KeyStroke) -> Outcome {
        switch focus {
        case .agents: handleAgents(stroke)
        case .note: handleNote(stroke)
        }
    }

    private mutating func handleAgents(_ stroke: KeyStroke) -> Outcome {
        switch stroke {
        case .escape, KeyStroke("q"):
            return .cancel
        case KeyStroke("j"), KeyStroke("Down"), KeyStroke("n", .control), KeyStroke("j", .control):
            cursor = min(cursor + 1, max(choices.count - 1, 0))
        case KeyStroke("k"), KeyStroke("Up"), KeyStroke("p", .control), KeyStroke("k", .control):
            cursor = max(cursor - 1, 0)
        case KeyStroke("Tab"), KeyStroke("i"), KeyStroke("a"):
            focus = .note
        case KeyStroke("CR"):
            return act { .start(agent: $0, note: $1) }
        case KeyStroke("p"):
            return act(needsAgent: false) { .preview(agent: $0, note: $1) }
        case KeyStroke("y"):
            return act(needsAgent: false) { .copy(agent: $0, note: $1) }
        default:
            break
        }
        return .handled
    }

    private mutating func handleNote(_ stroke: KeyStroke) -> Outcome {
        switch stroke {
        case .escape, KeyStroke("Tab"):
            focus = .agents
        case KeyStroke("CR"):
            return act { .start(agent: $0, note: $1) }
        default:
            _ = note.handle(stroke)
        }
        return .handled
    }

    /// Pasted text goes into the note.
    public mutating func paste(_ text: String) {
        note.paste(text.replacingOccurrences(of: "\n", with: " "))
        focus = .note
    }

    /// `needsAgent`: false for the brief's preview and copy, which name an agent but start nothing, so an agent that
    /// cannot start still gets one (to paste into it by hand).
    private func act(needsAgent: Bool = true, _ outcome: (String, String) -> Outcome) -> Outcome {
        guard let choice = current else { return .refused("no agent to hand over to") }
        guard choice.available || !needsAgent
        else { return .refused("\(choice.agent): \(choice.note ?? "not available")") }
        return outcome(choice.agent, note.text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
