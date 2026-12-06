import Foundation

/// The pages of a goal that has a plan or runs: the lead's chat, the board of agents and parts, and the plan. They are
/// a `ButtonGroup` in the header, not a strip of tabs; every other pane of a goal (GOAL.md, personas, evaluations) is a
/// command, not a tab.
public enum GoalSubPage: String, Hashable, Sendable, CaseIterable {
    case lead, board, plan

    public var title: String {
        switch self {
        case .lead: "Lead"
        case .board: "Board"
        case .plan: "Plan"
        }
    }

    /// The command that opens it.
    public var command: String {
        switch self {
        case .lead: "goal.lead"
        case .board: "goal.board"
        case .plan: "goal.swarm"
        }
    }
}

/// The right of the running goal's header: the state, how many agents work, how long it has run, and what waits for
/// you.
public struct GoalHeaderStatus: Hashable, Sendable {
    public var phase: GoalPhase
    public var agents: Int
    /// Since the work started; nil before it did.
    public var elapsed: TimeInterval?
    /// Questions, proposals and approvals that wait for you.
    public var needYou: Int

    public init(phase: GoalPhase, agents: Int, elapsed: TimeInterval?, needYou: Int) {
        self.phase = phase
        self.agents = agents
        self.elapsed = elapsed
        self.needYou = needYou
    }

    /// `running · 3 agents · 7h`: the word, then what is at work and for how long. A phase with nobody at work leaves
    /// the agents out.
    public var text: String {
        var words = [phase == .needsYou ? "running" : phase.title]
        if agents > 0,
           phase == .running || phase == .needsYou { words.append(agents == 1 ? "1 agent" : "\(agents) agents") }
        if let elapsed { words.append(Self.duration(elapsed)) }
        return words.joined(separator: " · ")
    }

    /// `7h 40m`, `40m`, `2d 3h`: the two biggest units.
    public static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(seconds, 0) / 60)
        if minutes < 60 { return "\(max(minutes, 1))m" }
        if minutes < 24 * 60 {
            let rest = minutes % 60
            return rest == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(rest)m"
        }
        let hours = (minutes % (24 * 60)) / 60
        return hours == 0 ? "\(minutes / (24 * 60))d" : "\(minutes / (24 * 60))d \(hours)h"
    }

    /// The chip's words, when something waits: `1 needs you`, `3 need you`.
    public var chip: String? {
        needYou > 0 ? (needYou == 1 ? "1 needs you" : "\(needYou) need you") : nil
    }
}

/// What the Lead page says instead of a chat when the goal is not simply running: why it stalled or failed and what
/// to do, that it is paused, or that it is done. The words are heed's (the lead may add its own above); each action is
/// a named command.
public struct GoalStateNotice: Hashable, Sendable {
    public struct Action: Hashable, Sendable, Identifiable {
        public var label: String
        public var command: String
        public var arguments: [String] = []
        /// The one deep-green button.
        public var primary = false
        public var id: String { command + arguments.joined(separator: " ") + label }
    }

    public var phase: GoalPhase
    public var title: String
    public var message: String
    public var actions: [Action]

    /// The notice for `phase`, or nil when the goal is running or needs you (the chat is the page then). `facts`: the
    /// glance line says why; `leadLost`: the lead is the cause; `stalledPart`: a part whose worker ended with no PR.
    public static func of(
        _ phase: GoalPhase, line: String, leadLost: Bool = false, stalledPart: String? = nil, summary: Bool = false
    ) -> GoalStateNotice? {
        switch phase {
        case .stalled:
            var actions: [Action] = []
            if let stalledPart {
                actions.append(Action(
                    label: "Retry the part", command: "swarm.task.retry", arguments: [stalledPart], primary: true
                ))
            }
            actions.append(Action(label: "Ask the lead what to do", command: "goal.lead"))
            actions.append(Action(label: "Pause the goal", command: "swarm.pause"))
            return GoalStateNotice(
                phase: phase, title: "Stalled",
                message: "Nothing has moved: \(line). I would look at the part that stopped first; retrying usually "
                    + "restarts the rest.",
                actions: actions
            )
        case .failed:
            var actions: [Action] = []
            if leadLost {
                actions.append(Action(label: "Restart the lead", command: "lead.restart", primary: true))
                actions.append(Action(label: "Use a terminal lead", command: "lead.terminal"))
            } else {
                actions.append(Action(label: "Start a follow-up", command: "swarm.followup", primary: true))
            }
            actions.append(Action(label: "Open GOAL.md", command: "goal.doc"))
            return GoalStateNotice(
                phase: phase, title: "Failed",
                message: leadLost
                    ? "The lead was lost and could not be brought back, with the done-when not met. The plan and "
                    + "every note are kept; a new lead picks up from them."
                    : "The goal stopped with the done-when not met (\(line)). The plan and every note are kept.",
                actions: actions
            )
        case .paused:
            return GoalStateNotice(
                phase: phase, title: "Paused",
                message: "Nothing new starts while it is paused. Parts at work finish what they are doing.",
                actions: [Action(label: "Resume", command: "swarm.pause", primary: true), Action(
                    label: "Open GOAL.md", command: "goal.doc"
                )]
            )
        case .done:
            return GoalStateNotice(
                phase: phase, title: "Done",
                message: "Every done-when line is met. The lead wrote what was built, what was decided and what is left.",
                actions: (summary ? [Action(label: "Open the summary", command: "goal.summary", primary: true)] : [])
                    + [Action(label: "Close the goal", command: "goal.archive", primary: !summary)]
            )
        case .planning, .running, .needsYou, .archived:
            return nil
        }
    }
}

/// The Board page's parts list: Working, Planned, Done, in that order, each part once.
public struct BoardGroups: Hashable, Sendable {
    public enum Group: String, Hashable, Sendable, CaseIterable {
        case working = "Working"
        case planned = "Planned"
        case done = "Done"
    }

    public var groups: [(group: Group, parts: [GoalRailModel.Part])]

    public static func == (a: Self, b: Self) -> Bool {
        a.groups.count == b.groups.count && zip(a.groups, b.groups).allSatisfy {
            $0.group == $1.group && $0.parts == $1.parts
        }
    }

    public func hash(into hasher: inout Hasher) {
        for entry in groups {
            hasher.combine(entry.group)
            hasher.combine(entry.parts)
        }
    }

    /// `parts` split by where they stand. A part with a PR open or merged but not done is still Working; a stalled
    /// one is Working too (it needs you, and it is in the lane). Empty groups are left out.
    public static func of(_ parts: [GoalRailModel.Part]) -> BoardGroups {
        func group(_ part: GoalRailModel.Part) -> Group {
            switch part.state {
            case .done: .done
            case .waiting, .ready, .paused: .planned
            case .working, .stalled, .pr, .green, .merged: .working
            }
        }
        return BoardGroups(groups: Group.allCases.compactMap { which in
            let parts = parts.filter { group($0) == which }
            return parts.isEmpty ? nil : (which, parts)
        })
    }
}

/// How one part reads in the hover popover and the board's tooltip.
public enum PartWords {
    /// `waits for 1, 2` / `no PR yet` / the reason heed gave.
    public static func waits(_ part: GoalRailModel.Part) -> String? {
        switch part.state {
        case .waiting, .ready:
            if !part.after.isEmpty { return "waits for \(part.after.joined(separator: ", "))" }
            return part.reason
        case .paused: return "paused by you"
        case .stalled: return part.reason ?? "its worker ended without a PR"
        default: return part.reason
        }
    }

    /// The state in a word for the outline.
    public static func state(_ part: GoalRailModel.Part) -> String {
        switch part.state {
        case .waiting: "waiting"
        case .ready: "ready"
        case .working: "working"
        case .paused: "paused"
        case .stalled: "stalled"
        case .pr: "PR open"
        case .green: "green"
        case .merged: "merged"
        case .done: "done"
        }
    }

    /// `~1.5 h` from minutes; nil when the plan gave none.
    public static func eta(minutes: Int?) -> String? {
        guard let minutes else { return nil }
        return minutes < 90 ? "~\(minutes) min" : String(format: "~%.1f h", Double(minutes) / 60)
    }
}
