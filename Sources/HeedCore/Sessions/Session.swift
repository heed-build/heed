import Foundation

/// A repository, always under an org or a personal account.
public struct Repo: Hashable, Sendable, Codable {
    public var org: String
    public var name: String

    public init(org: String, name: String) {
        self.org = org
        self.name = name
    }

    public var slug: String { "\(org)/\(name)" }
}

/// A pull request, identified across repos.
public struct PullRef: Hashable, Sendable, Codable, CustomStringConvertible {
    public var repo: Repo
    public var number: Int

    public init(repo: Repo, number: Int) {
        self.repo = repo
        self.number = number
    }

    /// `https://github.com/org/name/pull/123` (with or without a trailing path).
    public init?(url: String) {
        let parts = url.split(separator: "/").map(String.init)
        guard let pull = parts.firstIndex(of: "pull"), pull >= 2, pull + 1 < parts.count,
              let number = Int(parts[pull + 1].prefix { $0.isNumber })
        else { return nil }
        self.init(repo: Repo(org: parts[pull - 2], name: parts[pull - 1]), number: number)
    }

    public var description: String { "\(repo.slug)#\(number)" }
    public var url: String { "https://github.com/\(repo.slug)/pull/\(number)" }
}

/// A chat's folder: an empty one heed made for it (scratch), or one you picked (folder).
public struct ChatFolder: Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable, CaseIterable {
        /// A new empty folder per chat, under the chats root; heed may remove it once the chat is long closed.
        case scratch
        /// A folder you picked; heed never removes it.
        case folder
    }

    public var kind: Kind
    /// Where the agent runs: on this Mac, or on the session's host.
    public var path: String

    public init(_ kind: Kind, path: String) {
        self.kind = kind
        self.path = path
    }
}

/// Where a session works: in worktrees of its repos, or, for a chat, in a folder with no repo or branch.
public enum Workspace: Hashable, Sendable {
    case worktrees
    case chat(ChatFolder)
}

/// One task: a prompt, its worktrees (possibly across repos), terminals, the agent's own session id, tracked PRs.
/// Heed keeps only this record; the agent owns its transcript. A chat is a session without repos: it runs in a folder.
public struct Session: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var title: String
    public var prompt: String
    public var repos: [Repo]
    public var branch: String
    public var agent: String
    /// The agent's own session id, captured from its start hook.
    public var agentSessionID: String?
    public var state: ObservedState
    /// What the agent is up to, in a few words ("running tests", "wants to run dotnet publish").
    public var activity: String
    public var trackedPRs: [PullRef]
    public var pinned: Bool
    public var parked: Bool
    public var lastActivity: Date
    public var createdAt: Date
    /// What happened, coarsely: started, PRs, resumed, ended. Kept with the session and in history; capped.
    public var timeline: [TimelineEvent]
    /// Every branch its worktrees have been on, `branch` first: work that goes on after a merge, on a new branch in
    /// the same worktree, still belongs to the session (its PRs are matched against all of them).
    public var branches: [String]
    /// Its worktrees, by path, so they stay its own when their branch changes.
    public var worktreePaths: [String]
    /// PRs taken off it by hand (`pr.untrack`), so no rule adds them back.
    public var untrackedPRs: [PullRef]
    /// The host it runs on (`[hosts.<name>]`); nil for this Mac.
    public var host: String?
    /// Issues linked by hand (`heed issue add`, `:issue.add`); its prompt's and its PRs' closing references are added
    /// when shown (`IssueLinks.issues`).
    public var issues: [IssueRef]
    /// Issues taken off by hand (`:issue.remove`), so no reference shows them again.
    public var hiddenIssues: [IssueRef]
    /// Your notes on its diff while it has no PR to put them on (`SessionNotes`).
    public var notes: [FeedbackItem]
    /// The agent's latest model and what it used, as its hooks report; nil until they report any.
    public var usage: AgentUsage?
    /// What its agent said last (`LastMessage`, capped), from its turn's end; nil until an agent sends one (gemini
    /// never does).
    public var lastMessage: String?
    /// Worktrees of `repos`, or a chat's folder.
    public var workspace: Workspace = .worktrees
    /// What the work is (feat, fix, …); nil for a chat, and for sessions started before kinds.
    public var kind: WorkKind?
    /// When you last touched it: typed in it, opened it or answered it (not the agent's own activity); nil before
    /// heed recorded it, which reads as when it started.
    public var lastTouched: Date?
    /// Where it started, when that was somewhere heed does not trust (`ExternalGate`): work from, or linked to, an
    /// external contributor. Reopening it, making its worktree again and resuming it hold back the same setup its
    /// first start held back. Nil for every other session, and for those recorded before heed kept it.
    public var origin: SessionOrigin?
    /// Its work was handed over to another agent in a new session, or it took work over from one (`Handover`): the
    /// link, kept on both sessions.
    public var handover: HandoverLink?

    /// When you last touched it, or when it started.
    public var touched: Date { lastTouched ?? createdAt }

    /// Whether this is `old` with only what its agent is doing changed: its activity line, when it last did
    /// something, and the reason or source of a state that stayed the same (the next tool of a working turn). Such a
    /// change moves no group, PR, title or turn, so what watches for those need not look.
    public func changedOnlyActivity(from old: Session) -> Bool {
        guard id == old.id, state.state == old.state.state else { return false }
        var same = old
        same.activity = activity
        same.lastActivity = lastActivity
        same.state = state
        return same == self
    }

    /// Who gave it its title (`SessionNaming`): the prompt until heed names it, then heed, or you.
    public var titleBy: TitleSource = .prompt
    /// False after heed renames it, until the cursor has been on it: the row says it has a new name.
    public var titleSeen = true
    /// How often heed has named it (`SessionNaming.perSession` at most).
    public var namings = 0
    /// Its agent pane sends hook messages heed does not take (`Unheard`); nil while heed hears it. Not kept: the next
    /// message after a relaunch says it again.
    public var unheard: Unheard?

    /// Its constant two-letter id (`SessionIDs`), the handle HINT and `:go` use: assigned when it starts, kept
    /// through renames, regrouping and restarts. Nil only before `SessionIDs` has given it one.
    public var shortID: String?

    /// The chat's folder; nil for a session in worktrees.
    public var chat: ChatFolder? {
        if case let .chat(folder) = workspace { folder } else { nil }
    }

    public var isChat: Bool { chat != nil }

    /// Where its agent starts: a chat's folder, else its first worktree (nil before it has one).
    public var directory: String? { chat?.path ?? worktreePaths.first }

    /// The repos it works in (its worktrees), then those of PRs it opened elsewhere.
    public var involvedRepos: [Repo] {
        var result = repos
        for ref in trackedPRs where !result.contains(ref.repo) {
            result.append(ref.repo)
        }
        return result
    }

    /// The repo to show for it, never nothing for work in worktrees: its first repo, else the repo of a PR it tracks,
    /// else
    /// the folder of its first worktree (an `org` of `local`: a repo heed has no record of), else its branch. A chat
    /// has none: it shows its folder.
    public var placeRepo: Repo? {
        if chat != nil { return nil }
        if let first = involvedRepos.first { return first }
        let folder = worktreePaths.lazy.map { ($0 as NSString).lastPathComponent }.first { !$0.isEmpty }
        if let name = folder ?? (branch.isEmpty ? nil : branch) { return Repo(org: "local", name: name) }
        return nil
    }

    public init(
        id: String = UUID().uuidString.lowercased(), title: String, prompt: String = "", repos: [Repo], branch: String,
        agent: String, agentSessionID: String? = nil, state: ObservedState, activity: String = "",
        trackedPRs: [PullRef] = [], pinned: Bool = false, parked: Bool = false, lastActivity: Date = Clock.now,
        createdAt: Date? = nil, timeline: [TimelineEvent] = [], workspace: Workspace = .worktrees
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.repos = repos
        self.branch = branch
        self.agent = agent
        self.agentSessionID = agentSessionID
        self.state = state
        self.activity = activity
        self.trackedPRs = trackedPRs
        self.pinned = pinned
        self.parked = parked
        self.lastActivity = lastActivity
        self.createdAt = createdAt ?? lastActivity
        self.timeline = timeline
        self.workspace = workspace
        branches = workspace == .worktrees ? [branch] : []
        worktreePaths = []
        untrackedPRs = []
        issues = []
        hiddenIssues = []
        notes = []
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, prompt, repos, branch, agent, agentSessionID, state, activity, trackedPRs, pinned, parked,
             lastActivity, createdAt, timeline, branches, worktreePaths, untrackedPRs, host, issues, hiddenIssues,
             notes, usage, chat, lastMessage, kind, lastTouched, titleBy, titleSeen, namings, shortID, origin,
             handover
    }

    /// Sessions cached before branches were followed still load.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        prompt = try container.decode(String.self, forKey: .prompt)
        repos = try container.decode([Repo].self, forKey: .repos)
        branch = try container.decode(String.self, forKey: .branch)
        agent = try container.decode(String.self, forKey: .agent)
        agentSessionID = try container.decodeIfPresent(String.self, forKey: .agentSessionID)
        state = try container.decode(ObservedState.self, forKey: .state)
        activity = try container.decode(String.self, forKey: .activity)
        trackedPRs = try container.decode([PullRef].self, forKey: .trackedPRs)
        pinned = try container.decode(Bool.self, forKey: .pinned)
        parked = try container.decode(Bool.self, forKey: .parked)
        lastActivity = try container.decode(Date.self, forKey: .lastActivity)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        // Kept in the event log now (`EventLog`); read from caches that still have it, to move it there.
        timeline = try container.decodeIfPresent([TimelineEvent].self, forKey: .timeline) ?? []
        branches = try container.decodeIfPresent([String].self, forKey: .branches) ?? [branch]
        worktreePaths = try container.decodeIfPresent([String].self, forKey: .worktreePaths) ?? []
        untrackedPRs = try container.decodeIfPresent([PullRef].self, forKey: .untrackedPRs) ?? []
        host = try container.decodeIfPresent(String.self, forKey: .host)
        issues = try container.decodeIfPresent([IssueRef].self, forKey: .issues) ?? []
        hiddenIssues = try container.decodeIfPresent([IssueRef].self, forKey: .hiddenIssues) ?? []
        notes = try container.decodeIfPresent([FeedbackItem].self, forKey: .notes) ?? []
        usage = try container.decodeIfPresent(AgentUsage.self, forKey: .usage)
        lastMessage = try container.decodeIfPresent(String.self, forKey: .lastMessage)
        // A kind this build does not know (a newer heed's) reads as none rather than failing the session.
        kind = (try? container.decodeIfPresent(WorkKind.self, forKey: .kind)) ?? nil
        lastTouched = try container.decodeIfPresent(Date.self, forKey: .lastTouched)
        titleBy = (try? container.decodeIfPresent(TitleSource.self, forKey: .titleBy)) ?? .prompt
        titleSeen = try container.decodeIfPresent(Bool.self, forKey: .titleSeen) ?? true
        namings = try container.decodeIfPresent(Int.self, forKey: .namings) ?? 0
        shortID = try container.decodeIfPresent(String.self, forKey: .shortID)
        // A session from before heed kept it has none: it behaves as it did.
        origin = try container.decodeIfPresent(SessionOrigin.self, forKey: .origin)
        handover = try container.decodeIfPresent(HandoverLink.self, forKey: .handover)
        workspace = try container.decodeIfPresent(ChatFolder.self, forKey: .chat).map(Workspace.chat) ?? .worktrees
    }

    /// A chat keeps its folder under `chat`; a session in worktrees writes nothing for it, as before chats.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(prompt, forKey: .prompt)
        try container.encode(repos, forKey: .repos)
        try container.encode(branch, forKey: .branch)
        try container.encode(agent, forKey: .agent)
        try container.encodeIfPresent(agentSessionID, forKey: .agentSessionID)
        try container.encode(state, forKey: .state)
        try container.encode(activity, forKey: .activity)
        try container.encode(trackedPRs, forKey: .trackedPRs)
        try container.encode(pinned, forKey: .pinned)
        try container.encode(parked, forKey: .parked)
        try container.encode(lastActivity, forKey: .lastActivity)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(timeline, forKey: .timeline)
        try container.encode(branches, forKey: .branches)
        try container.encode(worktreePaths, forKey: .worktreePaths)
        try container.encode(untrackedPRs, forKey: .untrackedPRs)
        try container.encodeIfPresent(host, forKey: .host)
        try container.encode(issues, forKey: .issues)
        try container.encode(hiddenIssues, forKey: .hiddenIssues)
        try container.encode(notes, forKey: .notes)
        try container.encodeIfPresent(usage, forKey: .usage)
        try container.encodeIfPresent(lastMessage, forKey: .lastMessage)
        try container.encodeIfPresent(kind, forKey: .kind)
        try container.encodeIfPresent(lastTouched, forKey: .lastTouched)
        if titleBy != .prompt { try container.encode(titleBy, forKey: .titleBy) }
        if !titleSeen { try container.encode(titleSeen, forKey: .titleSeen) }
        if namings > 0 { try container.encode(namings, forKey: .namings) }
        try container.encodeIfPresent(shortID, forKey: .shortID)
        try container.encodeIfPresent(origin, forKey: .origin)
        try container.encodeIfPresent(handover, forKey: .handover)
        try container.encodeIfPresent(chat, forKey: .chat)
    }

    /// What the sidebar calls the session: its worktree's folder name (Start work names it after the task, the same
    /// as the branch), else its branch. The prompt-derived `title` stays for the title bar and the inspector. A chat
    /// has neither, so it goes by its title.
    public var worktreeName: String {
        if isChat { return title }
        return worktreePaths.first.map { ($0 as NSString).lastPathComponent } ?? branch
    }

    /// Whether a worktree is this session's: one it has by path, or (for sessions that predate paths) one on its
    /// first branch, in one of its repos.
    public func owns(_ worktree: Worktree) -> Bool {
        !isChat && worktree.location == location && repos.contains(worktree.repo)
            && (worktreePaths.contains(worktree.path) || worktree.branch == branch)
    }

    /// Where it runs.
    public var location: Location { host.map(Location.host) ?? .local }

    /// Tracks a PR unless it is already tracked or was untracked by hand; says why on the timeline. True when added.
    /// A chat tracks none: it has no branch for a PR to come from, and `:promote` is how one becomes work.
    @discardableResult
    public mutating func track(_ pull: PullRef, because reason: String, at date: Date = Clock.now) -> Bool {
        guard !isChat, !trackedPRs.contains(pull), !untrackedPRs.contains(pull) else { return false }
        trackedPRs.append(pull)
        record("tracking PR \(pull.repo.name)#\(pull.number) (\(reason))", at: date)
        return true
    }

    public static let timelineLimit = 50

    public mutating func record(_ text: String, at date: Date = Clock.now) {
        timeline.append(TimelineEvent(at: date, text: text))
        if timeline.count > Self.timelineLimit { timeline.removeFirst(timeline.count - Self.timelineLimit) }
    }
}

/// The sidebar's groups, in order. A session sits in exactly one.
public enum SessionGroup: String, CaseIterable, Sendable {
    case pinned = "Pinned"
    case needsYou = "Needs you"
    /// A PR of the session used its get-it-green rounds without a new approval.
    case stalled = "Stalled"
    case working = "Working"
    /// Heed is getting a PR of the session green or merged, and you have not typed in it since heed last acted.
    case watching = "Watching"
    /// Chats: no repo, no worktree. One that is asking or blocked is in Needs you instead, like any session.
    case chats = "Chats"
    case parked = "Parked"

    public static let maxPins = 9

    /// Pinned, then what needs you, then what you parked; then chats, which have no PRs for the pilot; then stalled,
    /// then watching (heed is driving, the session is not yours); then the agent's state decides, working or parked.
    /// A session heed cannot hear (`Session.unheard`) has no state to decide by: what it last reported is stale, so
    /// it neither needs you nor is parked by it. Its pane is sending, so its agent runs: Working, where its row says
    /// so and how to reconnect it.
    public static func of(_ session: Session, pilot: SessionPilot = SessionPilot()) -> SessionGroup {
        let state: AgentState? = session.unheard == nil ? session.state.state : nil
        if session.pinned { return .pinned }
        if state?.needsYou == true || pilot.status?.needsYou == true || pilot.helperNeedsYou { return .needsYou }
        if session.parked { return .parked }
        if session.isChat { return .chats }
        if case .stalled = pilot.status { return .stalled }
        if pilot.acting, !pilot.yours { return .watching }
        if let state, [.done, .idle, .exited].contains(state) { return .parked }
        return .working
    }
}

/// The session under the cursor, as the list last showed it: its group, and whether you had pinned or parked it.
public struct SessionHold: Equatable, Sendable {
    public let id: String
    public let group: SessionGroup
    public let pinned: Bool
    public let parked: Bool

    public init(id: String, group: SessionGroup, pinned: Bool = false, parked: Bool = false) {
        self.id = id
        self.group = group
        self.pinned = pinned
        self.parked = parked
    }
}

extension SessionGroup {
    /// The group of the session under the cursor: a move the pilot causes (into or out of Watching or Stalled) waits
    /// until the cursor leaves it; what you do yourself (pin, park) and what needs you show at once.
    static func held(_ held: SessionGroup, natural: SessionGroup) -> SessionGroup {
        let pilot: Set<SessionGroup> = [.watching, .stalled]
        guard held != natural, pilot.contains(held) || pilot.contains(natural),
              ![held, natural].contains(.pinned), natural != .needsYou
        else { return natural }
        return held
    }
}

/// What the pilot says about a session, for its group: its most urgent PR state, whether heed is acting on any of its
/// PRs, and whether you typed in it since heed last did something there.
public struct SessionPilot: Equatable, Sendable {
    public var status: PilotStatus?
    public var acting: Bool
    public var yours: Bool
    /// A helper tab of the session (`send_to = "tab"`) is asking or blocked: waiting on you.
    public var helperNeedsYou: Bool

    public init(status: PilotStatus? = nil, acting: Bool = false, yours: Bool = false, helperNeedsYou: Bool = false) {
        self.status = status
        self.acting = acting
        self.yours = yours
        self.helperNeedsYou = helperNeedsYou
    }

    /// Yours: you typed in the session after heed's last action on any of its PRs.
    public static func yours(lastTyped: Date?, lastAction: Date?) -> Bool {
        guard let lastTyped else { return false }
        guard let lastAction else { return true }
        return lastTyped > lastAction
    }
}

/// The sessions as the sidebar lists them: grouped, in a stable order, so `j`/`k` and counts walk the list you see.
public struct SessionList: Sendable {
    public struct Section: Sendable {
        public enum Header: Hashable, Sendable {
            /// One of the status groups (all of them when grouping by status; Chats, the sessions with no repo,
            /// otherwise).
            case status(SessionGroup)
            case repo(Repo)
            /// The goal's title; nil for the sessions that serve none.
            case goal(String?)
            /// No grouping: everything else, in one list.
            case all
            /// Done with (`CloseReadiness`): at the bottom, whatever the grouping, for you to close.
            case canClose
        }

        public let header: Header
        public let sessions: [Session]
        /// Folded by you (`sessions.fold`): its header shows, its rows do not, and `ordered` leaves them out.
        public let collapsed: Bool
        /// How many of its sessions need you: a repo or goal header shows a lit dot for them, since nothing is lifted
        /// out of its group.
        public let needing: Int
        /// How many of those are blocked on a permission (the rest ask): a folded header turns amber for them.
        public let blocked: Int

        public init(
            header: Header, sessions: [Session], collapsed: Bool = false, needing: Int = 0, blocked: Int = 0
        ) {
            self.header = header
            self.sessions = sessions
            self.collapsed = collapsed
            self.needing = needing
            self.blocked = blocked
        }

        /// Whether the header can fold. Every group does, Pinned and Needs you too: `'1` and `ga` open a folded group
        /// to reach their row. A list with no grouping has no header at all.
        public var foldable: Bool {
            switch header {
            case .status, .repo, .goal, .canClose: true
            case .all: false
            }
        }

        /// The status group of a status section; nil for a repo or the whole list.
        public var group: SessionGroup? { if case let .status(group) = header { group } else { nil } }

        /// A stable identity for the section, for the view's list.
        public var id: String {
            switch header {
            case let .status(group): "status:\(group.rawValue)"
            case let .repo(repo): "repo:\(repo.slug)"
            case let .goal(title): "goal:\(title ?? "")"
            case .all: "all"
            case .canClose: "can-close"
            }
        }
    }

    public let sections: [Section]
    /// Every session in display order; the rows of a folded section are left out.
    public let ordered: [Session]
    /// Every session in display order, the folded sections' too: the pin keys and `ga` reach what is folded.
    public let everyone: [Session]
    /// Each session's status group, whichever section it is shown in: its row draws by it (Watching compact, heed's
    /// label in Watching and Stalled, Parked quiet when grouped by something else).
    public let groups: [String: SessionGroup]
    public let view: SessionsView

    /// `pilot` says what the pilot knows of each session. `hold` keeps one session (the one under the cursor) in the
    /// group it had while the pilot would move it; pinning or parking it moves it at once. `view` groups and sorts;
    /// `size` says how many lines a session changed, for sorting by size.
    public init(
        _ sessions: [Session], pilot: (Session) -> SessionPilot = { _ in SessionPilot() }, hold: SessionHold? = nil,
        view: SessionsView = .standard,
        size: (Session) -> Int = { _ in 0 }, closable: (Session) -> Bool = { _ in false },
        folded: Set<String> = [], goal: (Session) -> String? = { _ in nil }
    ) {
        var groups: [String: SessionGroup] = [:]
        for session in sessions {
            let natural = SessionGroup.of(session, pilot: pilot(session))
            if let hold, hold.id == session.id, hold.pinned == session.pinned, hold.parked == session.parked {
                groups[session.id] = SessionGroup.held(hold.group, natural: natural)
            } else {
                groups[session.id] = natural
            }
        }
        // Each size once: the sort compares it many times.
        var sizes: [String: Int] = [:]
        if view.sort == .size {
            for session in sessions where sizes[session.id] == nil {
                sizes[session.id] = size(session)
            }
        }
        // Grouped by repo, the sessions in every group are the ones you used last first, and the sort only orders the
        // groups (recent or by name); the sort applies to the list itself when it is not grouped by repo. Created
        // orders the sessions too (newest first), so it reverses them as well.
        let byRepo = view.grouping == .repo
        let byCreated = byRepo && view.sort == .started
        var all = Self.sorted(
            sessions, by: byRepo && !byCreated ? .touched : view.sort, groups: groups, size: { sizes[$0.id] ?? 0 }
        )
        if view.reverse, !byRepo || byCreated { all.reverse() }
        // What is done with leaves its group for the band at the bottom; what is pinned or needs you never does.
        let done = all.filter { ![.pinned, .needsYou].contains(groups[$0.id]) && closable($0) }
        let doneIDs = Set(done.map(\.id))
        let sorted = doneIDs.isEmpty ? all : all.filter { !doneIDs.contains($0.id) }
        var sections: [Section] = []
        if view.grouping == .status {
            for group in SessionGroup.allCases {
                let members = sorted.filter { groups[$0.id] == group }
                if !members.isEmpty { sections.append(Section(header: .status(group), sessions: members)) }
            }
        } else {
            // Grouped by where the work is, not by its state: nothing is hoisted out of its group, pinned or needing
            // you.
            // The row's own lit state carries that, and the header counts it (`Section.needing`), so a folded group
            // still signals. Only the status grouping, whose groups are states, has a Pinned and a Needs you group.
            let rest = sorted
            var order: [Section.Header] = []
            var members: [Section.Header: [Session]] = [:]
            for session in rest {
                let header: Section.Header = switch view.grouping {
                case .repo: session.involvedRepos.first.map(Section.Header.repo) ?? .status(.chats)
                case .goal: .goal(goal(session))
                case .none, .status: .all
                }
                if members[header] == nil { order.append(header) }
                members[header, default: []].append(session)
            }
            // Each group where its first live session comes in the sort, groups of only parked work after them, and
            // chats last. Parked sessions go after the live ones in their group.
            let last: Set<Section.Header> = [.status(.chats), .goal(nil)]
            var firstLive: [Section.Header: Int] = [:]
            var restIndex: [String: Int] = [:]
            for (index, session) in rest.enumerated() where restIndex[session.id] == nil {
                restIndex[session.id] = index
            }
            for header in order {
                if let index = members[header]?.firstIndex(where: { groups[$0.id] != .parked }) {
                    firstLive[header] = restIndex[members[header]![index].id]
                }
            }
            var live = order.filter { firstLive[$0] != nil }.sorted { firstLive[$0]! < firstLive[$1]! }
            var parkedOnly = order.filter { !live.contains($0) }
            if byRepo {
                if view.sort == .name {
                    func byName(_ lhs: Section.Header, _ rhs: Section.Header) -> Bool {
                        Self.repoName(lhs).localizedCaseInsensitiveCompare(Self.repoName(rhs)) == .orderedAscending
                    }
                    live.sort(by: byName)
                    parkedOnly.sort(by: byName)
                }
                if view.reverse, !byCreated { live.reverse(); parkedOnly.reverse() }
            }
            let byLiveFirst = live + parkedOnly
            for header in byLiveFirst.filter({ !last.contains($0) }) + byLiveFirst.filter(last.contains) {
                let shown = members[header] ?? []
                let live = shown.filter { groups[$0.id] != .parked }
                sections.append(Section(
                    header: header, sessions: live + shown.filter { groups[$0.id] == .parked },
                    needing: shown.count { groups[$0.id] == .needsYou },
                    blocked: shown.count { groups[$0.id] == .needsYou && $0.state.state == .blocked }
                ))
            }
        }
        if !done.isEmpty { sections.append(Section(header: .canClose, sessions: done)) }
        // A folded section hides its rows, unless the cursor's session is in it: what you look at never disappears.
        self.sections = sections.map { section in
            guard section.foldable, folded.contains(section.id), hold.map({ held in
                !section.sessions.contains { $0.id == held.id }
            }) ?? true else { return section }
            return Section(
                header: section.header,
                sessions: section.sessions,
                collapsed: true,
                needing: section.needing,
                blocked: section.blocked
            )
        }
        ordered = self.sections.filter { !$0.collapsed }.flatMap(\.sessions)
        everyone = self.sections.flatMap(\.sessions)
        self.groups = groups
        self.view = view
        (positions, pinPositions) = Self.positions(ordered, everyone: everyone)
    }

    /// Each session's row in `ordered`, and each pinned one's place among the pins: the rows ask for theirs.
    private let positions: [String: Int]
    private let pinPositions: [String: Int]

    private static func positions(_ ordered: [Session], everyone: [Session]) -> ([String: Int], [String: Int]) {
        var rows: [String: Int] = [:], pins: [String: Int] = [:]
        rows.reserveCapacity(ordered.count)
        for (index, session) in ordered.enumerated() where rows[session.id] == nil {
            rows[session.id] = index
        }
        // A pin keeps its number while its group is folded.
        for session in everyone where session.pinned && pins[session.id] == nil {
            pins[session.id] = pins.count
        }
        return (rows, pins)
    }

    private static func repoName(_ header: Section.Header) -> String {
        if case let .repo(repo) = header { repo.name } else { "" }
    }

    /// The row of the session with this id, in `ordered`.
    public func index(of id: String) -> Int? { positions[id] }

    /// The place of the pinned session with this id among `pins` (0 is `'1`); nil when it is not pinned.
    public func pinIndex(of id: String) -> Int? { pinPositions[id] }

    /// `sessions` in `sort`'s order. Every sort is stable: sessions that tie keep the order they came in.
    static func sorted(
        _ sessions: [Session], by sort: SessionsView.Sort, groups: [String: SessionGroup],
        size: (Session) -> Int = { _ in 0 }
    ) -> [Session] {
        func stable(_ before: (Session, Session) -> Bool?) -> [Session] {
            sessions.enumerated().sorted { lhs, rhs in
                before(lhs.element, rhs.element) ?? (lhs.offset < rhs.offset)
            }.map(\.element)
        }
        func compare<Value: Comparable>(_ lhs: Value, _ rhs: Value, descending: Bool) -> Bool? {
            lhs == rhs ? nil : descending ? lhs > rhs : lhs < rhs
        }
        switch sort {
        case .attention:
            // Parked is an archive of what you set aside: the one you touched last is on top.
            // Live before parked keeps the order consistent; each group is listed on its own anyway.
            return stable { lhs, rhs in
                let left = groups[lhs.id] == .parked, right = groups[rhs.id] == .parked
                if left != right { return right }
                return left ? compare(lhs.lastActivity, rhs.lastActivity, descending: true) : nil
            }
        case .touched: return stable { compare($0.touched, $1.touched, descending: true) }
        case .idle: return stable { compare($0.touched, $1.touched, descending: false) }
        case .started: return stable { compare($0.createdAt, $1.createdAt, descending: true) }
        case .size: return stable { compare(size($0), size($1), descending: true) }
        case .name:
            return stable { lhs, rhs in
                let order = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
                return order == .orderedSame ? nil : order == .orderedAscending
            }
        }
    }

    /// The status group a session is in, whichever section shows it.
    public func group(of id: String) -> SessionGroup? { groups[id] }

    /// The pinned sessions in pin order, for `'1`..`'9`.
    public var pins: [Session] { everyone.filter(\.pinned) }

    /// Vim-style relative numbers: the cursor row shows its absolute position (1-based), the others their distance.
    public func lineNumber(of index: Int, cursor: Int) -> Int {
        index == cursor ? index + 1 : abs(index - cursor)
    }

    /// The next session after `cursor` that needs you (blocked or asking), wrapping around. For `ga`.
    public func nextNeedingYou(after cursor: Int) -> Int? {
        guard !ordered.isEmpty else { return nil }
        for step in 1 ... ordered.count {
            let index = (cursor + step) % ordered.count
            if ordered[index].state.state.needsYou { return index }
        }
        return nil
    }

    /// The folded section beside the one holding `id`, which `}` (forward) and `{` (back, from a section's first row)
    /// open on the way, so no group is out of the keys' reach.
    public func foldedNeighbour(of id: String, forward: Bool) -> Section? {
        guard let at = sections.firstIndex(where: { $0.sessions.contains { $0.id == id } }) else { return nil }
        if !forward, sections[at].sessions.first?.id != id { return nil }
        let next = forward ? at + 1 : at - 1
        return sections.indices.contains(next) && sections[next].collapsed ? sections[next] : nil
    }

    /// The first session that needs you in a folded group: what `ga` opens when no visible row does.
    public var foldedNeedingYou: Session? {
        sections.filter(\.collapsed).flatMap(\.sessions).first { $0.state.state.needsYou }
    }
}

public struct TimelineEvent: Hashable, Sendable, Codable {
    public var at: Date
    public var text: String

    public init(at: Date, text: String) {
        self.at = at
        self.text = text
    }
}

/// How a session ended, for history.
public enum Outcome: String, Hashable, Sendable, Codable, CaseIterable {
    case merged, closed, abandoned
    case cleanedUp = "cleaned up"
    /// A chat that became work (`chat.promote`): its timeline names the session it became.
    case promoted

    /// History's outcome filter after `history.outcome`: the next one after `current` (nil is All), or the one `words`
    /// name (`all` is All; `cleaned up`, `cleaned-up` and `cleanedup` the same). A name that is none keeps `current`.
    public static func filter(after current: Outcome?, named words: [String]) -> Outcome? {
        guard !words.isEmpty else {
            let all: [Outcome?] = [nil] + allCases
            let index = all.firstIndex(of: current) ?? 0
            return all[(index + 1) % all.count]
        }
        let key = words.joined().lowercased().filter(\.isLetter)
        if key == "all" { return nil }
        return allCases.first { $0.rawValue.filter(\.isLetter) == key } ?? current
    }
}

/// A session that is no longer active: kept for search, reopening and starting again from its prompt.
public struct HistoryEntry: Identifiable, Hashable, Sendable, Codable {
    public var id: String { session.id }
    public var session: Session
    public var closedAt: Date
    public var outcome: Outcome

    public init(session: Session, closedAt: Date, outcome: Outcome) {
        self.session = session
        self.closedAt = closedAt
        self.outcome = outcome
    }

    public var duration: TimeInterval { closedAt.timeIntervalSince(session.createdAt) }

    /// The outcome when a session is closed by hand, before GitHub knows better (step 6 refines it from PR state). A
    /// chat had no work to abandon: it is closed.
    public static func outcome(closing session: Session) -> Outcome {
        session.trackedPRs.isEmpty && !session.isChat ? .abandoned : .closed
    }
}
