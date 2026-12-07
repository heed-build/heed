import Foundation

/// What the running goal's dock says for each state: its tab (the goal's first word and its state, with the mark that
/// fits: the working glyph while it runs, an amber dot for what needs you or has stalled, a red one for a failed goal)
/// and its buttons. A running, stalled, paused or needs-you goal has the four it acts with; a done goal has GOAL.md; a
/// failed one has what gets it going again (Restart the lead, Use a terminal lead, or Start a follow-up when the lead
/// is
/// fine) and GOAL.md, the same buttons the Lead page's message offers. Pure, so every state has a test.
public enum GoalDockPlan {
    public static func tab(name: String, phase: GoalPhase) -> DockTab {
        let mark: DockTab.Mark = switch phase {
        case .running: .working
        case .failed: .lit(.fail)
        case .needsYou, .stalled: .lit(.block)
        default: .none
        }
        return DockTab(text: "\(name) · \(phase.title)", mark: mark)
    }

    public static func actions(phase: GoalPhase, notice: GoalStateNotice?) -> [DockAction] {
        let scope = "goallead"
        switch phase {
        case .done:
            return [DockAction("GOAL.md", glyph: "doc.text", command: "goal.doc", scope: scope)]
        case .failed:
            let from = (notice?.actions ?? []).compactMap { action -> DockAction? in
                switch action.command {
                case "lead.restart":
                    DockAction(
                        "Restart",
                        glyph: "arrow.clockwise",
                        command: action.command,
                        help: "Restart the lead from its saved chat",
                        scope: scope
                    )
                case "lead.terminal":
                    DockAction("Terminal", glyph: "terminal", command: action.command, scope: scope)
                case "swarm.followup":
                    DockAction("Start a follow-up", glyph: "plus", command: action.command, scope: scope)
                default: nil
                }
            }
            return from + [DockAction("GOAL.md", glyph: "doc.text", command: "goal.doc", scope: scope)]
        default:
            let paused = phase == .paused
            return [
                DockAction("Add a task", glyph: "plus", command: "swarm.task.add", scope: scope),
                DockAction("Change pace", glyph: "speedometer", command: "lead.pace", scope: scope),
                DockAction("GOAL.md", glyph: "doc.text", command: "goal.doc", scope: scope),
                DockAction(
                    paused ? "Resume" : "Pause", glyph: paused ? "play.fill" : "pause.fill", command: "swarm.pause",
                    scope: scope
                ),
            ]
        }
    }
}
