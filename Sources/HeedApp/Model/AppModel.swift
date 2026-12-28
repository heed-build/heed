import AppKit
import HeedCore
import Network
import Observation

/// The app's views, switched with `g` keys (`gs`, `gb`, `gh`).
enum AppView: String, CaseIterable, Identifiable {
    case sessions, browse, goals, recall, watch, prs, history, log
    /// Browse's Worktrees tab (`browse.tab`): the old Repos view, drawn inside Browse under its tab, so no tab of its
    /// own.
    case repos
    /// Browse's How we work tab (`browse.tab notes`): the repo's notes for its agents, drawn inside Browse under its
    /// tab, so no tab of its own.
    case notes
    /// Insights' ledger (`history.ledger`): under Insights' tab, with History.
    case ledger
    /// Insights' dashboard (`history.dashboard`): where Insights' tab (`gh`) opens.
    case dashboard
    /// Insights' Mindmap (`history.mindmap`): under Insights' tab too.
    case mindmap
    /// Insights' standup reports (`history.standup`): under Insights' tab too.
    case standup
    /// Insights' OpenTelemetry (`history.telemetry`): the agents' own spans, under Insights' tab too.
    case telemetry
    /// Insights' Audit (`history.audit`): what heed and the agents did outside this Mac, and why.
    case audit
    /// A session's trace (`session.trace`), from its agent's OpenTelemetry: under Sessions' tab.
    case trace
    /// Autopilot's Can do (`autopilot.cando`): where Autopilot's tab (`gw`) opens. Autopilot's Now is `watch`.
    case autopilot
    /// Autopilot's Where (`autopilot.where`): repos by capability, Browse's Autopilot tab at the all-checkouts scope.
    case autopilotWhere = "where"
    /// A repo's Autopilot tab in Browse (`gw` with a repo picked): a row per capability.
    case autopilotRepo = "autopilotrepo"
    /// Autopilot's Done (`autopilot.done`): what heed did, by day.
    case autopilotDone = "done"

    var id: String { rawValue }

    /// The views the title bar lists. The PRs view is still there as `:prs`. The call log is Insights' Calls
    /// (`C` inside Insights, `:log` anywhere). History stands for Insights: its ledger, dashboard, Mindmap, standups,
    /// telemetry, audit and calls are tabs inside it.
    static var tabs: [AppView] {
        allCases
            .filter {
                ![
                    .log, .ledger, .dashboard, .mindmap, .standup, .telemetry, .audit, .trace, .prs, .autopilot,
                    .autopilotWhere, .autopilotRepo, .autopilotDone, .repos, .notes, .watch,
                ]
                .contains($0)
            }
    }

    /// The tab that is lit while this view shows.
    var tab: AppView {
        if HistoryPaneTabs.contains(rawValue) { return .history }
        if self == .trace { return .sessions }
        if self == .repos || self == .notes { return .browse }
        if isAutopilot { return .browse }
        return self
    }

    /// One of Autopilot's views, all drawn inside Browse: a repo's tab, Where, Can do, Now (`watch`) or Done.
    var isAutopilot: Bool { [.autopilot, .autopilotWhere, .autopilotRepo, .watch, .autopilotDone].contains(self) }

    /// Browse's Autopilot tab: a repo's rows, the all-checkouts matrix, or the capabilities' explainer.
    var isAutopilotTab: Bool { [.autopilot, .autopilotWhere, .autopilotRepo].contains(self) }

    /// What the title bar calls it: History's tab is the whole of Insights.
    var tabTitle: String {
        switch self {
        case .history: HistoryPaneTabs.area
        default: title
        }
    }

    /// What a click on its title-bar tab runs: Insights opens on its dashboard.
    var tabCommand: String {
        switch self {
        case .history: "view.insights"
        default: command
        }
    }

    var title: String {
        switch self {
        case .sessions: "Sessions"
        case .browse: "Browse"
        case .goals: "Goals"
        case .recall: "Recall"
        case .prs: "PRs"
        case .watch: "Now"
        case .autopilot: "Can do"
        case .autopilotWhere: "Where"
        case .autopilotRepo: "Autopilot"
        case .autopilotDone: "Done"
        case .repos: "Worktrees"
        case .notes: "How we work"
        case .history: "History"
        case .log: "Calls"
        case .ledger: "Ledger"
        case .dashboard: "Dashboard"
        case .mindmap: "Mindmap"
        case .standup: "Standup"
        case .telemetry: "OpenTelemetry"
        case .audit: "Audit"
        case .trace: "Trace"
        }
    }

    /// The command that switches to this view; its key comes from the live keymap.
    var command: String {
        switch self {
        case .ledger: "history.ledger"
        case .dashboard: "history.dashboard"
        case .mindmap: "history.mindmap"
        case .standup: "history.standup"
        case .telemetry: "history.telemetry"
        case .audit: "history.audit"
        case .trace: "session.trace"
        case .autopilot: "autopilot.cando"
        case .autopilotWhere: "autopilot.where"
        case .autopilotRepo: "view.autopilot"
        case .watch: "autopilot.now"
        case .autopilotDone: "autopilot.done"
        case .repos, .notes: "browse.tab"
        default: "view.\(rawValue)"
        }
    }
}

extension Notification.Name {
    /// Tutor progress was saved (a lesson finished, a step done, a reminder hidden).
    static let heedTutorProgress = Notification.Name("heed.tutorProgress")
}

enum Overlay: Equatable {
    case help
    case diff
    /// What agents ask permission for, from every session (`gy`).
    case approvals

    var name: String {
        switch self {
        case .help: "help"
        case .diff: "diff"
        case .approvals: "approvals"
        }
    }
}

/// Everything the window draws, on the main actor.
///
/// The domain arrives as separate stored properties (sessions, layouts, repos, worktrees) so Observation redraws only
/// what reads the one that changed. Every edit, from the UI or an adapter, is a `DomainChange` that goes through
/// `commit`: applied here, then to the store off the main actor, which persists it. Nothing here waits on a process,
/// the network or the disk.
@MainActor
@Observable
final class AppModel {
    static let mainWindowID = NSUserInterfaceItemIdentifier("heed.main")
    // Domain
    private(set) var sessions: [Session] = [] {
        didSet {
            trackedRefs = Set(sessions.flatMap(\.trackedPRs))
            followRecency()
            if sessionsBefore == nil { sessionsBefore = oldValue }
            listRebuild.request()
            scheduleBrowseOrigins()
        }
    }

    private(set) var layouts: [String: SessionLayout] = [:]
    /// Each session's plan, as its agent last said it (AppModel+Plans). A session with none has no entry.
    var agentPlans: [String: AgentPlan] = [:]
    @ObservationIgnored var loggedPlanShapes: Set<String> = []
    /// Permission requests waiting on you (AppModel+Approvals).
    let approvals = ApprovalsLive()
    private(set) var repos: [RepoRecord] = [] {
        didSet { if repos != oldValue { rebuildWorktreeRows(); refreshBrowseCheckouts() } }
    }

    private(set) var worktrees: [Worktree] = [] { didSet { if worktrees != oldValue { rebuildWorktreeRows() } } }
    private(set) var history: [HistoryEntry] = [] {
        didSet { if history != oldValue { historyBrowser.setEntries(history) } }
    }

    // What the pilot knows decides Watching and Stalled in the sidebar, so each change rebuilds the list.
    private(set) var github = GitHubState() { didSet {
        listRebuild.request()
        // `@me` in a Browse query is judged against who you are, which arrives after the first draw.
        if github.viewer != oldValue.viewer { browse.setViewer(github.viewer) }
    } }
    private(set) var pullDetails: [String: PullDetail] = [:] {
        didSet {
            listRebuild.request()
            // Reviewers' faces for the PR cards.
            if !isFixture { Avatars.shared.load(pullDetails.values.flatMap { $0.reviews.map(\.author) }) }
        }
    }

    private(set) var feedback: [String: PullFeedback] = [:] { didSet { listRebuild.request() } }
    /// What the pilot noticed and did, newest first.
    private(set) var pilotLog: [PilotEvent] = [] { didSet { listRebuild.request() } }
    /// The sidebar's rebuild: at once when one of its inputs changes on its own, once per `commit` however many of
    /// them it writes.
    @ObservationIgnored lazy var listRebuild = Coalesced { [unowned self] in
        rebuildList()
        guard let old = sessionsBefore else { return }
        sessionsBefore = nil
        if filters[.repos] != nil { rebuildWorktreeRows() }
        updateOutsideWindow()
        noteStateChanges(from: old)
    }

    /// The sessions as they were before the writes the next rebuild covers: what changed state is news.
    @ObservationIgnored private var sessionsBefore: [Session]?
    /// Every PR some session tracks, kept with `sessions`: whether a PR has a session is asked per PR per rebuild.
    @ObservationIgnored private var trackedRefs: Set<PullRef> = []
    /// Move on when an input of a kept derived value (`Derived`) changes: its readers read the counter too, so they
    /// redraw. One counter per value, so one value's change never writes the counter it is being read through.
    private(set) var asksGeneration = 0
    /// Needs you's asks that are not sessions, worked out once per change of what they read (AppModel+Asks).
    @ObservationIgnored lazy var asksKept = Derived<[NeedsYouAsk]> { [unowned self] in asksGeneration &+= 1 }
    /// Whether the first sync's swarm questions were handed to the notifications (as already seen).
    @ObservationIgnored var asksNotified = false

    /// Each PR's pilot state and each session's, while one rebuild of the list asks for them more than once.
    @ObservationIgnored private var pilotMemo: PilotMemo?
    private(set) var mergeRuns: [String: [MergeRun]] = [:]
    private(set) var registeredWorktrees: Set<String> = []
    private(set) var list = SessionList([])
    /// While a whole domain loads: what needs you in it is not news (`noteOtherNeeds`).
    @ObservationIgnored private var replacingDomain = false
    private(set) var settings: WorkSettings
    private(set) var config = HeedConfig.default
    /// `[zen] appearance` (`HEED_ZEN_APPEARANCE` overrides it for a snapshot): the field Zen draws on.
    var zenAppearance = ProcessInfo.processInfo.environment["HEED_ZEN_APPEARANCE"]
        .flatMap(ZenAppearance.init(rawValue:)) ?? .auto
    /// What is wrong with config.toml, if anything; the last good config stays in use.
    private(set) var configProblems: [ConfigProblem] = []
    /// config.toml as written, for Settings to show a value heed refused as you typed it.
    private(set) var configTable = TOMLTable()
    /// heed's own model calls (`[llm]`): every call goes through `runLLM` (AppModel+LLM).
    let llm = LLMRunner()
    /// What detection found per agent, for Settings › Agents.
    var llmStatuses: [LLMAgentStatus] = []
    /// Settings' Test per agent: running, or how the last one ended.
    var llmTests: [String: TestRun<AgentTestAnswer>] = [:]
    /// Settings › Model calls (AppModel+Inference): whether Apple's on-device model can run here, the last
    /// tests (kept between launches), the decision test running, and the title bar reminder hidden for this launch.
    var localModel = LocalModel.unsupported
    var setupTests = SetupTests() { didSet { saveSetupTests() } }
    var decisionTest: TestRun<DecisionTestAnswer>?
    var inferenceReminderHidden = false
    /// Screenshots show the setup reminder only where a shot asks for it.
    var inferenceReminderInShots = false
    /// Swarm tasks a shot crops to, by slug: the shot says which, so views never name fixture data.
    var shotTaskRegions: [String: ShotRegion] = [:]
    /// heed's own nudges (AppModel+Nudges): the title bar pill hidden for this launch, what's new put off with Not
    /// now, and config.toml written this launch. The nudge shown is a dialog (AppModel+Modal).
    var nudgePillHidden = false
    var nudgePillInShots = false
    var whatsNewPostponed = false
    var configCreatedThisLaunch = false
    @ObservationIgnored var nudgeTask: Task<Void, Never>?
    /// Settings › Decisions & Hunch › Local decisions: what the screen snapshots kept amount to; nil until read
    /// (AppModel+ScreenSnapshots).
    var screenCounts: ScreenSnapshotCounts?
    /// Settings › Decisions & Hunch › Local decisions: Start work outcomes kept; nil until read
    /// (AppModel+StartWorkSmarts).
    var startOutcomeCount: Int?
    /// Asks the on-device model while Start work is open with smart guesses on; nil otherwise.
    @ObservationIgnored var startWorkAdvice: StartWorkAdviceScheduler?
    /// Sizes Start work's longer prompts (`[start_work] size_check`); nil while sizing is off or cannot run.
    @ObservationIgnored var startWorkSizer: TaskSizeScheduler?
    /// Make it a goal's popover on a growing session (`goal.promote`); nil while closed.
    /// The popover and the handoff it waits for, in one value (`PromotionFlow`): there is no handoff without it.
    var promotionFlow: PromotionFlow? {
        didSet {
            if promotionFlow?.promotion != oldValue?.promotion { updateScope() }
            // The popover is gone or done: nobody waits for a handoff any more.
            if promotionFlow?.handoff == nil, oldValue?.handoff != nil { endHandoffAsk() }
        }
    }

    /// What the popover would make; setting one for another session starts over (no ask), nil closes it.
    var goalPromotion: GoalPromotion? {
        get { promotionFlow?.promotion }
        set {
            guard let newValue else { return promotionFlow = nil }
            if promotionFlow?.session == newValue.session {
                promotionFlow?.edit { $0 = newValue }
            } else {
                promotionFlow = PromotionFlow(newValue)
            }
        }
    }

    /// Make it a goal asking the session's agent for a handoff, while the popover waits for it; nil otherwise.
    var promotionHandoff: HandoffAsk? { promotionFlow?.handoff }
    @ObservationIgnored var handoffTask: Task<Void, Never>?
    /// Sessions whose "growing into a goal" line was put away (`x`): kept in UserDefaults, except in the fake world.
    var promotionsSetAside: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "promotionsSetAside") ?? [])
    /// Each local repo's README's first line, by record id, read once per run.
    @ObservationIgnored var readmeAbout: [String: String] = [:]
    @ObservationIgnored var screenSampler = ScreenSampler()
    /// `heed.sqlite`, once open: where screen snapshots are kept.
    @ObservationIgnored var eventLog: EventLog?
    let configFile = ConfigLoader.defaultFile()
    private var configWatcher: ConfigWatcher?
    /// Last commit date per worktree path, gathered with the repo refresh (sweep activity).
    private(set) var lastCommits: [String: Date] = [:]
    private var sweepTask: Task<Void, Never>?
    /// Results of pinned tasks by pane: the exit code of the last run.
    var taskResults: [String: Int] = [:]
    /// Where git and gh were found, and the search path every command and pane runs with.
    private(set) var tools: ToolReport?
    /// Screenshots: what Settings › Tools found.
    func setToolsForShots(_ report: ToolReport) { tools = report }
    /// zmx on this Mac, as last checked (Settings › General shows it); nil until tools are detected. Set by tool
    /// detection, and by shots that show a Mac without it.
    var zmxHealth: ZmxHealth?
    /// Settings is showing in the main window, in place of the view (the cog in the title bar, `settings.open`, ⌘,).
    /// No view tab is lit while it does; the view underneath is kept, and closing Settings returns to it.
    var settingsShown = false {
        didSet {
            guard settingsShown != oldValue else { return }
            if !settingsShown {
                settingsQuery = ""
                settingsTyping = false
                settingsKeysShown = false
            }
            updateScope()
        }
    }

    /// Shows Settings in the main window (`settings.open`), on the page `settingsPage` names.
    func showSettings() {
        settingsShown = true
    }

    /// Esc, the cog again or `settings.close`: back to the view that was showing.
    func closeSettings() {
        settingsShown = false
    }

    /// Nil for fixtures: nothing is persisted and no adapter runs.
    private(set) var store: DomainStore?
    let isFixture: Bool
    /// Browse: the cached items, the rail and the query (AppModel+Browse).
    let browse: BrowseModel
    /// "How we work here": each repo's notes, the tab's cursor, the edit sheet, the rail's card (AppModel+Notes).
    var howWeWork = NotesModel()
    /// A session's change that undoes a settled decision: the right rail's call-out (AppModel+Undoes).
    let undoes = UndoesModel()
    /// The right rail's cards you dismissed, per session, until they change (RailDismissalsModel).
    let railDismissals: RailDismissalsModel
    /// The helpers heed runs on your behalf over ACP, and what their splits show (AppModel+Helpers).
    let helpers = HelpersModel()
    /// The goal lead's chat (L0 spike, `HEED_LEAD_CHAT=1`) and the lead sessions its tools answer for, by session id.
    @ObservationIgnored var leadModels: [String: LeadModel] = [:]
    @ObservationIgnored var leadSessions: [String: LeadSession] = [:]
    /// Personas in sessions: offers, looks, held PRs and the popover.
    let sessionPanel = SessionPanelModel()
    /// The Helpers card and the helper's pane beside the terminal.
    let sideHelper = SideHelperModel()
    /// The narrow right rail: the strip's cursor and flyout, and where the drawer rests.
    let narrowRail = NarrowRailModel()
    /// The order sessions were used in (the collapsed rail's, and ⌃Tab's), and the ⌃Tab hold that is walking it
    /// (`AppModel+Recency`).
    var recency = SessionRecency()
    var mruCycle: RecencyCycle?
    /// Whether INSERT was on when the hold began: the session it lands on takes the keys the same way.
    @ObservationIgnored var mruWasInsert = false
    /// The collapsed Sessions rail's hover flyout (`AppModel+Recency`).
    let sessionRailFlyout = HoverFlyoutModel()
    /// The narrow top's session pill and its popover (`AppModel+SessionPill`).
    let sessionPill = SessionPillModel()
    private var hookServer: HookServer?
    /// The control socket (`HeedControl`): editors and scripts start, type into and follow sessions through it.
    var controlServer: ControlServer?
    /// Connect (experimental, off by default): the listener and service while it runs, what it is doing, and what
    /// its service reads of `[peers.*]` from any thread.
    var connectRuntime: ConnectRuntime?
    var connectStatus: ConnectStatus = .off
    @ObservationIgnored var connectRetry: Task<Void, Never>?
    @ObservationIgnored let peerConfig = PeerConfigBox()
    /// Who started each session over the control socket (`ControlSend`): a pane's session, or something outside heed.
    @ObservationIgnored var controlStarters: [String: ControlCaller] = [:]
    /// Where the per-run hook files live. Screenshots show a made-up home, never the real one. Its `telemetry` is set
    /// once the receiver listens (AppModel+Telemetry).
    var integration = ShotMode.active
        ? IntegrationFiles(
            directory: URL(fileURLWithPath: "/Users/you/Library/Application Support/Heed"),
            heedBinary: "/Applications/Heed.app/Contents/Helpers/heed"
        )
        : IntegrationFiles.default(
            heedBinary: Helper.path ?? "true",
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        )
    /// The latest hook events per session, newest first: shown in the inspector, not persisted (agents own history).
    private(set) var events: [String: [AgentEvent]] = [:]
    /// The subagents running in each session, by session id: in memory only, gone with the agent process. Every
    /// subagent tool event moves a tracker's `lastSeen`; what is drawn (`subagents`) changes only when one starts or
    /// stops, so a busy subagent does not redraw the list.
    @ObservationIgnored private var subagentTrackers: [String: Subagents] = [:]
    private(set) var subagents: [String: [LiveSubagent]] = [:]

    /// A session's running subagents; none once its agent exited.
    func liveSubagents(of session: Session) -> [LiveSubagent] {
        session.state.state == .exited ? [] : subagents[session.id] ?? []
    }

    private func setSubagents(_ tracker: Subagents?, of id: String) {
        subagentTrackers[id] = tracker?.isEmpty == false ? tracker : nil
        let live = tracker?.live ?? []
        let shown = subagents[id] ?? []
        if live.map(\.id) != shown.map(\.id) || live.map(\.type) != shown.map(\.type) {
            subagents[id] = live.isEmpty ? nil : live
        }
    }

    // Filtering (`/`): typed in the status bar while `filtering`, one filter per view; each view shows its own as a
    // pill.
    private(set) var filtering = false { didSet { if filtering != oldValue { noticeBarChanged() } } }
    private(set) var filters: [AppView: String] = [:] {
        didSet {
            if filters[.sessions] != oldValue[.sessions] { rebuildList() }
            if filters[.repos] != oldValue[.repos] { rebuildWorktreeRows() }
            if filters[.log] != oldValue[.log] { callLog.setSearch(filters[.log] ?? "") }
            if filters[.history] != oldValue[.history] { historyBrowser.setSearch(filters[.history] ?? "") }
            if filters[.ledger] != oldValue[.ledger] { ledger.setSearch(filters[.ledger] ?? "") }
            if filters[.goals] != oldValue[.goals] { goals.setSearch(filters[.goals] ?? "") }
            if filters[.telemetry] != oldValue[.telemetry] { telemetry.setQuery(filters[.telemetry] ?? "") }
            if filters[.audit] != oldValue[.audit] { audit.setSearch(filters[.audit] ?? "") }
            if filters[.browse] != oldValue[.browse] { browse.setSearch(filters[.browse] ?? "") }
            if filters[.mindmap] != oldValue[.mindmap] { mindmap.search = filters[.mindmap] ?? "" }
        }
    }

    func filter(for view: AppView) -> String { filters[view] ?? "" }
    var sessionFilter: String { filter(for: .sessions) }
    var historyOutcome: Outcome? { historyBrowser.outcome }
    var historyCursor: Int { historyBrowser.cursor }

    // GitHub lists: cursor and picked ids per view
    var itemCursor: [AppView: Int] = [:] {
        didSet {
            if view == .browse, itemCursor[.browse] != oldValue[.browse] { browseSelectionChanged() }
        }
    }

    private(set) var picked: [AppView: Set<String>] = [:] {
        // Two picks or more in Browse make the reader a bulk panel, with keys of its own (`browsebulk`).
        didSet { if view == .browse { updateScope() } }
    }

    // The resume banner (ResumeBanner): which panes have an agent running, whether each session's agent still has
    // its conversation (checked off the main actor), and the sessions whose banner you dismissed until heed restarts.
    var agentPresence = AgentPresence()
    var conversationChecks = ConversationChecks()
    var resumeBannerDismissed: Set<String> = []
    /// Sessions whose handover offer you dismissed, until heed restarts.
    var handoverDismissed: Set<String> = []
    /// A handover's brief for an agent that takes its prompt typed, until the agent is idle (`deliverHandoverBrief`).
    var handoverTyping: [String: Prompt] = [:]
    /// What Settings says when the session key could not be read or kept this run (`SessionKeyRead`); nil when it was.
    var sessionKeyNotice: String?

    /// Resumed sessions that were mid-turn: they get the continue prompt once their agent reports idle.
    private var pendingContinue: Set<String> = []

    // Cursors
    private(set) var cursor = 0 {
        // Leaving the session the list held in place lets it settle into its group.
        didSet {
            if !rebuildingList, let held = heldSession, currentSession?.id != held { rebuildList() }
            noteSessionShown()
        }
    }

    private var rebuildingList = false
    /// The session under the cursor when the list was built; the pilot does not move it until the cursor leaves it.
    private var heldSession: String?
    private var previousSessionID: String?
    private(set) var repoCursor = 0
    /// The repo the column picked: the table shows its worktrees only. Nil is All.
    private(set) var pickedRepo: Repo?
    /// The org the Worktrees tab is narrowed to, when Browse is on an org (and no repo is picked).
    private(set) var pickedOrg: String?
    /// VISUAL selection in the Repos table: worktree ids toggled with space, plus the range from the anchor.
    private(set) var toggledRows: Set<String> = []
    private var visualAnchor: VisualAnchor?
    /// VISUAL on the Sessions list: the sessions picked, by id (HeedCore's `SessionSelection`).
    var sessionSelection = SessionSelection()

    // Keys and modes
    private(set) var engine: ModeEngine
    private(set) var keyProblems: [Keymaps.Problem]
    var mode: Mode { engine.mode }
    var pendingKeys: String { engine.pendingDisplay }

    /// The ask Sessions shows in place of a session's panes (AppModel+Asks); nil: the session under the cursor.
    var askFocus: String? {
        didSet { if askFocus != oldValue { updateScope() } }
    }

    // Chrome
    var view: AppView = .sessions {
        didSet {
            noteSessionShown()
            updateScope()
            if view != oldValue { viewChangedForSync() }
            // A view switched to from Settings leaves it.
            if view != oldValue, settingsShown { settingsShown = false }
            // A range begun in one list is not read from another's cursor: VISUAL ends with the view.
            if view != oldValue, mode == .visual, VisualAnchor.endsOnEntering(view.rawValue, anchor: visualAnchor) {
                leaveVisual()
            }
            if view == .browse, oldValue != .browse { enteredBrowse() }
            if view == .log, oldValue != .log { callLog.opened() }
            if oldValue == .log, view != .log { callLog.closed() }
            if view == .history, oldValue != .history { historyBrowser.opened() }
            if oldValue == .history, view != .history { historyBrowser.closed() }
            if view == .dashboard, oldValue != .dashboard { dashboard.reload() }
        }
    }

    /// Insights' History: the work that ended with its stories, the filters and the cursor.
    let historyBrowser: HistoryBrowser
    /// Where you are in Autopilot (`gw`).
    let autopilotBrowser = AutopilotBrowser()
    let autopilotMemos = AutopilotMemos()
    /// Insights' ledger: its entries and cursor.
    let ledger: LedgerBrowser
    /// Insights' dashboard: the range's numbers.
    let dashboard: DashboardBrowser
    /// Goals: the goals, what is on each, and the cursor.
    let goals: GoalsBrowser
    /// Settings › Personas: the library page and its sheets.
    let personaUI = PersonaLibraryBrowser()
    /// Hunch: its checkpoints, the training set and runs (AppModel+Hunch).
    let hunch: HunchModel
    /// Insights' Mindmap: one per org and one for personal work (AppModel+Mindmap).
    let mindmap: MindmapModel
    /// The full-text index over what heed remembers, one per org (AppModel+Recall). Fixtures keep it in memory.
    @ObservationIgnored let recall: RecallLibrary
    /// The newest ledger version the index has taken.
    @ObservationIgnored var recallWatermark = Date.distantPast
    /// What the GitHub sync last put in the store (AppModel+RecallWire), so the next pass sends only what moved.
    @ObservationIgnored var recallFeedState = RecallFeed.State()
    @ObservationIgnored var recallFeedBusy = false
    @ObservationIgnored var recallFeedDirty = false
    /// The backfill has run: live ingestion starts after it, not beside it.
    @ObservationIgnored var recallReady = false
    /// The Recall view: its page, org, scope, conversation and what it loaded (AppModel+RecallView).
    let recallUI = RecallModel()
    /// What the Recall view is loading, for screenshots to wait on.
    @ObservationIgnored var recallPending: Task<Void, Never>?
    /// Insights' standup reports, one per Mindmap (AppModel+Standup).
    let standup: StandupModel
    /// Insights' OpenTelemetry and sessions' traces (AppModel+Telemetry).
    let telemetry: TelemetryBrowser
    /// Insights' Audit: what heed and the agents did outside this Mac, and the grants heed gave (AppModel+Audit).
    let audit: AuditBrowser
    /// Answers to outward asks, by session, until the agent's call shows what ran.
    @ObservationIgnored var auditApprovals: [String: [(command: String, approval: AuditAction.Approval)]] = [:]
    @ObservationIgnored var auditReleaseTask: Task<Void, Never>?
    /// The facts the hooks read to tell Claude's auto mode where a tool result came from (AppModel+Origins).
    @ObservationIgnored let origins = OriginKeeper(path: OriginBook
        .path(forSocket: HeedEnvironment.defaultSocketPath()))
    @ObservationIgnored var telemetryServer: TelemetryServer?
    /// The `[telemetry]` the receiver runs with now; nil before it was started.
    @ObservationIgnored var telemetrySettingsRunning: TelemetrySettings?
    /// `telemetry.sqlite` is open (or could not be): the receiver may start.
    @ObservationIgnored var telemetryReady = false

    /// The `:log` view's rows and filters.
    let callLog: CallLogBrowser

    private(set) var overlay: Overlay? { didSet { updateScope() } }

    // The keyboard help (`?`): the mode tab shown (nil: the mode you are in), and what is typed in its search field.
    private(set) var helpTab: HelpSheet.Tab?
    private(set) var helpSearch = EditableText()
    /// `/` in the help: typing goes to its search field until ↩ (keep) or ⎋ (clear).
    private(set) var helpSearching = false

    func showHelpTab(_ tab: HelpSheet.Tab) { helpTab = tab }

    /// Keys while the help is open: `/` starts the search, typing goes into it, ↩ keeps it and ⎋ clears it. Anything
    /// else is the help's usual keys (⎋ closes it, ⌘/ and ? toggle it, t starts the lesson).
    private func typeIntoHelp(_ stroke: KeyStroke) -> Bool {
        guard !stroke.modifiers.contains(.command) else { return false }
        if !helpSearching {
            guard stroke == KeyStroke("/") else { return false }
            helpSearching = true
            return true
        }
        switch stroke {
        case .escape:
            helpSearch.set("")
            helpSearching = false
        case KeyStroke("CR"):
            helpSearching = false
        case KeyStroke("BS") where helpSearch.isEmpty:
            helpSearching = false
        default:
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return true }
            _ = helpSearch.handle(stroke)
        }
        return true
    }

    /// Opens or closes the approvals modal (AppModel+Approvals), which lives outside this file.
    func showApprovals(_ open: Bool) {
        if open { overlay = .approvals } else if overlay == .approvals { overlay = nil }
    }

    /// The PR open in the reader, over whatever view it was opened from.
    private(set) var reader: PullRef? {
        didSet {
            updateScope()
            if let reader { loadConversation(reader.repo, reader.number) }
        }
    }

    /// The issue being read (`go` or ↩ on an issue).
    private(set) var issueReader: Issue? {
        didSet {
            updateScope()
            if let issueReader { loadConversation(issueReader.repo, issueReader.number) }
        }
    }

    /// The readers' threads, body and comments as GitHub renders them, by `ThreadConversation.key`: fetched when a
    /// reader opens one, kept in memory for the session (AppModel+Threads).
    /// Each is loading (what was fetched before stays on screen), loaded, or failed with why until it loads again.
    var threads: [String: Load<ThreadConversation>] = [:]
    /// The fetch a reader started for a thread, by key, while it runs: a summary awaits it instead of fetching again.
    @ObservationIgnored var threadFetches: [String: (token: LoadToken, task: Task<ThreadConversation, Error>)] = [:]
    /// The review thread `]t` last went to, for Space and `x` to act on when it hangs under the file, not a row.
    private(set) var diffThreadFocus: String?
    /// The diff was opened on a PR's threads (the card's comment glyph): once the diff and the PR are both here, the
    /// cursor goes to the first open thread.
    private var pendingThreadJump = false
    /// When you last typed into each session's panes; feedback waits after that.
    private(set) var lastTyped: [String: Date] = [:]
    /// PRs with queued feedback waiting for their agent to be idle.
    private var pendingDelivery: Set<PullRef> = []
    /// Where each pane's agent takes messages besides its terminal, as its hooks said (`AgentInbox`); not kept across
    /// launches: the next prompt or turn's end says it again.
    @ObservationIgnored var inboxes: [String: AgentInbox] = [:]
    /// Sends through those inboxes and reads what they answer.
    @ObservationIgnored let channels = AgentChannels()
    /// Deliveries on their way through a channel (`pr:<ref>`, `notes:<id>`), so a second trigger does not send twice.
    @ObservationIgnored var sending: Set<String> = []

    /// Scoped key bindings follow what has focus: the diff, the PR reader, else the view (Goals'
    /// Unassigned pane has its own: y n m i answer there).
    func updateScope() {
        let scope = settingsShown ? "settings" : railScope ??
            (statusPopover == .log ? "statuslog" : statusPopover == .worktree ? "statusworktree" : howWeWork
                .sheet != nil ? "notesedit" : overlay == .approvals ? "approvals" : overlay == .diff ? "diff" :
                issueReader !=
                nil ? "issue"
                : reader != nil ? "pr" : view == .goals ? goals.scope
                : askQuestion != nil ? "swarmask"
                : askSelected != nil ? "asks"
                : runsFocused ? "sessionsruns"
                : view == .sessions && goalPromotion != nil ? "sessionspromote"
                : toolchainScope != nil ? "sessionstoolchain"
                : view == .browse && pickedIDs(.browse).count >= 2 ? "browsebulk"
                : sideScope ?? panelPopoverScope ?? helperScope ?? view.rawValue)
        let adjusted = scope == "goals" && goals.focus == .goals && pageShows ? "goalpage" : scope
        // Only Sessions shows a terminal: switching to another view from INSERT (the menu, a command) must not leave
        // the keys there.
        if engine.scopeChanged(to: adjusted, view: settingsShown ? "settings" : view.rawValue) {
            modeChanged(from: .insert)
        }
    }

    // Diff overlay
    private(set) var diffScope: DiffScope = .all
    /// What the modal shows the changes of: the worktree, one pull request the session opened, or all of them.
    private(set) var diffSource: DiffSource = .worktree
    /// The scope menu in the modal's header is open.
    private(set) var diffSourceMenu = false
    /// Review comments posted from the modal, drawn as cards under their lines.
    private(set) var postedComments: [PostedComment] = []
    /// The current session's diff: its files and commits, kept on screen while a new scope loads.
    private(set) var diffLoad: Load<DiffContent> = .idle
    var diffFiles: [FileDiff] { diffLoad.value?.files ?? [] }
    var diffCommits: [CommitSummary] { diffLoad.value?.commits ?? [] }
    var diffLoading: Bool { diffLoad.isLoading }
    /// The file, the row and the selection: keys and clicks move it through `DiffCursor`'s functions.
    private(set) var diffCursor = DiffCursor()
    var diffFileIndex: Int { diffCursor.file }
    /// Under 900 pt the overlay is a list of files and a screen per file (`DiffFileList`): which one is up.
    var diffScreen = DiffScreen.list
    private var diffCardWidth: Double { DiffFileList.cardWidth(windowWidth: Double(zen.size.width)) }
    /// The file list is what the overlay shows: a narrow card that has not opened a file.
    var diffHasSidebar: Bool { DiffFileList.hasSidebar(cardWidth: diffCardWidth) }
    var diffShowsList: Bool { overlay == .diff && DiffFileList.showsList(diffScreen, cardWidth: diffCardWidth) }
    var diffRow: Int { diffCursor.row }
    private(set) var diffSplit = false
    /// The comment box under a hunk (`a`): while it is open, keys type into it.
    private(set) var diffNote: HunkNoteDraft?
    /// Sessions whose queued notes you asked to send while their agent was busy: they go once it is idle.
    private var pendingNotes: Set<String> = []
    private var diffTask: Task<Void, Never>?

    /// Bots you said not to suggest for `trusted_reviewers` (`ReviewerSuggestion.id`): kept per Mac.
    var dismissedReviewerSuggestions = Set(UserDefaults.standard
        .stringArray(forKey: "dismissedReviewerSuggestions") ?? [])
    {
        didSet {
            if !isFixture {
                UserDefaults.standard.set(dismissedReviewerSuggestions.sorted(), forKey: "dismissedReviewerSuggestions")
            }
        }
    }

    /// Pane collapse state is a UI preference, not domain: kept in UserDefaults.
    private(set) var inspectorVisible = UserDefaults.standard.object(forKey: "inspectorVisible") as? Bool ?? true {
        didSet { if !isFixture { UserDefaults.standard.set(inspectorVisible, forKey: "inspectorVisible") } }
    }

    /// Sidebar rows lead with the session's title instead of its worktree name.
    /// How the sidebar groups and sorts sessions, and one or two lines a row; kept per Mac.
    private(set) var sessionsView = AppModel.savedSessionsView() {
        didSet {
            guard sessionsView != oldValue else { return }
            if !isFixture, let data = try? JSONEncoder().encode(sessionsView) {
                UserDefaults.standard.set(data, forKey: "sessionsView")
            }
            rebuildList()
        }
    }

    /// The sidebar's groups you folded; kept per Mac. Parked starts folded.
    private(set) var sessionFolds = AppModel.savedSessionFolds() {
        didSet {
            guard sessionFolds != oldValue else { return }
            if !isFixture, let data = try? JSONEncoder().encode(sessionFolds) {
                UserDefaults.standard.set(data, forKey: "sessionFolds")
            }
            rebuildList()
        }
    }

    private static func savedSessionFolds() -> SessionFolds {
        guard let data = UserDefaults.standard.data(forKey: "sessionFolds"),
              let folds = try? JSONDecoder().decode(SessionFolds.self, from: data)
        else { return .standard }
        return folds
    }

    /// The PR card's quick settings popover (the caret on Make it green or Get it merged); nil while closed.
    var pilotQuick: PilotQuick?

    private static func savedSessionsView() -> SessionsView {
        guard let data = UserDefaults.standard.data(forKey: "sessionsView"),
              let view = try? JSONDecoder().decode(SessionsView.self, from: data)
        else { return .standard }
        return view
    }

    /// Model calls for session names today (`SessionNaming.dailyCalls`).
    var sessionNamingCalls: (day: Date, count: Int) = (.distantPast, 0)

    /// Titles by default, now that heed names sessions; a Mac that chose worktree names keeps them.
    private(set) var sidebarShowsTitles = UserDefaults.standard.object(forKey: "sidebarShowsTitles") as? Bool ?? true {
        didSet { if !isFixture { UserDefaults.standard.set(sidebarShowsTitles, forKey: "sidebarShowsTitles") } }
    }

    /// The left rails collapsed to glyphs (a navigation or list rail's collapse button, `rail.toggle`); kept per Mac.
    private(set) var railCollapse = RailCollapse.decode(UserDefaults.standard.data(forKey: "railCollapse")) {
        didSet {
            guard railCollapse != oldValue, !isFixture else { return }
            UserDefaults.standard.set(railCollapse.encoded(), forKey: "railCollapse")
        }
    }

    /// `rail.toggle`: the named rail, or the one the shown view has. Sessions' own is the sidebar.
    private func toggleRail(_ named: String?) {
        if named == nil, view.tab == .sessions {
            sidebarCollapsed.toggle()
            return
        }
        guard let rail = named ?? RailCollapse.rail(forView: view.rawValue) else { return }
        // Browse's Queries folds by the rail's height until you choose: its toggle reads what is drawn.
        if rail == RailCollapse.groupKey(rail: "browse", group: "queries") {
            railCollapse.toggleQueries(railHeight: browse.railHeight)
            return
        }
        railCollapse.toggle(rail)
    }

    func isRailCollapsed(_ rail: String) -> Bool { railCollapse.isCollapsed(rail) }

    /// A foldable group of a rail (`RailGroupLabel`), folded by its header; kept with the rails' state.
    func isRailGroupFolded(rail: String, group: String) -> Bool {
        if rail == "browse", group == "queries" { return railCollapse.queriesFolded(railHeight: browse.railHeight) }
        return railCollapse.isGroupFolded(rail: rail, group: group)
    }

    /// What waits on you in each of the main switcher's views, by `AppView` raw value: the dot on its item.
    var switcherNeedsYou: [String: Int] {
        [
            "sessions": blockedCount + askingCount + approvalSummary.asks,
            "goals": goals.attach.asks.count,
        ]
    }

    /// What is new in each of the main switcher's views, by `AppView` raw value: the count beside its name. Browse's is
    /// the saved queries with something new, which the rail says as "N NEW" where it is wide enough to show.
    var switcherNew: [String: Int] { ["browse": browse.newCount] }

    /// Zen: the window's rung, quiet chrome, pin and the terminal's text step.
    let zen: ZenState

    private(set) var sidebarCollapsed = UserDefaults.standard.bool(forKey: "sidebarCollapsed") {
        didSet { if !isFixture { UserDefaults.standard.set(sidebarCollapsed, forKey: "sidebarCollapsed") } }
    }

    /// The `:` line, with its cursor.
    private(set) var commandLine = EditableText()
    /// What the `:` line holds; setting it puts the cursor at the end.
    private(set) var commandText: String {
        get { commandLine.text }
        set { commandLine.set(newValue) }
    }

    /// While ⇥ / ↓ cycle the command line's matches: the line they were matched against, and the one taken.
    private var completionAnchor: String?
    private(set) var completionIndex: Int?
    /// Every transient message the app showed (AppModel+Status): the card shows the newest, the log lists them all.
    var notices = NoticeLog()
    /// Bumped when the message on the card runs out, so the card redraws without anything else changing.
    var noticeClock = Date()
    @ObservationIgnored var noticeTimer: Task<Void, Never>?
    /// The popover the status card opened over the window, if one is open: the message log or the worktree menu.
    var statusPopover: StatusPopover? { didSet { if statusPopover != oldValue { updateScope() } } }
    /// The words the status card shows now. Setting it posts a message (severity and source inferred from the words;
    /// `post` says them); setting nil takes the card's message off it (an error stays until ⎋ or the log).
    var flash: String? {
        get { currentNotice?.text }
        set {
            if let newValue { post(newValue) } else { clearFlash() }
        }
    }

    /// The right rail's popover (a Summary pill or the ports) and modal (the timeline or the PR and Issues popout),
    /// and their picks (AppModel+Rail).
    var railPopover: RailPopover? { didSet { if railPopover != oldValue { updateScope() } } }
    /// Whether the Summary's hover flyout is open; `summaryHover` moves it, `summaryIntent` holds where the pointer is.
    var summaryFlyout = false
    var summaryIntent = HoverIntent()
    var summaryIntentTask: Task<Void, Never>?
    var railModal: RailModal? { didSet { if railModal != oldValue { updateScope() } } }
    /// The picks of a row's PR and repos popovers (AppModel+Glance).
    var glance = GlanceState()
    /// An update waiting, installing or failed: the dot in the status bar (`UpdateState`). The updater reports into it
    /// (`HEED_FIXTURE_UPDATE=available|installing|failed` sets it for shots).
    var updateState = UpdateState.idle
    /// The session whose row card shows (AppModel+RowCard), and the policy that decides it.
    var rowCardShown: String?
    @ObservationIgnored var rowCardPolicy = RowCardPolicy()
    @ObservationIgnored var rowCardTask: Task<Void, Never>?
    /// Folds the rail keeps open: `issues:<session>` is its closed issues.
    /// Zen's (`zen:closed:<session>`, `zen:issues:<session>`) are remembered across launches.
    private(set) var railFolds: Set<String> = ShotMode.active || Fixtures.names.contains(
        ProcessInfo.processInfo.environment["HEED_FIXTURE"] ?? ""
    ) ? [] : Set(UserDefaults.standard.stringArray(forKey: "zenFolds") ?? [])
    func toggleRailFold(_ key: String) {
        if !railFolds.insert(key).inserted { railFolds.remove(key) }
        if ZenGroup.isZenFold(key), !ShotMode.active {
            UserDefaults.standard.set(railFolds.filter(ZenGroup.isZenFold).sorted(), forKey: "zenFolds")
        }
    }

    var railTimeline = RailTimelineState()
    var railPopout = RailPopoutState()
    var portCursor = 0
    /// The ports of the session shown, found in its panes' process tree and printed by its terminals.
    let ports = PortsModel()

    var noticeFilter = NoticeFilter.all
    /// The message log's cursor (a notice id), the failures opened under it and those showing every item.
    var noticeCursor: Int?
    var noticeOpen: Set<Int> = []
    var noticeItemsOpen: Set<Int> = []
    var worktreeMenuCursor = 0

    /// Shows `message` in the status bar, for the model's extensions.
    func say(_ message: String) { flash = message }
    private(set) var hintText = ""
    private var hintThenInsert = false
    /// Whether HINT was entered as `F`: what Backspace back to nothing returns `hintThenInsert` to.
    private var hintInsertOrigin = false
    /// The dialogs open over the window, one of each kind at most (AppModel+Modal: each has its own accessor, and
    /// `dialogOpen` says whether any is).
    var dialogs = DialogStack<Modal.Kind, Modal>()

    // The dialogs whose setters stay private to this file (the others are in AppModel+Modal).

    /// The first-run screen, while shown.
    private(set) var firstRun: FirstRunReport? {
        get { if case let .firstRun(value) = dialogs[.firstRun] { value } else { nil } }
        set { setDialog(.firstRun, newValue.map(Modal.firstRun)) }
    }

    /// The resume dialog on launch; closing it shows an away summary that waited for it.
    private(set) var resume: ResumeForm? {
        get { if case let .resume(value) = dialogs[.resume] { value } else { nil } }
        set {
            let wasOpen = resume != nil
            setDialog(.resume, newValue.map(Modal.resume))
            if newValue == nil, wasOpen { showPendingAwaySummary() }
        }
    }

    private(set) var hostsPicker: Typeahead<HostRow>? {
        get { if case let .hostsPicker(value) = dialogs[.hostsPicker] { value } else { nil } }
        set { setDialog(.hostsPicker, newValue.map(Modal.hostsPicker)) }
    }

    /// `gB` / `gR` with more than one place to go.
    private(set) var linkPicker: LinkPicker? {
        get { if case let .linkPicker(value) = dialogs[.linkPicker] { value } else { nil } }
        set { setDialog(.linkPicker, newValue.map(Modal.linkPicker)) }
    }

    /// "Where are your projects on @host?", while it shows.
    private(set) var hostRootsChooser: HostRootsChooser? {
        get { if case let .hostRootsChooser(value) = dialogs[.hostRootsChooser] { value } else { nil } }
        set { setDialog(.hostRootsChooser, newValue.map(Modal.hostRootsChooser)) }
    }

    /// A question waiting for y / n (`ask`).
    private(set) var confirmation: Confirmation? {
        get { if case let .confirmation(value) = dialogs[.confirmation] { value } else { nil } }
        set { setDialog(.confirmation, newValue.map(Modal.confirmation)) }
    }

    /// `I` in Sessions: pick a worktree without a session (main checkouts included) to import.
    private(set) var importPicker: Typeahead<Worktree>? {
        get { if case let .importPicker(value) = dialogs[.importPicker] { value } else { nil } }
        set { setDialog(.importPicker, newValue.map(Modal.importPicker)) }
    }

    /// `Ia` in Sessions: pick any agent session kept on this Mac to import and resume (`AppModel+AgentImport`).
    var agentImport: Typeahead<Import.AgentSession>? {
        get { if case let .agentImport(value) = dialogs[.agentImport] { value } else { nil } }
        set { setDialog(.agentImport, newValue.map(Modal.agentImport)) }
    }

    /// `P` in Sessions, while it shows.
    private(set) var pathImport: PathImport? {
        get { if case let .pathImport(value) = dialogs[.pathImport] { value } else { nil } }
        set { setDialog(.pathImport, newValue.map(Modal.pathImport)) }
    }

    var taskPicker: TaskPickerState? {
        get { if case let .taskPicker(value) = dialogs[.taskPicker] { value } else { nil } }
        set { setDialog(.taskPicker, newValue.map(Modal.taskPicker)) }
    }

    /// What heed found out about repos typed into a form (`RepoEntry`): GitHub's answer for a slug, or what is
    /// checked out at a path. Kept for the run, so typing a repo again asks nothing.
    var repoLookups: [String: RepoEntry.Lookup] = [:]
    /// The check of what is typed in the swarm form's repo field, waiting for typing to pause.
    @ObservationIgnored var repoLookupTask: Task<Void, Never>?
    /// The current tab's panes as drawn while they are stacked (`PanePresentation.stacked`), nil otherwise: what
    /// `⌃w h/l/j/k` follow, since the pane before and after in the stack is what is above and below. Set by the
    /// center area as it draws; the layout itself is never changed.
    @ObservationIgnored var stackedPanes: PaneTree?
    /// Bumped when the focused terminal should take keyboard focus (entering INSERT, moving panes).
    private(set) var terminalFocusRequest = 0
    /// A text field owns the keyboard; the key router lets keys through to it.
    var textInputActive = false

    init(domain: Domain, settings: WorkSettings = .default, isFixture: Bool) {
        self.settings = settings
        self.isFixture = isFixture
        zen = ZenState(persists: !isFixture)
        // Fixtures, snapshots and docs shots draw the sidebar as it comes, whatever this Mac chose.
        if isFixture {
            sessionsView = .standard
            sessionFolds = .standard
            sidebarShowsTitles = true
        }
        if !isFixture { PaneTokens.preload() }
        callLog = CallLogBrowser(fixture: isFixture)
        historyBrowser = HistoryBrowser(fixture: isFixture)
        ledger = LedgerBrowser(fixture: isFixture)
        dashboard = DashboardBrowser(fixture: isFixture)
        goals = GoalsBrowser(fixture: isFixture)
        browse = BrowseModel(fixture: isFixture)
        hunch = HunchModel(fixture: isFixture)
        mindmap = MindmapModel(fixture: isFixture)
        recall = RecallLibrary(directory: isFixture ? nil : RecallIndex.defaultDirectory())
        railDismissals = RailDismissalsModel(url: isFixture ? nil : RailCardDismissals.defaultURL())
        standup = StandupModel(fixture: isFixture)
        telemetry = TelemetryBrowser(fixture: isFixture)
        audit = AuditBrowser(fixture: isFixture)
        let built = Keymaps.build()
        engine = ModeEngine(keymaps: built.keymaps, scoped: built.scoped)
        keyProblems = built.problems
        agentPresence.tracking = !isFixture
        if isFixture {
            // Notes written in a fixture go to a folder of their own, never to yours.
            howWeWork = NotesModel(book: NotesBook(
                root: FileManager.default.temporaryDirectory
                    .appendingPathComponent("heed-fixture-notes-" + UUID().uuidString)
            ))
            browse.adoptFixtures()
            config.hosts = Fixtures.hosts
            config.pilot = Fixtures.pilotRules
            config.repos = Fixtures.repoConfigs
            config.goals.mirror = Fixtures.goalMirror
            config.local.recordScreens = true
            screenCounts = Fixtures.screenCounts(now: Clock.now)
            startOutcomeCount = 214
            zmxHealth = ZmxHealth(path: "/opt/homebrew/bin/zmx", version: "0.8.1")
            hostStatuses = Fixtures.hostStatuses
            tailnet = Fixtures.tailnet
            tailscalePath = "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
            issueInfo = Fixtures.issueInfo
            threads = Fixtures.conversations.mapValues { .loaded($0) }
            llmStatuses = Self.fixtureLLMStatuses
            localModel = .available
            // Plans are in the fake world on request, so the shots that do not show them stay as they are.
            let fixtureName = ProcessInfo.processInfo.environment["HEED_FIXTURE"] ?? ""
            if Fixtures.zenNames.contains(fixtureName) {
                agentPlans = Fixtures.zenPlans(now: Clock.now, scene: fixtureName)
            } else if ProcessInfo.processInfo.environment["HEED_FIXTURE_PLANS"] == "1" { seedFixturePlans() }
            for (id, live) in Fixtures.subagents {
                setSubagents(Subagents(live), of: id)
            }
        }
        replace(with: domain)
        if isFixture, let name = ProcessInfo.processInfo.environment["HEED_FIXTURE_UPDATE"] {
            updateState = .fixture(name)
        }
        if isFixture, let variant = ProcessInfo.processInfo.environment["HEED_FIXTURE_RAIL"] {
            seedNarrowRailFixture(variant)
        }
        connectGoalsList()
        goals.changed = { [weak self] in
            self?.applyGoalPointers()
            self?.observeTutorNow()
            self?.detectGoalSources()
        }
        goals.liveTargets = { [weak self] in self?.personaLiveTargets ?? [] }
        goals.paneChanged = { [weak self] in
            self?.updateScope()
            self?.observeTutorNow()
        }
        applyGoalPointers()
        ports.terminalText = { [weak self] id in self?.terminalText(of: id) }
        if isFixture {
            adoptFixtureRuns()
            adoptFixtureHelpers()
        } else {
            interruptRuns()
        }
        historyBrowser.attach(log: nil) { [weak self] in self?.currentDomain ?? .empty }
        goals.onGoalsChanged = { [weak self] in
            if self?.sessionsView.grouping == .goal { self?.listRebuild.request() }
        }
        telemetry.context = { [weak self] in self?.telemetryContext ?? TelemetryContext() }
        dashboard.attach(log: nil) { [weak self] in self?.currentDomain ?? .empty } goals: { [weak self] in
            self?.dashboardGoals ?? .init()
        }
        updateScope()
        if !isFixture { loadInferenceSetup() }
        if !isFixture {
            sessionPanel.load()
            sideHelper.load()
        }
        // Whether helpers can run (their ACP adapter on the PATH): said on the proposal and in Now before one starts.
        if !isFixture { Task { _ = await helperAvailability() } }
        tutorRecord = tutorProgress
        // The tutor runs in its own window and model; the reminder here follows what it saves.
        NotificationCenter.default
            .addObserver(forName: .heedTutorProgress, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tutorRecord = self?.tutorProgress ?? TutorProgress() }
            }
    }

    // MARK: Domain

    /// Starts from the cache, then refreshes from git. The cache is read while the call log opens, and drawn as soon
    /// as config.toml is read. A pane drawn before the tools and zmx's live sessions are known waits for them for its
    /// terminal (`TerminalSurfaces.holdPanes`); telemetry opens, and today's model spend is read, meanwhile.
    func start(cache file: URL) async {
        // Signposts (`Perf`): each wait before the cached domain is drawn, and the whole of it.
        let toCache = Perf.begin("start.toCache")
        let toPanes = Perf.begin("start.toPanes")
        TerminalSurfaces.shared.holdPanes()
        let loading = Task.detached(priority: .userInitiated) { () -> (Domain, EventLog?) in
            let loaded = await Perf.measure("start.loadDomain") { await DomainStore.load(from: file) }
            // History and timelines live in the event log, beside the domain file; without it they stay in that file.
            let log = await Perf.measure("start.openLog") {
                await EventLog.open(at: file.deletingLastPathComponent().appendingPathComponent("heed.sqlite"))
            }
            let adopted = await Perf.measure("start.adopt") { await log?.adopt(loaded) ?? loaded }
            // Sessions started before ids get theirs, the oldest first (`SessionIDs`).
            return (adopted.assigningSessionIDs(), log)
        }
        await Perf.measure("start.callLog") { await startCallLog(beside: file) }
        noteSessionKey()
        startConfig()
        Notifier.shared.attach(self)
        let (cached, log) = await loading.value
        Perf.measure("start.replace") { replace(with: cached) }
        toCache.end()
        store = DomainStore(domain: cached, file: file, log: log)
        eventLog = log
        Task { await loadPlans(log: log, sessionIDs: cached.sessions.map(\.id)) }
        historyBrowser.attach(log: log) { [weak self] in self?.currentDomain ?? .empty }
        dashboard.attach(log: log) { [weak self] in self?.currentDomain ?? .empty } goals: { [weak self] in
            self?.dashboardGoals ?? .init()
        }
        let telemetryStarted = Task { await Perf.measure("start.telemetry") { await startTelemetry(beside: file) } }
        if !isFixture { await Perf.measure("start.detectTools") { await detectTools() } }
        await Perf.measure("start.llm") { await startLLM() }
        startHooks()
        await telemetryStarted.value
        let integration = integration
        Task.detached(priority: .utility) {
            do { try integration.write() } catch { NSLog("heed: could not write hook files: \(error)") }
        }
        // Before any pane's terminal is made: which panes still have a live zmx session to reattach to.
        await Perf.measure("start.livePanes") { await TerminalSurfaces.shared.refreshLivePanes() }
        TerminalSurfaces.shared.releasePanes()
        toPanes.end()
        loadAvatars()
        pruneScreenSnapshots()
        startLedger(log: log)
        startAudit(log: log)
        noticeOrigins()
        startMindmap()
        startRecall(log: log)
        startStandup()
        refreshNoteBriefs()
        // What Attention kept is not read any more: removed once, off the main actor.
        if !isFixture {
            Task.detached(priority: .utility) {
                let removed = LegacyFiles.removeAttentionStore(beside: file)
                if !removed.isEmpty { NSLog("heed: removed Attention's store (\(removed.joined(separator: ", ")))") }
            }
        }
        if !isFixture {
            await browse.open(beside: file)
            // Entered before the cache was open: nothing asked GitHub then (the policy holds back until it is), so ask
            // now.
            if view == .browse {
                browse.setViewer(github.viewer)
                browseAutoRefresh(.viewSwitch)
                browse.startCounts { [weak self] in self?.view == .browse }
            }
        }
        // Before resume is offered: sessions on a goal resume told so.
        if !isFixture {
            await startGoals(beside: file)
            interruptSwarmWorkers()
        }
        await receiveSpooled()
        noteLivePanes(in: cached)
        await offerResume(domain: cached)
        checkConversations()
        startAwayTracking()
        startBrowseActivation()
        startNudges()
        startGitHubSync()
        startScreenReading()
        startSteering()
        startSwarmWatch()
        startHunch()
        await refreshRepos()
        if !isFixture { _ = await cleanUpRunLeftovers() }
        startSweepSchedule()
    }

    // MARK: Screen reading

    private var screenTask: Task<Void, Never>?
    /// Seconds the reader has ticked; `ScreenReadCadence` spaces the reads of idle sessions that are off screen by it.
    @ObservationIgnored private var screenTick = 0

    /// Once a second, reads the agent pane of sessions whose agent does not report every state, and guesses the
    /// missing ones from the screen. Matching runs off the main actor; a guess never overrides a reported state.
    private func startScreenReading() {
        screenTask?.cancel()
        screenTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                await self?.readScreens()
                self?.screenTick &+= 1
            }
        }
    }

    /// The reason on screen guesses. Only these leave when the screen no longer shows them: a question the turn's last
    /// words asked stays until the agent moves on.
    private static let fromScreen = "from the screen"
    /// The reason on states Hunch read from the screen (`HunchScreen.sessionState`).
    private static let fromHunch = "from the screen (Hunch)"
    /// Turns that went quiet without their end hook (cursor), and when each pane's hooks last spoke.
    var quietTurns = QuietTurn()
    var lastHookAt: [String: Date] = [:]
    /// Each agent's patterns compiled once, and each pane's last guess with the screen it was made from.
    @ObservationIgnored var screenGuesser = ScreenGuesser()

    private func readScreens() async {
        let perf = Perf.begin("readScreens")
        defer { perf.end() }
        // Each pane is read at most once a tick, and only once the cheap checks say it is needed.
        var read: [String: String?] = [:]
        func screen(_ pane: String) -> String? {
            if let known = read[pane] { return known }
            let text = TerminalSurfaces.shared.visibleText(paneID: pane)
            read[pane] = .some(text)
            return text
        }
        // Each live run's last line, for the sidebar and the PR card; set only when it changed.
        let now = Date()
        for (id, live) in liveRuns {
            let text = screen(live.paneID)
            let line = text.flatMap(Runs.lastLine)
            if runLastLines[id] != line { runLastLines[id] = line }
            // A run whose end hook never came (cursor, codex): done once it has worked and gone quiet.
            if let text, live.worked, runStates[live.paneID] == .working,
               let agent = runs.first(where: { $0.id == id })?.agent, QuietTurn.applies(to: agent),
               quietTurns.isQuiet(
                   pane: live.paneID, text: text, lastHook: lastHookAt[live.paneID], now: now, after: QuietTurn.runAfter
               )
            {
                runStates[live.paneID] = .done
                endRun(id)
            }
        }
        for (id, live) in liveReviews {
            guard live.worked, runStates[live.paneID] == .working, QuietTurn.applies(to: live.agent),
                  let text = screen(live.paneID),
                  quietTurns.isQuiet(
                      pane: live.paneID, text: text, lastHook: lastHookAt[live.paneID], now: now,
                      after: QuietTurn.runAfter
                  )
            else { continue }
            runStates[live.paneID] = .done
            endReviewRun(id)
        }
        readWorkerScreens(now: now, screen: screen)
        readWorkerPanesWithHunch(now: now, screen: screen)
        // A session left working without its end hook (cursor, codex): done (guessed) once quiet.
        var quiet: [DomainChange] = []
        for session in sessions where QuietTurn.applies(to: session.agent) && session.state.state == .working {
            guard let layout = layouts[session.id], let (_, paneID) = agentPane(in: layout),
                  let text = screen(paneID),
                  quietTurns.isQuiet(pane: paneID, text: text, lastHook: lastHookAt[paneID], now: now)
            else { continue }
            var updated = session
            updated.state = ObservedState(.done, source: .guessed, reason: "quiet")
            updated.activity = "done · quiet"
            quiet.append(.sessionUpserted(updated))
            recordScreen(of: updated, from: session.state)
        }
        commit(quiet)
        sampleWorkingScreens(now: now)
        // A pane whose screen and agent did not change since the last tick keeps its last guess; only the others are
        // matched, off the main actor.
        var order: [(id: String, reported: Set<AgentState>)] = []
        var panes: [String: String] = [:]
        var known: [String: AgentState?] = [:]
        var work: [(id: String, pane: String, text: String, agent: AgentProfile, compiled: ScreenGuess.Compiled)] = []
        // Sessions skipped as not due keep their last guess; their panes stay in `keep` below.
        var skipped: Set<String> = []
        for session in sessions {
            guard let agent = settings.agent(session.agent) else { continue }
            let reported = ScreenGuess.reported(by: agent.name)
            guard reported.count < 7, let layout = layouts[session.id], let (_, paneID) = agentPane(in: layout) else {
                continue
            }
            // Only the latency of a hidden idle session's guess changes: see `ScreenReadCadence`.
            guard ScreenReadCadence.isDue(
                tick: screenTick, offset: ScreenReadCadence.offset(for: session.id),
                onScreen: session.id == currentSession?.id, working: session.state.state == .working
            ) else {
                skipped.insert(paneID)
                continue
            }
            guard let text = screen(paneID) else { continue }
            order.append((session.id, reported))
            panes[session.id] = paneID
            if let remembered = screenGuesser.remembered(pane: paneID, text: text, agent: agent) {
                known[session.id] = remembered
            } else {
                work.append((session.id, paneID, text, agent, screenGuesser.compiled(for: agent)))
            }
            readWithHunch(pane: paneID, text: text, subject: session.id, now: now)
        }
        screenGuesser.keep(only: Set(panes.values).union(skipped))
        guard !order.isEmpty else { return }
        if !work.isEmpty {
            let matching = work.map { ($0.text, $0.compiled) }
            let fresh = await Task.detached(priority: .utility) {
                matching.map { text, compiled in ScreenGuess.guess(text, compiled: compiled) }
            }.value
            for (item, guess) in zip(work, fresh) {
                screenGuesser.remember(pane: item.pane, text: item.text, agent: item.agent, guess: guess)
                known[item.id] = .some(guess)
            }
        }
        var changes: [DomainChange] = []
        for (id, reported) in order {
            // Only states the agent cannot report are guessed, so such a guess may replace a reported state.
            let patternGuess = (known[id] ?? nil).flatMap { reported.contains($0) ? nil : $0 }
            guard var session = sessions.first(where: { $0.id == id }) else { continue }
            // Where the patterns see nothing, Hunch's reading of the pane (when it reads screens) may.
            let reading = panes[id].flatMap(hunchReading(pane:)).flatMap { $0.counts ? $0 : nil }
            let hunchGuess = patternGuess == nil
                ? reading.flatMap { HunchScreen.sessionState($0, reported: reported) } : nil
            let guess = patternGuess ?? hunchGuess
            // A done Hunch read stays until Hunch reads the agent moving again.
            let moving = reading.map { $0.state == .working || $0.state == .stuck } ?? false
            let next: ObservedState
            if let guess {
                next = ObservedState(
                    guess, source: .guessed, reason: hunchGuess != nil ? Self.fromHunch : Self.fromScreen
                )
            } else if session.state.source == .guessed,
                      session.state.reason == Self.fromScreen || session.state.reason == Self.fromHunch,
                      [.blocked, .asking, .limited].contains(session.state.state)
                      || (session.state.state == .done && session.state.reason == Self.fromHunch && moving)
            {
                // The prompt left the screen: the agent is past it.
                next = ObservedState(.working, source: .guessed, reason: Self.fromScreen)
            } else {
                continue
            }
            guard next.state != session.state.state || next.source != session.state.source else { continue }
            let previous = session.state
            session.state = next
            if next.state == .exited { setSubagents(nil, of: id) }
            if let pane = panes[id] { observePresence(next.state, in: pane) }
            if next.state == .exited { checkConversations(of: [id]) }
            session.activity = "\(next.state.rawValue) · " + (next.reason == Self.fromHunch ? "Hunch" : "guessed")
            changes.append(.sessionUpserted(session))
            recordScreen(of: session, from: previous)
        }
        commit(changes)
    }

    // MARK: Cleanup

    var sweepPlan: SweepPlan {
        Sweep.plan(domain: currentDomain, rule: config.cleanup, lastCommit: lastCommits, now: Clock.now)
    }

    /// What the sweep would remove with cleanup on, whether it is on or not: Autopilot's nudge. No IO.
    var sweepPlanIfOn: SweepPlan {
        var rule = config.cleanup
        rule.enabled = true
        return Sweep.plan(domain: currentDomain, rule: rule, lastCommit: lastCommits, now: Clock.now)
    }

    /// Sweeps hourly unless config asks to be asked first; `gs` always runs one now.
    private func startSweepSchedule() {
        sweepTask?.cancel()
        sweepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                guard let self, config.cleanup.enabled, !self.config.cleanup.askBeforeSweep else { continue }
                await refreshRepos()
                await runSweep(explicit: false)
            }
        }
    }

    func runSweep(explicit: Bool) async {
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        // What get it green runs left behind is heed's own: removed when safe, whatever the cleanup rule says.
        let leftovers = await cleanUpRunLeftovers().filter(\.removed)
        if explicit, !leftovers.isEmpty {
            flash = "removed \(leftovers.count) worktree\(leftovers.count == 1 ? "" : "s") left by runs"
        }
        guard config.cleanup.enabled else {
            if explicit {
                flash = "automatic cleanup is off ([cleanup] enabled, or Settings); dd removes worktrees by hand"
            }
            return
        }
        let plan = sweepPlan
        guard !plan.isEmpty else {
            if explicit { flash = plan.summary }
            return
        }
        await summarizingFirst(plan.removals.map(\.worktree)) {}
        let domain = currentDomain
        let result = await Sweep.execute(plan, domain: domain)
        let chats = plan.chatRemovals
        let (chatChanges, chatFailures) = await Task.detached { Sweep.removeChatFolders(chats, domain: domain) }.value
        let failures = result.failures + chatFailures.map {
            Sweep.Failure(subject: $0, reason: "it could not be removed", detail: $0, noun: "scratch folder")
        }
        commit(result.changes + chatChanges)
        let done = [
            plan.removals.isEmpty ? nil : "\(plan.removals.count) worktree\(plan.removals.count == 1 ? "" : "s")",
            chats.isEmpty ? nil : "\(chats.count) chat scratch folder\(chats.count == 1 ? "" : "s")",
            plan.expired.isEmpty ? nil
                : "\(plan.expired.count) saved archive\(plan.expired.count == 1 ? "" : "s")",
        ].compactMap(\.self).joined(separator: " and ")
        postCleanup(Sweep.Report.make(done: done, failures: failures, notes: result.notes), notes: result.notes)
    }

    /// Says what a cleanup run did: the short line on the card, and for failures the whole entry in the message log.
    private func postCleanup(_ report: Sweep.Report, notes: [String]) {
        for note in notes {
            post(note, severity: .warn, source: "cleanup")
        }
        if let diagnostic = report.diagnostic {
            post(diagnostic, severity: .warn, source: "cleanup")
        } else {
            post(report.headline, severity: report.severity, source: "cleanup")
        }
    }

    // MARK: GitHub

    private var githubTask: Task<Void, Never>?
    /// A fetch from GitHub is running (the status bar's "syncing…").
    private(set) var syncing = false
    /// `refresh.pulls` is re-reading every PR and issue the sessions track (the rail's spinner).
    private(set) var refreshingTracked = false
    /// When a stale tracked PR was last asked for by detail, so one GitHub will not answer for is not asked every tick.
    @ObservationIgnored private var staleAsked: [PullRef: Date] = [:]
    /// One sync at a time; an ask made meanwhile runs after it instead of being dropped.
    private var syncQueue = SyncQueue()
    /// The stamp of the newest sync that brought no new data. `github` keeps the stamp of the sync that last changed
    /// its data, so such a sync changes nothing drawn from the data; what shows when it synced reads `githubNow`.
    private(set) var githubStamp: GitHubSyncStamp?

    /// `github` with the newest sync stamp: when it last synced, and what each source's last fetch brought.
    var githubNow: GitHubState { github.freshened(by: githubStamp) }

    private var syncSchedule = SyncSchedule()

    /// Syncs now and then every `poll_seconds`: what the window shows each time, the rest every fifth time. A failed
    /// sync keeps the cached data and marks it offline.
    private func startGitHubSync() {
        githubTask?.cancel()
        githubTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await syncGitHub(force: false)
                try? await Task.sleep(for: .seconds(syncSchedule.front))
            }
        }
    }

    /// The parts the window is showing now.
    private var frontParts: Set<GitHubPart> {
        switch view {
        // Browse asks GitHub for its own searches, on demand; the sync's poll does not touch them.
        case .browse: []
        // Sessions show their PRs' state; Repos and History their PR numbers.
        case .sessions, .prs, .watch, .repos, .notes, .history, .autopilot, .autopilotWhere, .autopilotRepo,
             .autopilotDone: [.pulls]
        // Goals show their sessions' PRs, merged or not.
        case .goals: [.pulls]
        case .log, .ledger, .dashboard, .mindmap, .standup, .telemetry, .audit, .trace, .recall: []
        }
    }

    /// `force` (gr refresh, :github.sync, signing in): every part. Otherwise what is due; `parts` asks for some now.
    /// Asked while a sync runs, it runs once that one ends (asks made meanwhile merged into one).
    func syncGitHub(force: Bool = true, parts wanted: Set<GitHubPart> = []) async {
        guard !isFixture, var request = syncQueue.ask(SyncRequest(force: force, parts: wanted)) else { return }
        while true {
            await runSync(request)
            guard let next = syncQueue.finished() else { return }
            request = next
        }
    }

    private func runSync(_ request: SyncRequest) async {
        syncSchedule.front = TimeInterval(config.githubPollSeconds)
        let schedule = syncSchedule
        let front = frontParts
        let parts = request.parts { force in schedule.due(now: Date(), front: front, force: force) }
        guard !parts.isEmpty else {
            await refreshWatchedDetails()
            return
        }
        syncing = true
        defer { syncing = false }
        let previous = githubNow
        let tracked = Array(Set(sessions.flatMap(\.trackedPRs)))
        do {
            let state = try await GitHub.sync(
                parts: parts, tracked: tracked, previous: previous,
                maxAgeDays: config.attention.maxAgeDays, caller: "github.sync"
            )
            syncSchedule.fetched(parts, at: Date())
            let pullChanges = PullTracking.changes(sessions: sessions, pulls: state.pulls, worktrees: worktrees)
            if state.sameData(as: github) {
                // Nothing new: only the stamp moves. It is saved as every sync is, and the domain is left alone.
                githubStamp = state.stamp
                if let store { Task { await store.apply([.githubSynced(state)], quiet: true) } }
                commit(pullChanges)
            } else {
                commit([.githubSynced(state)] + pullChanges)
            }
            await refreshWatchedDetails()
            await refreshIssueInfo()
            noteAsks()
            syncGoalMirrors()
            syncGoalSources()
        } catch {
            var offline = previous
            offline.status = .offline("\(error)")
            commit(.githubSynced(offline))
        }
    }

    /// `refresh.pulls`: re-reads every PR and issue the sessions track, now. The sync reads each PR out of the open
    /// search or the tracked query (in chunks); one it could not read gets a detail fetch, and the issues' titles and
    /// states are read again whatever their age. The result is one quiet line.
    func refreshTracked() async {
        guard !isFixture, !refreshingTracked else { return }
        refreshingTracked = true
        let perf = Perf.begin("refresh.tracked")
        defer {
            perf.end()
            refreshingTracked = false
        }
        let started = Date()
        let tracked = Set(sessions.flatMap(\.trackedPRs))
        let issueRefs = Set(sessions.flatMap(issues(of:)))
        await syncGitHub(force: true)
        // A sync already running took the ask and returns at once: wait for it, and the one it ran next.
        let syncDeadline = Date().addingTimeInterval(90)
        while syncQueue.running, Date() < syncDeadline {
            try? await Task.sleep(for: .milliseconds(200))
        }
        // Whatever the sync could not read: ask for each one's detail, which adopts its state.
        let unread = tracked.filter { (githubNow.syncedAt(of: $0) ?? .distantPast) < started }
        for ref in unread.prefix(20) {
            fetchDetail(ref)
        }
        let deadline = Date().addingTimeInterval(30)
        while !loadingDetails.isEmpty, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(200))
        }
        await refreshIssueInfo(force: Array(issueRefs))
        let missed = tracked.count { (githubNow.syncedAt(of: $0) ?? .distantPast) < started }
        let pullWord = tracked.count == 1 ? "pull request" : "pull requests"
        flash = missed == 0
            ? "refreshed \(tracked.count) \(pullWord) and \(issueRefs.count) issue\(issueRefs.count == 1 ? "" : "s")"
            : "refreshed \(tracked.count - missed) of \(tracked.count) \(pullWord): \(missed) could not be read"
    }

    /// Switching to a view whose data is older than a poll fetches it right away instead of on the next tick.
    private func viewChangedForSync() {
        guard !isFixture, githubNow.syncedAt != nil else { return }
        let due = syncSchedule.due(now: Date(), front: frontParts).intersection(frontParts)
        if !due.isEmpty { Task { await syncGitHub(parts: due) } }
    }

    // MARK: Resume on launch

    /// Works out what to resume (checking which agent sessions still exist, off the main actor) and asks, resumes or
    /// does nothing, per `resumeOnLaunch`.
    /// `asked`: `:resume`, which always shows the dialog (never resuming silently) and says when there is nothing.
    private func offerResume(domain: Domain, asked: Bool = false) async {
        guard asked || settings.resumeOnLaunch != .never, !domain.sessions.isEmpty else {
            if asked { flash = "no sessions to resume" }
            return
        }
        guard !isFixture else {
            if asked { showResumeForFixture() }
            return
        }
        let settings = settings
        let integration = integration
        let found = await Task.detached(priority: .userInitiated) {
            Resume.candidates(domain: domain, settings: settings, integration: integration) { session in
                let directory = domain.layouts[session.id]?.tabs.first?.tree.panes.first?.directory ?? ""
                return AgentIntegration.hasSession(
                    agent: session.agent,
                    id: session.agentSessionID ?? "",
                    directory: directory
                )
            }
        }.value
        // An agent whose pane's zmx session is alive never stopped: its pane reattaches, there is nothing to resume.
        let live = TerminalSurfaces.shared.livePanes
        // Sessions on hosts are never resumed: with zmx there their agents never stopped, and without it there is
        // nothing to resume into.
        let remote = Set(domain.sessions.filter { $0.host != nil }.map(\.id))
        let candidates = found.filter { candidate in
            guard !remote.contains(candidate.id) else { return false }
            guard let layout = domain.layouts[candidate.id],
                  let (_, paneID) = agentPane(in: layout) else { return true }
            return !live.contains(paneID)
        }
        guard !candidates.isEmpty else {
            if asked { flash = "nothing to resume: every session's agent is running or gone" }
            return
        }
        if settings.resumeOnLaunch == .always, !asked {
            resumeSessions(candidates.filter(\.resumesWithoutAsking))
        } else {
            resume = ResumeForm(candidates: candidates)
        }
    }

    /// Fixture: open on the resume dialog for the fixture's sessions, without checking any files.
    func showResumeForFixture() {
        resume = ResumeForm(candidates: Resume.candidates(
            domain: Domain(sessions: sessions, layouts: layouts), settings: settings, integration: integration
        ))
    }

    private func handleResume(_ stroke: KeyStroke) {
        guard var form = resume else { return }
        switch form.handle(stroke) {
        case .handled:
            resume = form
        case let .resume(chosen):
            resume = nil
            resumeSessions(chosen)
        case .startEmpty:
            resume = nil
        }
    }

    /// A click on a row of the resume dialog: the cursor goes there and its tick flips.
    func clickResume(row index: Int) {
        guard var form = resume else { return }
        form.click(index)
        resume = form
    }

    /// Starts each chosen session's agent pane on its resume (or fresh) command, now, even off screen. `restarting`
    /// (`session.reconnect`): the pane's process ends first, its zmx session too, whether or not it still runs.
    func resumeSessions(_ chosen: [ResumeCandidate], restarting: Bool = false) {
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        for candidate in chosen {
            guard var layout = layouts[candidate.id], var session = sessions.first(where: { $0.id == candidate.id })
            else { continue }
            guard let (tabIndex, paneID) = agentPane(in: layout) else {
                flash = "\(session.title) has no pane to start \(session.agent) in"
                continue
            }
            layout.tabs[tabIndex].tree = layout.tabs[tabIndex].tree.updating(paneID) { $0.command = candidate.command }
            // What was run is on the session's activity, so a pane that shows nothing is not a mystery.
            let ran = " · ran " + String(candidate.command.posix.prefix(200))
            session.record(
                restarting ?
                    (candidate.startsFresh ? "restarted to reconnect · started fresh" : "restarted to reconnect") + ran
                    : candidate.startsFresh ? "relaunched · started fresh" + ran : "resumed after restart" + ran
            )
            session.state = ObservedState(.idle, source: .guessed, reason: restarting ? "reconnecting" : "resuming")
            commit([.layoutChanged(session: session.id, layout), .sessionUpserted(session)])
            TerminalSurfaces.shared.autostartPanes.insert(paneID)
            agentPresence.started(paneID)
            if let pane = layout.tabs[tabIndex].tree.panes.first(where: { $0.id == paneID }) {
                if restarting {
                    TerminalSurfaces.shared.restart(pane, sessionID: session.id)
                } else {
                    TerminalSurfaces.shared.prepare(pane, sessionID: session.id)
                }
            }
            // A restarted agent's last state is one heed did not hear: nothing says it was mid-turn.
            if !restarting, candidate.mode == .resumeThenContinue, !settings.continuePrompt.isEmpty {
                pendingContinue.insert(session.id)
            }
        }
        if !chosen.isEmpty, !restarting { flash = "resumed \(chosen.count) session\(chosen.count == 1 ? "" : "s")" }
    }

    /// A pane's command was not started (its folder is gone): the session says so, since the pane is a plain shell.
    func commandSkipped(in pane: String, _ why: String) {
        guard let id = layouts.first(where: { $0.value.tabs.contains { $0.tree.panes.contains { $0.id == pane } } })?
            .key,
            var session = sessions.first(where: { $0.id == id })
        else { return }
        session.record("agent not started in its pane: \(why)")
        commit(.sessionUpserted(session))
        flash = "\(session.title): agent not started, \(why)"
    }

    /// The pane the agent runs in: the first `.agent` pane, else the first pane. A run's tab is never it.
    func agentPane(in layout: SessionLayout) -> (Int, String)? {
        for (index, tab) in layout.tabs.enumerated() {
            if let pane = tab.tree.panes.first(where: { $0.role == .agent && !runPanes.contains($0.id) }) {
                return (index, pane.id)
            }
        }
        return layout.tabs.first?.tree.panes.first.map { (0, $0.id) }
    }

    // MARK: Config

    /// Loads config.toml (writing the commented default the first time) and reloads it whenever it is saved.
    private func startConfig() {
        let watcher = ConfigWatcher(file: configFile) { [weak self] text in
            Task { @MainActor in self?.applyConfig(source: text) }
        }
        configWatcher = watcher
        applyConfig(source: watcher.start())
        configCreatedThisLaunch = watcher.createdFile
        if watcher.createdFile { showFirstRun() }
    }

    /// Opens the first-run screen and fills it in as gh and the agent lookups answer.
    func showFirstRun(report: FirstRunReport? = nil) {
        firstRun = report ?? FirstRunReport()
        guard report == nil, !isFixture else { return }
        // Re-checks every few seconds while the screen is open, so `gh auth login` or installing an agent in another
        // terminal shows up without a restart.
        firstRunTask?.cancel()
        firstRunTask = Task { [weak self] in
            while !Task.isCancelled, self?.firstRun != nil {
                await self?.refreshFirstRun()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private var firstRunTask: Task<Void, Never>?
    private(set) var firstRunChecking = false

    /// Gathers the report again (`r`, or on its own every few seconds). Signing in to gh starts a GitHub sync now.
    func refreshFirstRun() async {
        guard firstRun != nil, !firstRunChecking else { return }
        firstRunChecking = true
        defer { firstRunChecking = false }
        let wasSignedIn = firstRun?.githubUser != nil
        let gathered = await FirstRunReport.gather(agents: settings.agents)
        guard firstRun != nil else { return }
        firstRun = gathered
        if !wasSignedIn, gathered.githubUser != nil { await syncGitHub() }
    }

    /// Every org Heed shows: repos, sessions, GitHub items.
    private func loadAvatars() {
        guard !isFixture else { return }
        let orgs = repos.map(\.repo.org) + sessions.flatMap(\.repos).map(\.org) + github.pulls.map(\.ref.repo.org)
            + github.issues.map(\.repo.org)
        // "local" stands for repos without a GitHub remote; github.com/local is someone else.
        Avatars.shared.load(orgs.filter { $0 != "local" })
    }

    func applyConfig(source: String) {
        let (decoded, problems) = ConfigLoader.decode(source)
        configProblems = problems
        configTable = (try? TOMLDocument(source))?.root ?? TOMLTable()
        guard let decoded else { return }
        let toolsChanged = decoded.tools != config.tools
        let pilotChanged = decoded.pilot != config.pilot
        config = decoded
        settings = decoded.work
        hunch.checkpointID = decoded.hunch.effectiveCheckpoint
        applyGoalPointers()
        applyRoutes()
        if !isFixture {
            TerminalSurfaces.shared.persist = ZmxHealth.decide(decoded.work.persist, health: zmxHealth)
            Updater.shared.report = { [weak self] event in
                guard let self else { return }
                updateState = updateState.applying(event)
            }
            Updater.shared.apply(decoded.updates)
        }
        let built = decoded.keymaps()
        engine.setKeymaps(built.keymaps, scoped: built.scoped)
        updateScope()
        keyProblems = built.problems
        Palette.shared.apply(decoded)
        if !isFixture { AppearanceControl.apply(decoded.appearance, darkTerminal: decoded.darkTerminal) }
        FrostedState.shared.apply(tint: decoded.frostedTint, remember: !isFixture)
        let zenChoice = ProcessInfo.processInfo.environment["HEED_ZEN_APPEARANCE"]
            .flatMap(ZenAppearance.init(rawValue:))
            ?? decoded.zenAppearance
        if zenChoice != zenAppearance {
            zenAppearance = zenChoice
            if zen.quiet { applyZenField() }
        }
        if !isFixture {
            let shortcuts: [(GlobalHotKey.Name, String, () -> Void)] = [
                (.startWork, decoded.globalStartWork, { [weak self] in self?.openStandaloneStartWork() }),
                (.activate, decoded.globalActivate, { [weak self] in self?.activateHeed() }),
            ]
            for (name, notation, action) in shortcuts {
                if let problem = GlobalHotKey.register(name, notation, action: action) {
                    configProblems.append(ConfigProblem(path: "", message: problem))
                }
            }
        }
        updateOutsideWindow()
        if toolsChanged, !isFixture { Task { await detectTools() } }
        // PRs nobody set by hand follow the new pilot settings.
        if pilotChanged { settlePilots() }
        configureLLM()
        applyTelemetrySettings()
        integration.recallMCP = config.recall.mcp && !isFixture && Helper.path != nil
        reconcileConnect()
    }

    /// `[tools] zmx` (a path, or a name on the search path), else zmx on the search path.
    static func locateZmx(_ configured: String, searchPath: [String]) -> String? {
        let name = configured.isEmpty ? "zmx" : (configured as NSString).expandingTildeInPath
        if name.contains("/") { return FileManager.default.isExecutableFile(atPath: name) ? name : nil }
        return searchPath.lazy.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Finds git and gh (config, login shell PATH, usual places) and hands the search path to new panes.
    func detectTools(force: Bool = false) async {
        let report = await ToolLocator.shared.configure(config.tools, force: force)
        tools = report
        TerminalSurfaces.shared.searchPath = report.pathVariable
        // zmx is yours to install: `[tools] zmx`, or found on the search path like any tool, never shipped with heed.
        TerminalSurfaces.shared.zmxPath = Self.locateZmx(config.tools.zmx, searchPath: report.searchPath)
        // Tailscale is yours too: `[tools] tailscale`, the search path, else the Mac app's own binary.
        tailscalePath = TailscaleCLI.locate(config.tools.tailscale, searchPath: report.searchPath)
        await TailscaleCLI.shared.configure(config.tools.tailscale)
        await refreshTailnet(fresh: true)
        // Checked the way panes use it; `persist = "auto"` uses it only when it works.
        let health = await ZmxCheck.run(zmx: TerminalSurfaces.shared.zmxPath)
        zmxHealth = health
        TerminalSurfaces.shared.persist = ZmxHealth.decide(settings.persist, health: health)
        if settings.persist == .zmx, TerminalSurfaces.shared.zmxPath == nil {
            flash = "persist = \"zmx\" but zmx is not installed: \(ZmxInstall.mac.joined(separator: "; ")) (panes stay plain shells until then)"
        }
        if force {
            flash = report.problems.first
                ?? report.tools.map { "\($0.name): \(Paths.abbreviate($0.path ?? "?"))" }.joined(separator: "  ")
        }
    }

    /// Settings writes one value into config.toml; the watcher picks the change up like any other edit.
    /// Removes a key from config.toml: an org or repo override going back to what it inherits.
    func unsetConfig(_ path: [String]) {
        do {
            try ConfigWatcher.remove(path, in: configFile)
        } catch {
            flash = "could not write config.toml: \(error)"
        }
    }

    /// The text config.toml has at `path`, refused or not; nil when it has none there, or not text.
    func configValue(_ path: [String]) -> String? {
        configTable.value(at: path)?.string
    }

    /// Autopilot's switches: written to config.toml like Settings' (the watcher reloads it), or in the fake world,
    /// where nothing is written, applied to the config in memory as reading the file back would.
    func writeAutopilot(_ writes: [AutopilotSwitch.Write]) {
        if isFixture {
            AutopilotSwitch.apply(writes, to: &config)
            settings = config.work
            settlePilots()
            return
        }
        for write in writes {
            if let value = write.value { setConfig(write.path, value) } else { unsetConfig(write.path) }
        }
    }

    func setConfig(_ path: [String], _ value: TOMLValue, multiline: Bool = false) {
        do {
            try ConfigWatcher.set(path, to: value, multiline: multiline, in: configFile)
        } catch {
            flash = "could not write config.toml: \(error)"
        }
    }

    // MARK: Hooks

    private func startHooks() {
        let server = HookServer()
        do {
            try server.start()
        } catch {
            flash = "hooks: \(error)"
            return
        }
        hookServer = server
        startControl()
        startDeliveryReceipts()
        Task {
            for await message in server.messages {
                receive(message)
            }
        }
        installCursorHooksEverywhere()
    }

    /// Cursor reads hooks only from a worktree's `.cursor/hooks.json`, so every local worktree a session has gets
    /// one, whatever agent it started with: cursor started there by hand reports too. Outside a heed pane the hook
    /// does nothing.
    private func installCursorHooksEverywhere() {
        guard !isFixture else { return }
        let heed = integration.heedBinary
        let paths = worktrees.filter { worktree in
            worktree.location.isLocal && sessions.contains { $0.owns(worktree) }
        }.map(\.path)
        Task.detached(priority: .utility) {
            for path in paths {
                try? AgentIntegration.installCursorHooks(worktree: path, heed: heed)
            }
        }
    }

    /// What hooks sent while heed was not running (`HookSpool`), in order, as if it arrived now. A notice or a task's
    /// exit code from then is no news any more.
    private func receiveSpooled() async {
        let spool = HookSpool.path(forSocket: HeedEnvironment.defaultSocketPath())
        let messages = await Task.detached(priority: .userInitiated) { HookSpool.drain(spool) }.value
        for message in messages {
            switch message.kind {
            case .notify, .taskExit: continue
            default: receive(message)
            }
        }
    }

    /// A hook message heed did not take: still not taken, but a session heed has, from its agent pane, says so
    /// (`Unheard`), so it is not filed by a state its agent stopped reporting. Kept for this run only, never committed.
    private func noteUnheard(_ message: HookMessage) {
        guard let reason = Unheard.reason(
            token: message.token, session: message.session, pane: message.pane, keys: PaneTokens.keys
        ), let index = sessions.firstIndex(where: { $0.id == message.session }) else { return }
        if let pane = message.pane, retiredPanes.contains(pane) { return }
        let agentPane = layouts[message.session].flatMap { agentPane(in: $0)?.1 }
        guard let unheard = Unheard.noting(
            reason, pane: message.pane, agentPane: agentPane, on: sessions[index].unheard, at: Clock.now
        ) else { return }
        sessions[index].unheard = unheard
    }

    /// A message heed took: its pane is heard again.
    private func heard(_ message: HookMessage) {
        guard let index = sessions.firstIndex(where: { $0.id == message.session }),
              let unheard = sessions[index].unheard,
              Unheard.heard(pane: message.pane, on: unheard) == nil else { return }
        sessions[index].unheard = nil
    }

    /// One message from an agent's hook, applied to its session. Only from the pane it says it is from: its token
    /// must be heed's for that session and pane (`SessionKeys`).
    func receive(_ message: HookMessage) {
        let route = HookRouter.route(
            verified: PaneTokens.keys.verifies(message.token, session: message.session, pane: message.pane),
            pane: message.pane,
            panes: HookRouter.Panes(
                retired: retiredPanes, reviews: reviewPanes, workers: workerPanes, runs: runPanes
            )
        )
        if route == .unheard { return noteUnheard(message) }
        heard(message)
        if route == .retired { return }
        if let pane = message.pane {
            lastHookAt[pane] = message.sentAt
            noteInbox(message, pane: pane)
        }
        settleApprovals(by: message)
        guard var session = sessions.first(where: { $0.id == message.session }) else { return }
        if case let .toolCall(call) = message.kind { auditToolCall(call, message: message, session: session) }
        if case let .origin(report) = message.kind { noticeOrigin(report, message: message, session: session) }
        switch route {
        case let .review(pane): return receiveReview(message, pane: pane)
        case let .worker(pane): return receiveWorker(message, pane: pane)
        case let .run(pane): return receiveRun(message, pane: pane)
        case .unheard, .retired, .session: break
        }
        // Another agent took over the pane (you quit one and started another there): the session follows it, so its
        // screen is read and its turns judged as that agent's.
        if let agent = HookRouter.takeover(
            by: message.agent, current: session.agent, known: { self.settings.agent($0) != nil }
        ) {
            session.agent = agent
            session.record("\(agent) took over in its pane")
            commit(.sessionUpserted(session))
        }
        guard let kind = throughSubagents(message, session: session) else { return }
        noteAgent(kind, pane: message.pane, session: session)
        noteOwnerHook(kind, session: session)
        switch kind {
        case .state, .guess, .atPrompt:
            guard let turn = HookRouter.session(
                kind, current: session.state, resets: session.usage?.resetText(now: message.sentAt)
            ) else { return }
            let next = turn.state
            let state = next.state, reason = next.reason
            let previous = session.state
            session.state = next
            planNeeds(session: session.id, state: state)
            recordScreen(of: session, from: previous)
            session.activity = reason.map { "\(state.rawValue) · \($0)" } ?? state.rawValue
            session.lastActivity = message.sentAt
            events[session.id] = AgentEvent.log(
                events[session.id] ?? [], adding: AgentEvent(at: message.sentAt, state: state, reason: reason)
            )
            if turn.settles {
                let waiting = pendingDelivery.filter { session.trackedPRs.contains($0) }
                let notes = pendingNotes.contains(session.id)
                let id = session.id
                Task { @MainActor in
                    for ref in waiting {
                        self.deliver(ref, explicit: false)
                    }
                    if notes { self.deliverNotes(id, explicit: false) }
                }
            }
            if turn.continues, handoverTyping[session.id] != nil, let layout = layouts[session.id],
               let (_, paneID) = agentPane(in: layout)
            {
                deliverHandoverBrief(session: session.id, pane: paneID)
            }
            if turn.continues, pendingContinue.remove(session.id) != nil,
               let layout = layouts[session.id], let (_, paneID) = agentPane(in: layout)
            {
                // Typed as soon as it is idle, as it always was (no typing grace), and never through its channel:
                // Claude
                // can hold a message from its inbox for your approval, and a resumed agent would sit waiting for it.
                let prompt = settings.continuePrompt, id = session.id
                Task { @MainActor in
                    let outcome = await self.sendToAgent(
                        .owner(prompt), pane: paneID, state: .idle, lastTyped: nil, viaChannel: false
                    )
                    guard var sent = self.sessions.first(where: { $0.id == id }) else { return }
                    // A continue that was not sent says so on the session, since nothing retries it.
                    sent.record(
                        outcome.sent
                            ? "sent “\(prompt)”" + (outcome == .typed(fallback: nil) ? "" : " · \(outcome.summary)")
                            : "did not send “\(prompt)” after the resume · \(outcome.summary)"
                    )
                    self.commit(.sessionUpserted(sent))
                }
            }
        case let .title(title):
            session.title = title
        case let .prAdd(url):
            // Sent by the agent's hooks when it opened a PR (or by `heed pr add`).
            guard let pull = PullRef(url: url), session.track(pull, because: "opened by \(session.agent)") else {
                return
            }
            planLink(PlanLink(kind: .pull, ref: pull.description), session: session.id)
            // The agent that opened it is the one that tracks it.
            commit(PullOwnership.release(pull, besides: session, in: sessions, at: Clock.now))
            logPilot(pull, .watch, "opened by \(session.agent) in \(session.title)")
            fetchDetail(pull)
        case let .issueAdd(url):
            guard let issue = IssueRef(url: url), !session.issues.contains(issue) else { return }
            planLink(PlanLink(kind: .issue, ref: issue.description), session: session.id)
            session.issues.append(issue)
            session.hiddenIssues.removeAll { $0 == issue }
            session.record("linked \(issue.repo.name)#\(issue.number)")
            Task { await refreshIssueInfo(force: [issue]) }
        case let .agentSession(id, _):
            session.agentSessionID = id
            conversationChecks.forget(session.id)
            checkConversations(of: [session.id])
        case let .notify(text):
            flash = "\(session.title): \(text)"
            return
        case let .taskExit(code):
            if let pane = message.pane {
                taskResults[pane] = code
                runFinished(pane: pane, code: code)
            }
            return
        case let .usage(report):
            let usage = (session.usage ?? AgentUsage()).applying(report)
            guard usage != session.usage else { return }
            session.usage = usage
        case let .lastMessage(text):
            guard text != session.lastMessage else { return }
            session.lastMessage = text
        case let .plan(report):
            receivePlan(report, session: session, agent: message.agent)
            return
        case .subagent, .subagentState, .subagentsEnded, .toolCall, .inbox, .origin, .prompt, .answered:
            return
        }
        commit(.sessionUpserted(session))
    }

    /// A reviewer's hooks: its turn over ends it, as a run's does.
    private func receiveReview(_ message: HookMessage, pane: String) {
        guard let id = liveReviews.first(where: { $0.value.paneID == pane })?.key, let live = liveReviews[id] else {
            return
        }
        switch HookRouter.review(message.kind, worked: live.worked) {
        case .ignore: return
        case .didNotStart: return endReviewRun(id, failure: "it did not start")
        case let .turn(turn):
            runStates[pane] = turn.state
            if turn.state == .working { liveReviews[id]?.worked = true }
            if turn.ended { endReviewRun(id) }
        }
    }

    /// A run's hooks: its own state, not the session's. Its turn over (idle after working, or exited) ends it, question
    /// or not: nobody is there to answer it. Asking or blocked shows the session in Needs you (through
    /// `sessionPilot`).
    private func receiveRun(_ message: HookMessage, pane: String) {
        // Its agent's last words (the exit as its tab closes) come after the run ended: nobody's news.
        guard let id = liveRuns.first(where: { $0.value.paneID == pane })?.key, let live = liveRuns[id] else { return }
        let record = runs.first(where: { $0.id == id })
        switch HookRouter.run(message.kind, worked: live.worked, recorded: record.map(\.usage)) {
        case .ignore: return
        case .setupFailed:
            let setup = settings.setup.commands(for: live.ref.repo) ?? []
            endRun(id, outcome: .failed(WorktreeSetup.failureReason(setup)))
        case let .usage(usage):
            guard var run = record else { return }
            run.usage = usage
            commit(.runUpdated(run))
        case let .turn(turn):
            // Only a run's state decides the sidebar (asking or blocked is Needs you): the next tool of a working turn
            // leaves it as it was.
            let changed = runStates[pane] != turn.state
            runStates[pane] = turn.state
            if turn.state == .working { liveRuns[id]?.worked = true }
            if changed { rebuildList() }
            if turn.ended { endRun(id) }
        }
    }

    /// Keeps the session's subagents up to date from one message, and says what is left of it for the session's own
    /// state: a subagent's start or stop leaves nothing (nil), its states only what `Subagents` allows, and the main
    /// thread's turn ending while subagents still run keeps the session working.
    private func throughSubagents(_ message: HookMessage, session: Session) -> HookMessage.Kind? {
        var tracker = subagentTrackers[session.id] ?? Subagents()
        tracker.dropStale(now: message.sentAt)
        defer { setSubagents(tracker, of: session.id) }
        switch message.kind {
        case let .subagent(id, type, started):
            if started { tracker.start(id: id, type: type, at: message.sentAt) } else { tracker.stop(id: id) }
            return nil
        case .subagentsEnded:
            tracker.clear()
            return nil
        case let .subagentState(state, reason, id, type):
            tracker.seen(id: id, type: type, at: message.sentAt)
            return tracker.fromSubagent(state, reason: reason, id: id, current: session.state)
                .map { .state($0.state, reason: $0.reason) }
        case let .state(state, reason):
            let next = tracker.main(state, reason: reason)
            return .state(next.state, reason: next.reason)
        case .guess:
            _ = tracker.main(.asking, reason: nil)
            return message.kind
        case .atPrompt:
            // Sitting at its prompt with subagents in the background is still working.
            return tracker.isEmpty ? message.kind : nil
        default:
            return message.kind
        }
    }

    func flush() async {
        await store?.flushAll()
        await CallLog.active?.flush()
    }

    private func rebuildList() {
        let perf = Perf.begin("rebuildList")
        defer { perf.end() }
        // The selection is a session, not a row. A session moving between groups (parked to working, say) reorders
        // the list; the cursor follows the session it was on, so what you look at and type into never changes under
        // you. Read before the rebuild: `currentSession` still indexes the old list here.
        rebuildingList = true
        // One rebuild asks for a PR's pilot state from each of its sessions' rows, sizes and close checks: once each.
        pilotMemo = PilotMemo()
        defer {
            rebuildingList = false
            pilotMemo = nil
        }
        let selected = currentSession?.id
        let hold = currentSession.flatMap { session in
            list.group(of: session.id).map {
                SessionHold(id: session.id, group: $0, pinned: session.pinned, parked: session.parked)
            }
        }
        let filter = sessionFilter
        let query = FilterScope.sessions.query(filter)
        // A filter shows what matches: nothing it finds is folded away.
        list = SessionList(
            filter.isEmpty ? sessions : sessions.filter { session in
                query.matches(
                    fields: [session.title, session.worktreeName, session.branch, session.agent, session.location.label]
                        + session.repos.map(\.name) + session.trackedPRs.map { "#\($0.number)" },
                    row: sessionFacets(session, query: query)
                )
            },
            pilot: sessionPilot,
            hold: hold,
            view: sessionsView,
            size: { [unowned self] in
                pendingChanges(of: $0).lines ?? 0
            },
            closable: { [unowned self] in
                closeReadiness(of: $0) != nil
            }, folded: filter.isEmpty ? sessionFolds.folded : [],
            goal: { [unowned self] in goals.snapshot.goal(of: $0)?.title }
        )
        if let selected, let index = list.index(of: selected) {
            cursor = index
        } else {
            cursor = min(cursor, max(list.ordered.count - 1, 0))
        }
        heldSession = currentSession?.id
        sessionSelection.reconcile(with: list.ordered.map(\.id))
        publishControl()
        if !replacingDomain { noteOtherNeeds() }
    }

    private func replace(with domain: Domain) {
        // Fixtures and old caches have sessions without ids; the load gives them theirs, this covers the rest.
        let domain = domain.sessions.contains { $0.shortID == nil } ? domain.assigningSessionIDs() : domain
        replacingDomain = true
        defer {
            replacingDomain = false
            noteOtherNeeds(seen: true)
        }
        listRebuild.batch { replaceParts(with: domain) }
        cursor = min(cursor, max(list.ordered.count - 1, 0))
    }

    private func replaceParts(with domain: Domain) {
        sessions = domain.sessions
        // Helper tabs do not come back: a PR that still needs work gets a fresh one on its next round.
        layouts = isFixture ? domain.layouts : domain.layouts.mapValues { layout in
            var layout = layout
            let keep = layout.tabs.filter { !$0.tree.panes.allSatisfy { $0.role == .helper } }
            if keep.count != layout.tabs.count, !keep.isEmpty {
                layout.tabs = keep
                layout.activeTab = min(layout.activeTab, keep.count - 1)
            }
            return layout
        }
        repos = domain.repos
        worktrees = domain.worktrees
        history = domain.history
        github = domain.github
        pullDetails = domain.pullDetails
        feedback = domain.feedback
        pilotLog = domain.pilotLog
        mergeRuns = domain.mergeRuns
        runs = domain.runs
        archives = domain.archives
        registeredWorktrees = domain.registeredWorktrees
    }

    /// The one way the domain changes. Only properties that actually changed are written, so only their readers redraw.
    func commit(_ changes: [DomainChange]) {
        guard !changes.isEmpty else { return }
        let perf = Perf.begin("commit")
        defer { perf.end() }
        let before = currentDomain
        // A session gets its constant id here, once, whichever path made it; the store applies what carries it.
        let changes = SessionIDs.assigning(changes, in: before, reservedFirst: sessionIDReservedFirst)
        let after = before.applying(changes)
        let historyChanged = after.history != before.history
        let githubChanged = after.github != before.github
        let detailsChanged = after.pullDetails != before.pullDetails
        let sessionsChanged = after.sessions != before.sessions
        // The next tool of a working turn: only what an agent is doing changed. What the notices below look for (a
        // PR, a title, a turn's end, a new session) cannot have.
        let activityOnly = sessionsChanged && !historyChanged && !githubChanged && !detailsChanged
            && after.feedback == before.feedback && Self.onlyActivity(changes, before: before, after: after)
        listRebuild.batch {
            write(after, over: before, changed: (historyChanged, githubChanged, detailsChanged, sessionsChanged))
        }
        if let store { Task { await store.apply(changes, quiet: activityOnly) } }
        if !replacingDomain, !activityOnly, historyChanged || githubChanged || detailsChanged || sessionsChanged {
            noticeLedger(before: before, after: after)
        }
        if !replacingDomain, !activityOnly, sessionsChanged || githubChanged {
            noticeNaming(before: before, after: after)
        }
        if !replacingDomain, !activityOnly, sessionsChanged { noticeTurnEnds(before: before, after: after) }
        if !replacingDomain, !activityOnly, sessionsChanged { noticeAuditSessions(before: before, after: after) }
        if !replacingDomain, sessionsChanged || after.worktrees != before.worktrees {
            noticeSessionPanel(before: before, after: after)
        }
        if !replacingDomain, githubChanged || sessionsChanged { noticeGoalPulls() }
        if !replacingDomain, detailsChanged || githubChanged || after.repos != before.repos
            || after.worktrees != before.worktrees { noticeOrigins() }
        if !replacingDomain, githubChanged || detailsChanged || sessionsChanged { noticeRecallFeed() }
        if !replacingDomain, githubChanged { tickSwarms() }
        if !replacingDomain, after.worktrees != before.worktrees || sessionsChanged { noticeUndoes() }
        if !replacingDomain, !activityOnly, sessionsChanged { noticeGoalAttach(before: before, after: after) }
    }

    /// Whether every change is a session that was there and changed only in what its agent is doing.
    private static func onlyActivity(_ changes: [DomainChange], before: Domain, after: Domain) -> Bool {
        changes.allSatisfy { change in
            guard case let .sessionUpserted(session) = change, let old = before.session(session.id),
                  let new = after.session(session.id) else { return false }
            return new.changedOnlyActivity(from: old)
        }
    }

    /// The parts of `after` that differ from `before`, each written once, so only their readers redraw.
    private func write(
        _ after: Domain, over before: Domain,
        changed: (history: Bool, github: Bool, details: Bool, sessions: Bool)
    ) {
        let (historyChanged, githubChanged, detailsChanged, sessionsChanged) = changed
        if historyChanged { history = after.history }
        if githubChanged { github = after.github }
        if after.repos != before.repos || after.github.pulls != before.github.pulls { loadAvatars() }
        if detailsChanged { pullDetails = after.pullDetails }
        if after.feedback != before.feedback { feedback = after.feedback }
        if after.pilotLog != before.pilotLog { pilotLog = after.pilotLog }
        if after.mergeRuns != before.mergeRuns { mergeRuns = after.mergeRuns }
        if after.runs != before.runs { runs = after.runs }
        if after.archives != before.archives { archives = after.archives }
        if after.registeredWorktrees != before.registeredWorktrees {
            registeredWorktrees = after.registeredWorktrees
            rebuildWorktreeRows()
        }
        if sessionsChanged { sessions = after.sessions }
        if after.layouts != before.layouts { layouts = after.layouts }
        if after.repos != before.repos { repos = after.repos }
        if after.worktrees != before.worktrees { worktrees = after.worktrees }
    }

    func commit(_ change: DomainChange) { commit([change]) }

    var currentDomain: Domain {
        Domain(
            repos: repos, worktrees: worktrees, sessions: sessions, layouts: layouts, history: history, github: github,
            pullDetails: pullDetails, feedback: feedback, pilotLog: pilotLog,
            mergeRuns: mergeRuns, registeredWorktrees: registeredWorktrees, runs: runs, archives: archives
        )
    }

    /// The rescan going now: a newer one cancels it, so pressing `r` twice does not leave two walking the disk.
    @ObservationIgnored private var rescanTask: Task<Void, Never>?
    /// When each worktree's status was last read (not kept across launches): the stalest are read first.
    @ObservationIgnored private var statusReadAt: [String: Date] = [:]
    /// The hosts' refresh, one at a time, started beside the local rescan rather than after it.
    @ObservationIgnored private var hostsRefresh: Task<Void, Never>?

    /// Scans the repo roots and lists every repo's worktrees with their status, off the main actor: the cached
    /// worktrees stay on screen and only what changed is committed, the open sessions' and the visible repo's statuses
    /// are read first, and at most about one git process per core runs at a time. The hosts are asked beside it, so a
    /// slow host delays nothing local. A rescan started while one runs cancels it.
    func refreshRepos() async {
        guard !isFixture else { return }
        rescanTask?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await rescanRepos()
        }
        rescanTask = task
        await task.value
    }

    private func rescanRepos() async {
        var found = await RepoScanner.scan(roots: settings.repoRoots)
        let extra = Perf.begin("repos.records")
        let named = await Bounded.map(settings.repoPaths) { await Git.record(at: Paths.expand($0)) }
        extra.end()
        for case let record? in named where !found.contains(record) {
            found.append(record)
        }
        guard !Task.isCancelled else { return }
        // Only what is new or changed: a rescan of a repo that did not move commits nothing.
        let changed = found.filter { !repos.contains($0) }
        if !changed.isEmpty { commit(changed.map { .repoUpserted($0) }) }
        Task { await detectSetup(found) }
        startHostsRefresh()
        // Every clone, not one per repo: two checkouts of the same GitHub repo (in ~/Projects and ~/code, say) share
        // one record, and each has worktrees of its own. A repo's list is committed once all its clones answered.
        let paths = Set(found.map(\.path))
        let known = repos.filter { $0.location.isLocal && !paths.contains($0.path) }
        let clones = Dictionary(grouping: found + known) { $0.repo }
            .sorted { $0.key.slug < $1.key.slug }.map { (repo: $0.key, records: $0.value) }
        var visible = Set(currentSession?.repos ?? [])
        if view == .repos, let pickedRepo { visible.insert(pickedRepo) }
        let plan = RepoRescan.Plan(
            clones: clones, known: Dictionary(grouping: worktrees) { $0.repo }, sessionPaths: sessionWorktreePaths,
            visibleRepos: visible, statusReadAt: statusReadAt, domainWorktrees: worktrees,
            archiveRecords: repos.filter { $0.location.isLocal }
        )
        guard let outcome = await RepoRescan.run(plan, emit: { [weak self] changes in await self?.commit(changes) })
        else { return }
        lastCommits = outcome.lastCommits
        statusReadAt.merge(outcome.statusReadAt) { _, new in new }
        // The checkouts are now what the disk says, not what was cached: Browse may drop what is outside them.
        browse.reposSettled = true
    }

    /// Asks the hosts now unless that is already going; what they answer lands when it does.
    private func startHostsRefresh() {
        guard hostsRefresh == nil else { return }
        hostsRefresh = Task { [weak self] in
            let interval = Perf.begin("repos.hosts")
            await self?.refreshHosts()
            interval.end()
            self?.hostsRefresh = nil
        }
    }

    // MARK: Hosts

    /// How each host's link stands, by name: the checks heed last ran.
    private(set) var hostStatuses: [String: HostStatus] = [:]

    /// `[hosts.<name>]`, by name.
    var hostList: [HostConfig] { config.hosts.values.sorted { $0.name < $1.name } }

    func hostStatus(_ name: String) -> HostStatus { hostStatuses[name] ?? .unknown }

    /// Your tailnet as Tailscale last described it; nil until asked.
    private(set) var tailnet: Tailnet?
    /// The tailscale CLI heed found (Settings > General shows it).
    private(set) var tailscalePath: String?

    /// The tailnet machine a host goes to, when it goes over the tailnet.
    func tailnetMachine(for host: String) -> TailnetMachine? {
        guard let config = config.hosts[host], let tailnet else { return nil }
        return HostRoutes.machine(for: config, in: tailnet)
    }

    /// How ssh reaches each host, from config and the tailnet: every call, pane and check goes the same way.
    private func applyRoutes() {
        Remote.setRoutes(HostRoutes.plan(config.hosts, tailnet: tailnet))
    }

    /// Asks Tailscale for the tailnet; on a change, the routes and Tailscale SSH's known hosts follow.
    func refreshTailnet(fresh: Bool = false) async {
        guard !isFixture else { return }
        let found = await TailscaleCLI.shared.status(fresh: fresh)
        guard found != tailnet else { return }
        tailnet = found
        if found.isRunning {
            let tailnet = found
            await Task.detached { HostRoutes.writeKnownHosts(tailnet) }.value
        }
        applyRoutes()
        reconcileConnect()
    }

    /// Checks every host, and for each that answers: its repos and their worktrees, with status. Hosts that do not
    /// answer keep what was last seen of them (shown stale). A host on the tailnet is not tried while Tailscale is off
    /// or its machine is offline: the tailnet already says so.
    func refreshHosts() async {
        guard !isFixture else { return }
        await refreshTailnet()
        await withTaskGroup(of: (String, HostStatus).self) { group in
            for host in hostList {
                let lastSeen: Date? = if case let .connected(info) = hostStatuses[host.name] { info.checkedAt } else {
                    if case let .offline(_, seen) = hostStatuses[host.name] { seen } else { nil }
                }
                if let blocked = HostRoutes.blocker(for: host, tailnet: tailnet, lastSeen: lastSeen) {
                    hostStatuses[host.name] = blocked
                    continue
                }
                group.addTask { await (host.name, HostProbe.check(host.name, lastSeen: lastSeen)) }
            }
            for await (name, status) in group {
                hostStatuses[name] = status
                if case let .connected(info) = status {
                    TerminalSurfaces.shared.hostZmx[name] = info.zmxPath
                    TerminalSurfaces.shared.hostShells[name] = info.shell
                }
            }
        }
        // The checks just sent traffic, so the tailnet now knows how it goes: direct, or through which relay.
        if hostList.contains(where: { tailnetMachine(for: $0.name) != nil }) {
            await refreshTailnet(fresh: true)
            for host in hostList {
                guard case var .connected(info) = hostStatuses[host.name] else { continue }
                info.link = tailnetMachine(for: host.name)?.link
                hostStatuses[host.name] = .connected(info)
            }
        }
        startHostEvents()
        for host in hostList where hostStatus(host.name).isConnected {
            let records = await RemoteScan.scan(host)
            hostRepoCounts[host.name] = records.count
            commit(records.map { .repoUpserted($0) })
            for record in records {
                guard var listed = try? await Git.worktrees(of: record) else { continue }
                for index in listed.indices {
                    listed[index].status = try? await Git.status(
                        at: listed[index].path, on: record.location,
                        withSize: sessionWorktreePaths.contains(listed[index].path)
                    )
                }
                commit(.worktreesListed(repo: record.repo, listed))
                if let archives = await Archive.list(record) {
                    commit(.archivesListed(repo: record.repo, location: record.location, archives))
                }
            }
        }
    }

    /// Whether heed manages a worktree, and how it stands.
    func registration(of worktree: Worktree) -> WorktreeRegistration {
        guard let host = worktree.location.hostName else { return .registered }
        if !hostStatus(host).isConnected, !isFixture, hostStatuses[host] != nil { return .stale }
        if case .offline = hostStatus(host) { return .stale }
        return registeredWorktrees.contains(worktree.id) ? .registered : .discovered
    }

    // MARK: Sessions on hosts

    private var hostEvents: [String: HostEventStream] = [:]

    /// One event stream per host that has sessions or swarm workers and answers: its agents' hooks, back into
    /// `receive`.
    func startHostEvents() {
        guard !isFixture else { return }
        let hosts = Set(sessions.compactMap(\.host) + liveWorkers.values.compactMap(\.location.hostName))
        for host in hosts where hostStatus(host).isConnected {
            let stream = hostEvents[host] ?? HostEventStream(
                host: host, onMessage: { [weak self] message in self?.receive(message) },
                onCall: { [weak self] call in self?.answerHostCall(call, host: host) }
            )
            hostEvents[host] = stream
            stream.start()
        }
    }

    /// What heed puts on a host for its agents' hooks and the paths they are given there (`HostSetup.integration`),
    /// once the host answers and said where its home is; nil before. Every agent heed starts on a host goes through
    /// this: a session, a handoff, a run, a reviewer, a swarm's lead and its workers.
    func hostAgentFiles(_ host: String) -> (files: [String: String], integration: IntegrationFiles)? {
        guard case let .connected(info) = hostStatus(host), let home = info.home else { return nil }
        return HostSetup.integration(home: home)
    }

    /// `↩` on a registered worktree on a host: heed's files go on the host if they are not there yet, then the worktree
    /// becomes a session there, its agent in a zmx session that outlives the link.
    private func importOnHost(_ rows: [Worktree]) {
        guard let host = rows.first?.location.hostName, rows.allSatisfy({ $0.location == .host(host) }) else {
            return flash = "one host at a time"
        }
        guard case let .connected(info) = hostStatus(host), let home = info.home else {
            return flash = "@\(host) does not answer: gH shows why"
        }
        let rows = rows.filter { session(for: $0) == nil }
        guard !rows.isEmpty else { return }
        guard !isFixture else { return flash = "fixture: no IO" }
        let (files, integration) = HostSetup.integration(home: home)
        let agent = settings.agent(settings.defaultAgent)
        flash = "setting up @\(host)…"
        Task {
            do {
                try await HostSetup.install(on: host, files: files)
            } catch {
                flash = "could not set up @\(host): \(error)"
                return
            }
            var firstID: String?
            for worktree in rows {
                let changes = Import.session(for: worktree, agent: agent, resume: nil, integration: integration)
                for case let .layoutChanged(_, layout) in changes {
                    for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                    }
                }
                for case let .sessionUpserted(session) in changes where firstID == nil {
                    firstID = session.id
                }
                commit(changes)
                commit(.worktreeRegistered(worktree.id))
            }
            startHostEvents()
            view = .sessions
            if let firstID { select(sessionID: firstID) }
            flash = info.zmxPath == nil
                ? "started \(agent?.name ?? "a shell") on @\(host), not persistent: install zmx there (gH says how)"
                : "started \(agent?.name ?? "a shell") on @\(host)"
        }
    }

    /// `↩` on a discovered worktree: heed manages it from now on.
    private func register(_ worktrees: [Worktree]) {
        let found = worktrees.filter { registration(of: $0) == .discovered }
        guard !found.isEmpty else { return }
        commit(found.map { .worktreeRegistered($0.id) })
        flash = found.count == 1
            ? "registered \(found[0].repo.name)/\(found[0].branch ?? "worktree") \(found[0].location.label)"
            : "registered \(found.count) worktrees"
    }

    // MARK: Hosts picker (gH)

    /// A host in the picker: one heed has, or one from ~/.ssh/config or your tailnet it could add.
    struct HostRow: Sendable, Identifiable {
        enum Kind: Sendable {
            case configured
            case sshConfig
            case tailnet(TailnetMachine)
        }

        let name: String
        let summary: String
        let kind: Kind

        var configured: Bool { if case .configured = kind { true } else { false } }
        /// A machine on the tailnet that is not a host yet.
        var machine: TailnetMachine? { if case let .tailnet(machine) = kind { machine } else { nil } }
        var id: String { (machine == nil ? "" : "tailnet:") + name }
    }

    /// The get it green / get it merged runs running now, by run id: their tab, pane and worktree. In memory only.
    struct LiveRun: Equatable {
        let runID: String
        let ref: PullRef
        let sessionID: String
        let tabID: String
        let paneID: String
        let record: RepoRecord
        let worktree: String
        let branch: String
        let prBranch: String
        let mainPath: String?
        /// Its agent has worked: idle after this means its turn is over.
        var worked = false
    }

    private(set) var liveRuns: [String: LiveRun] = [:]
    /// A goal reviewer's run working now: its tab, pane and worktree (`startReviewRun`). In memory only.
    struct LiveReview: Equatable {
        let runID: String
        let goal: String
        let reviewer: String
        let sessionID: String
        let tabID: String
        let paneID: String
        let agent: String
        let record: RepoRecord
        let worktree: String
        let branch: String
        let basis: ReviewBasis
        let startedAt: Date
        var worked = false
        /// The run's own folder, where it writes its review (`RunFolder`).
        var folder = ""
    }

    private(set) var liveReviews: [String: LiveReview] = [:]
    /// A swarm worker at work now: its tab, pane and worktree (`startWorker`). In memory only: the run keeps its record
    /// (`GoalSwarm.workers`), and its worktree stays when it ends.
    struct LiveWorker: Equatable {
        let id: String
        let swarm: String
        let goal: String
        let task: String
        let sessionID: String
        let tabID: String
        let paneID: String
        let agent: String
        let worktree: String
        let startedAt: Date
        var worked = false
        /// What its agent used so far, from its hooks.
        var usage: AgentUsage?
        /// Where it runs: this Mac, or a host (its worktree and agent there, its pane an ssh to it).
        var location: Location = .local
    }

    var liveWorkers: [String: LiveWorker] = [:]
    /// Swarm workers that run as helpers (Go's Who works): the helper's id to its worker's.
    var partHelperWorkers: [String: String] = [:]
    /// Mail for a part's helper that waits for its turn to end (`HelperMail.afterTurn`), by helper.
    var partHelperMail: [String: [String]] = [:]
    /// Workers whose kept worktree on a host was found gone when their task went back to them: a run takes it instead.
    var goneWorktrees: Set<String> = []
    /// Every pane a worker used since launch: its late hooks are nobody's news.
    var workerPanes: Set<String> = []
    /// Tasks whose worker is being started (async), so one is not started twice.
    var startingWorkers: Set<String> = []
    /// A swarm tick is going: the next waits for it.
    var swarmTicking = false
    /// Each active swarm's PRs, by `PullRef.description`: their place in the merge order and what holds them
    /// (`AppModel+SwarmLanding`), for every row a PR shows on.
    var swarmPulls: [String: SwarmPull] = [:]
    /// Retargets `gh` refused, by PR, and when: tried again after a while, or at once by `swarm.land`.
    var landFailures: [String: Date] = [:]
    /// Each active swarm's board as the steering loop last read it (`AppModel+SwarmSteering`): what Needs you lists
    /// of its questions, and what a worker whose turn ends may still be handed.
    var steeringBoards: [String: SwarmBoard] = [:]
    /// When each question's `heed goal ask` last read it: while it waits, it reads its own answer.
    @ObservationIgnored var askPolls: [Int64: Date] = [:]
    /// Questions the controller is deciding now.
    @ObservationIgnored var controllerBusy: Set<Int64> = []
    /// When heed last typed something into each pane: one hand-over at a time.
    @ObservationIgnored var handedAt: [String: Date] = [:]
    @ObservationIgnored var steeringTicking = false
    @ObservationIgnored var steeringTask: Task<Void, Never>?
    /// `swarm.similar`: the question (`<swarm>#<row>`) whose next answer also becomes a repeat rule.
    var similarArmed: String?
    /// Each swarm task's recent activity (tool calls, file changes), newest last: what the agents pane lists and the
    /// stuck signal reads (`AppModel+SwarmWatch`). Read from the event log, then kept up as hooks come in.
    var workerActivity: [String: [SwarmActivityLine]] = [:]
    /// Each live task's stuck signal, as the watch loop last read it.
    var stuckSignals: [String: SwarmStuck.Signal] = [:]
    /// Hunch's newest reading of each agent pane, by pane id (`AppModel+HunchScreen`): what the stuck signal and the
    /// screen guess read while Hunch is the decider with a model downloaded.
    var screenReadings: [String: HunchScreen.Reading] = [:]
    @ObservationIgnored var screenThrottle = HunchScreen.Throttle()
    /// Panes Hunch is reading now.
    @ObservationIgnored var screenReadsInFlight: Set<String> = []
    @ObservationIgnored var activityThrottle = ActivityThrottle()
    /// The fake world's goal phase a shot asks for (a stalled goal needs an hour to pass).
    @ObservationIgnored var fixturePhase: GoalPhase?
    /// The fake world's swarms whose lead is a chat.
    var fixtureChatLeads: Set<String> = []
    /// Each live worker's worktree as last read, and when.
    @ObservationIgnored var workerFiles: [String: (at: Date, files: FileActivity?)] = [:]
    /// What each live worker used as last written to its record.
    @ObservationIgnored var persistedUse: [String: SwarmUsageRollup.Use] = [:]
    @ObservationIgnored var watchTask: Task<Void, Never>?
    @ObservationIgnored var watchTicking = false
    @ObservationIgnored var activityPrunedAt: Date?
    /// Swarms whose summary is being written now.
    @ObservationIgnored var summarizing: Set<String> = []
    /// Every pane a reviewer run used since launch: its late hooks are nobody's news.
    private var reviewPanes: Set<String> = []
    /// Each live run's last screen line (`Runs.lastLine`), read with the agents' screens.
    private(set) var runLastLines: [String: String] = [:]
    /// Each run pane's own state, from its hooks; never the session's.
    var runStates: [String: AgentState] = [:]
    /// PRs whose run is being started (async), so one is not started twice.
    private var startingRuns: Set<String> = []
    /// Every run, newest first (the domain's).
    private(set) var runs: [PilotRun] = []
    /// Work saved from removed worktrees, as each repo last listed it (the domain's): what the sweep's retention reads.
    private(set) var archives: [ArchiveRef] = []
    /// Since when the summary that opened on its own goes back, while it waits for the resume dialog to close.
    var pendingAwaySince: Date?
    @ObservationIgnored var repoSetupTask: Task<Void, Never>?
    /// What GitHub said about each repo's merge settings, by slug, from the wizard's samples and PR details.
    var repoMergeSettings: [String: RepoMergeSettings] = [:]
    /// The explainer's row at its top (`j` `k`).
    private(set) var explainRow = 0
    /// Titles and states of the issues sessions link to (fetched, not cached on disk).
    /// When each repo's worktrees were last listed for their sizes (`refreshWorktrees(of:)`).
    var sizeRefreshedAt: [String: Date] = [:]
    private(set) var issueInfo: [IssueRef: IssueInfo] = [:]
    /// PRs and issues Start work has asked GitHub about (`lookUpStartWorkLinks`), so each is fetched once.
    var linkLookups: Set<String> = []
    /// What the gate has read of the authors of the PRs and issues Start work links, by `Subject.id`
    /// (`ExternalGate`): kept so a start does not ask again for what the form already did.
    var linkFacts: [String: ExternalGate.Subject] = [:]
    /// The links `lookUpStartWorkLinks` has asked the gate about (`Subject.id`).
    var authorLookups: Set<String> = []
    /// The PRs Autopilot is reading the author of before it acts (`heldForExternal`).
    var gatingPulls: Set<String> = []
    private var issueInfoFetchedAt: [IssueRef: Date] = [:]

    private func openHostsPicker() {
        hostsPicker = Typeahead(items: hostRows()) { [$0.name, $0.summary] }
        if !isFixture {
            Task {
                await refreshTailnet()
                // Machines that came up on the tailnet since: the rows follow, the query and cursor stay.
                if let picker = hostsPicker, picker.items.count != hostRows().count {
                    hostsPicker = Typeahead(items: hostRows()) { [$0.name, $0.summary] }
                }
                await refreshHosts()
            }
        }
    }

    /// The picker's rows: the hosts heed has, then the ones in ~/.ssh/config, then the machines on your tailnet that
    /// are neither.
    private func hostRows() -> [HostRow] {
        let configured = hostList.map { host in
            HostRow(
                name: host.name, summary: host.ssh + (tailnetMachine(for: host.name) == nil ? "" : " · tailnet"),
                kind: .configured
            )
        }
        let text = isFixture ? "" : (try? String(contentsOf: SSHConfig.defaultFile(), encoding: .utf8)) ?? ""
        let entries = SSHConfig.entries(text).filter { config.hosts[$0.alias] == nil }
        let machines = tailnet.map(\.machines) ?? []
        let available = entries.map { entry in
            let onTailnet = tailnet?.machine(named: entry.hostName ?? entry.alias) != nil
                || tailnet?.machine(named: entry.alias) != nil
            return HostRow(
                name: entry.alias, summary: entry.summary + (onTailnet ? " · tailnet" : ""), kind: .sshConfig
            )
        }
        let taken = Set(hostList.compactMap { tailnetMachine(for: $0.name)?.dnsName })
        let onTailnet = machines.filter { machine in
            !taken.contains(machine.dnsName) && config.hosts[machine.name.lowercased()] == nil
                && !entries.contains { tailnet?.machine(named: $0.hostName ?? $0.alias) == machine
                    || $0.alias.lowercased() == machine.name.lowercased()
                }
        }
        .map { HostRow(name: $0.name.lowercased(), summary: $0.os, kind: .tailnet($0)) }
        return configured + available + onTailnet
    }

    private func answerHostsPicker(_ stroke: KeyStroke) {
        guard var picker = hostsPicker else { return }
        if let text = pasted(stroke) {
            picker.paste(text)
            hostsPicker = picker
            return
        }
        // ⌃r: where heed looks for repos on the host under the cursor (letters go to the search).
        if stroke == KeyStroke("r", .control) {
            return perform(CommandInvocation(name: "host.roots"))
        }
        switch picker.handle(stroke) {
        case .handled: hostsPicker = picker
        case .cancel: hostsPicker = nil
        case let .picked(row): pickHost(row)
        }
    }

    /// ↩ on a host: one from ~/.ssh/config is added (`[hosts.<name>] ssh`), one from the tailnet as
    /// `[hosts.<name>] tailscale`, and checked; one heed has is checked again, after opening the page Tailscale wants
    /// you to sign in or confirm at, if it does.
    func pickHost(_ row: HostRow) {
        switch row.kind {
        case .sshConfig:
            setConfig(["hosts", row.name, "ssh"], .string(row.name))
            reloadConfig()
            flash = "added @\(row.name); checking it…"
        case let .tailnet(machine):
            setConfig(["hosts", row.name, "tailscale"], .string(machine.name))
            reloadConfig()
            flash = "added @\(row.name) from your tailnet; checking it…"
        case .configured:
            if case let .tailscale(issue) = hostStatus(row.name), let url = issue.url.flatMap(URL.init(string:)) {
                if !isFixture { NSWorkspace.shared.open(url) }
                flash = "opened Tailscale's page in your browser; ↩ checks @\(row.name) again"
                hostsPicker = nil
                return
            }
            flash = "checking @\(row.name)…"
        }
        hostsPicker = nil
        guard !isFixture else { return }
        Task {
            await refreshHosts()
            askForHostRoots(row.name)
        }
    }

    func cancelHostsPicker() { hostsPicker = nil }

    /// config.toml as it is on disk now, without waiting for the watcher: a host just added is checked at once.
    private func reloadConfig() {
        guard !isFixture, let text = try? String(contentsOf: configFile, encoding: .utf8) else { return }
        applyConfig(source: text)
    }

    // MARK: Where a host's projects are (host.roots)

    /// How many repos the last scan found on each host that answered.
    private(set) var hostRepoCounts: [String: Int] = [:]

    /// Hosts already asked where their projects are (skipping counts), so a check does not ask again.
    private var hostRootsAsked: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "hostRootsAsked") ?? []) }
        set { if !isFixture { UserDefaults.standard.set(newValue.sorted(), forKey: "hostRootsAsked") } }
    }

    /// The repos heed found on a host; nil before its first scan.
    func repoCount(on host: String) -> Int? {
        hostRepoCounts[host] ?? (isFixture ? repos.count { $0.location == .host(host) } : nil)
    }

    /// A dialog, overlay or typing that a question of heed's own must not cut into.
    var busy: Bool {
        mode != .normal || confirmation != nil || importPicker != nil || agentImport != nil || taskPicker != nil
            || hostsPicker != nil
            || linkPicker != nil || pathImport != nil || startWork != nil || resume != nil || firstRun != nil
            || hostRootsChooser != nil || awaySummary != nil || runReader != nil || pilotExplain != nil ||
            handoverForm !=
            nil
            || handoverPreview != nil
            || overlay != nil || filtering || tutor != nil || repoSetup != nil || nudge != nil || addRepoDialog != nil
            || browse.palette != nil || browse.builder != nil || browse.orgBuilder != nil || browse.runs.input != nil
            || browse.bulk != nil || browse.jumpSheet || howWeWork.sheet != nil
    }

    /// After you added or checked a host: asks where its projects are, once, when config does not say. While you are
    /// busy elsewhere it only says how to ask, and asks after a later check.
    private func askForHostRoots(_ name: String) {
        guard let host = config.hosts[name],
              HostRoots.shouldAsk(host, status: hostStatus(name), asked: hostRootsAsked)
        else { return }
        guard !busy else { return flash = "@\(name): \(keyText(for: "host.roots")) chooses where heed looks for repos" }
        chooseHostRoots(name, asked: true)
    }

    /// `host.roots [host]` (⌃r in `gH`): looks for project folders on the host, then asks which heed should look in.
    /// With no name: the host under the cursor in `gH`, or the only host.
    private func chooseHostRoots(_ argument: String?, asked: Bool = false) {
        let selected = hostsPicker.flatMap { picker in
            picker.matches.indices.contains(picker.cursor) ? picker.matches[picker.cursor] : nil
        }
        let name = argument ?? selected.map(\.name) ?? (hostList.count == 1 ? hostList[0].name : nil)
        guard let name else { return flash = "which host? :host.roots <name>" }
        guard let host = config.hosts[name] else {
            return flash = selected == nil ? "no host @\(name) in config.toml" : "↩ adds @\(name) first"
        }
        let open = { [weak self] (found: [ProjectFolder]) in
            guard let self else { return }
            hostsPicker = nil
            hostRootsChooser = HostRootsChooser(
                host: name, found: found, current: host.explicitRepoRoots ? host.repoRoots : [],
                worktreeRoot: HostRoots.proposedWorktreeRoot(host)
            )
        }
        if isFixture {
            // Snapshots and the tutor never reach a host: made-up folders on a made-up home.
            return open([
                ProjectFolder(path: "~/Projects", repos: 7), ProjectFolder(path: "~/code", repos: 2),
                ProjectFolder(path: "~/experiments", repos: 1), ProjectFolder(path: "~/src", repos: 0),
            ])
        }
        guard hostStatus(name).isConnected else { return flash = "@\(name) does not answer: gH shows why" }
        hostRootsAsked.insert(name)
        flash = "looking for projects on @\(name)…"
        Task {
            guard let found = await ProjectFolders.find(on: name) else {
                return flash = "@\(name) did not answer: gH checks it again"
            }
            // Asked on its own: you may have moved on meanwhile, so it waits for the next check instead.
            if asked, busy {
                hostRootsAsked.remove(name)
                return flash = "@\(name): \(keyText(for: "host.roots")) chooses where heed looks for repos"
            }
            flash = nil
            open(found)
        }
    }

    private func answerHostRootsChooser(_ stroke: KeyStroke) {
        guard var chooser = hostRootsChooser else { return }
        switch chooser.handle(stroke) {
        case .handled:
            hostRootsChooser = chooser
        case let .invalid(reason):
            hostRootsChooser = chooser
            flash = reason
        case .skip:
            hostRootsChooser = nil
            flash = "@\(chooser.host) keeps \(config.hosts[chooser.host]?.repoRoots.joined(separator: ", ") ?? "~/code"); "
                + "\(keyText(for: "host.roots")) asks again"
        case let .save(roots, worktreeRoot):
            hostRootsChooser = nil
            let name = chooser.host
            flash = "@\(name): repos in \(roots.joined(separator: ", ")), worktrees in \(worktreeRoot)"
            guard !isFixture else { return }
            for (path, value) in HostRoots.settings(host: name, roots: roots, worktreeRoot: worktreeRoot) {
                setConfig(path, value)
            }
            reloadConfig()
            Task { await refreshHosts() }
        }
    }

    func cancelHostRootsChooser() { answerHostRootsChooser(.escape) }

    /// `@` (or `:host.filter devbox`): narrows the view you are on to one host, through its filter.
    private func filterByHost(_ name: String?) {
        if let name {
            filters[view] = "@\(name)"
            return
        }
        startFilter()
        filters[view] = "@"
    }

    // MARK: Derived

    var currentSession: Session? {
        let ordered = list.ordered
        return ordered.indices.contains(cursor) ? ordered[cursor] : nil
    }

    var currentLayout: SessionLayout? { currentSession.flatMap { layouts[$0.id] } }
    var currentTabs: [PaneTab] { currentLayout?.tabs ?? [] }
    var currentTabIndex: Int { currentLayout?.activeTab ?? 0 }

    var currentTab: PaneTab? {
        let all = currentTabs
        return all.indices.contains(currentTabIndex) ? all[currentTabIndex] : nil
    }

    var blockedCount: Int { sessions.count { $0.state.state == .blocked } }
    var askingCount: Int { sessions.count { $0.state.state == .asking } }

    // MARK: Title

    typealias TitleContext = TitleCrumb

    /// The title bar's middle: what is open, else what the cursor is on in the current view.
    var titleContext: TitleContext? {
        if let issue = issueReader { return TitleContext(
            lead: issue.repo.name,
            main: "#\(issue.number)",
            detail: issue.title
        ) }
        if let ref = reader { return pullContext(ref) }
        if overlay == .diff, let session = currentSession { return TitleContext(lead: "Changes", main: session.branch) }
        let index = cursor(in: view)
        switch view {
        case .sessions:
            guard let session = currentSession else { return nil }
            if let chat = session.chat {
                return TitleContext(
                    id: session.shortID, lead: "chat", main: chat.kind == .scratch ? "scratch" : Paths.tilde(chat.path),
                    tags: [session.host.map { "@\($0)" }].compactMap(\.self)
                )
            }
            return TitleContext(
                id: session.shortID, lead: session.repos.first?.name, main: session.branch,
                tags: [session.trackedPRs.first.map { "#\($0.number)" }, session.host.map { "@\($0)" }]
                    .compactMap(\.self)
            )
        case .browse:
            guard let item = browseSelected else { return nil }
            return TitleContext(lead: item.repo.name, main: "#\(item.number)", detail: item.title.display)
        case .prs:
            let rows = pullRows
            return rows.indices.contains(index) ? pullContext(rows[index].ref) : nil
        case .watch:
            let rows = pilotRows
            return rows.indices.contains(index) ? pullContext(rows[index].ref) : nil
        case .autopilotDone: return autopilotDoneSelected?.ref.map { pullContext($0) } ?? nil
        case .autopilot, .autopilotWhere, .autopilotRepo: return nil
        case .repos:
            guard worktreeRows.indices.contains(repoCursor) else { return nil }
            let worktree = worktreeRows[repoCursor]
            return TitleContext(lead: worktree.repo.name, main: worktree.branch ?? "detached \(worktree.head)")
        case .notes:
            return notesRepo.map { TitleContext(lead: $0.name, main: "how we work") }
        case .history:
            guard let entry = selectedHistory else { return nil }
            return TitleContext(
                lead: entry.session.isChat ? "chat" : entry.session.repos.first?.name,
                main: entry.session.chat.map { $0.kind == .scratch ? "scratch" : Paths.tilde($0.path) }
                    ?? entry.session.branch,
                detail: entry.session.title
            )
        case .log:
            guard let call = callLog.selected else { return nil }
            return TitleContext(lead: call.kind.rawValue, main: call.caller, detail: call.operation ?? call.command)
        case .dashboard:
            guard let row = dashboard.selected else { return nil }
            return TitleContext(
                lead: "dashboard", main: String(row.repo.split(separator: "/").last ?? ""),
                detail: row.number.map { "\(row.title) #\($0)" } ?? row.title
            )
        case .standup:
            guard let report = standup.selected else { return nil }
            return TitleContext(
                lead: "standup", main: MindmapInstance.title(report.instance),
                detail: report.at.formatted(date: .abbreviated, time: .shortened)
            )
        case .telemetry:
            guard let row = telemetry.selected else { return nil }
            return TitleContext(lead: "span", main: row.title, detail: row.label)
        case .audit:
            if audit.section == .grants {
                guard let row = audit.selectedGrant else { return nil }
                return TitleContext(lead: "grant", main: row.grant.subject, detail: row.grant.kind.label)
            }
            guard let row = audit.selected else { return nil }
            return TitleContext(lead: "audit", main: row.action.what, detail: row.trigger)
        case .trace:
            guard let trace = telemetry.trace else { return nil }
            return TitleContext(lead: "trace", main: trace.title, detail: trace.agent)
        case .mindmap:
            guard let node = mindmap.focused else { return nil }
            return TitleContext(lead: "mindmap", main: node.title, detail: MindmapInstance.title(mindmap.instance))
        case .goals:
            guard let goal = goals.selected else { return nil }
            return TitleContext(lead: "goal", main: goal.title, tags: ["v\(goal.version)"])
        case .recall:
            return TitleContext(lead: "recall", main: recallUI.page.title, detail: recallUI.orgTitle)
        case .ledger:
            guard let entry = ledger.selected else { return nil }
            return TitleContext(
                lead: "ledger",
                main: entry.branch.isEmpty ? entry.place : entry.branch,
                detail: entry.title
            )
        }
    }

    private func pullContext(_ ref: PullRef) -> TitleContext {
        TitleContext(
            lead: ref.repo.name,
            main: "#\(ref.number)",
            detail: github.pull(ref)?.title ?? pullDetails[ref.description]?.title.display
        )
    }

    // The Repos view's lists, kept rather than computed on every read: the table reads them per row and per repo.
    /// Added worktrees (not main checkouts), in table order: grouped by repo in `sortedRepos` order, then by path;
    /// narrowed by the Repos `/` filter.
    private(set) var worktreeRows: [Worktree] = []
    /// Repos as Repos lists them: most worktrees first, then by name.
    private(set) var sortedRepos: [RepoRecord] = []
    /// Rows per repo slug, whichever repo is picked (the column's counts).
    private(set) var worktreeRowCounts: [String: Int] = [:]
    /// Rows for All, whichever repo is picked.
    private(set) var allWorktreeRowCount = 0
    /// Every added worktree, whatever the filter.
    private(set) var worktreeCount = 0

    private func rebuildWorktreeRows() {
        let counts = RepoOrder.worktreeCounts(worktrees)
        // One row per repo in the repo list, wherever its clones are: the one on this Mac if there is one.
        var seen: Set<Repo> = []
        let unique = (repos.filter(\.location.isLocal) + repos.filter { !$0.location.isLocal })
            .filter { seen.insert($0.repo).inserted }
        sortedRepos = RepoOrder.sorted(unique, counts: counts)
        worktreeCount = counts.values.reduce(0, +)
        let rank = Dictionary(sortedRepos.enumerated().map { ($1.id, $0) }) { first, _ in first }
        let filter = filter(for: .repos)
        // A run's worktree is heed's own, not yours to import or clean up.
        let added = worktrees.filter { !$0.isMain && !($0.branch.map(Runs.isRunBranch) ?? false) }
        let roots = settings.pathRoots
        let query = FilterScope.worktrees.query(filter)
        let matching = filter.isEmpty ? added : added.filter { worktree in
            query.matches(fields: [
                worktree.repo.slug, worktree.branch ?? "", Paths.split(worktree.path, roots: roots).relative,
                session(for: worktree)?.agent ?? "", worktree.location.label,
            ], row: worktreeFacets(worktree))
        }
        let all = matching.sorted {
            $0.repo.slug == $1.repo.slug ? $0.path < $1.path
                : (rank[$0.repo.slug] ?? .max, $0.repo.slug) < (rank[$1.repo.slug] ?? .max, $1.repo.slug)
        }
        // A picked repo that is gone (removed, rescanned away) is All again.
        if let picked = pickedRepo, !sortedRepos.contains(where: { $0.repo == picked }) { pickedRepo = nil }
        worktreeRows = RepoFilter.rows(all, repo: pickedRepo, org: pickedOrg)
        worktreeRowCounts = Dictionary(grouping: all, by: \.repo.slug).mapValues(\.count)
        allWorktreeRowCount = all.count
        if repoCursor >= worktreeRows.count { repoCursor = max(worktreeRows.count - 1, 0) }
    }

    /// Narrows the Worktrees tab to what Browse's scope is on: its repo, or its org's repos, or all.
    func pickWorktreeScope(_ scope: BrowseScope?) {
        let pick = RepoFilter.pick(for: scope)
        guard pick.repo != pickedRepo || pick.org != pickedOrg else { return }
        pickedRepo = pick.repo
        pickedOrg = pick.org
        repoCursor = 0
        toggledRows = []
        rebuildWorktreeRows()
    }

    func session(for worktree: Worktree) -> Session? {
        sessions.first {
            $0.location == worktree.location && $0.branch == worktree.branch && $0.repos.contains(worktree.repo)
        }
    }

    /// Rows selected in VISUAL: the range from the anchor to the cursor, plus rows toggled with space.
    var selectedRows: Set<String> {
        let rows = worktreeRows
        var selected = toggledRows
        if mode == .visual, let anchor = visualAnchor?.index(in: AppView.repos.rawValue), !rows.isEmpty {
            let range = min(anchor, repoCursor) ... max(anchor, repoCursor)
            for index in range where rows.indices.contains(index) {
                selected.insert(rows[index].id)
            }
        }
        return selected
    }

    /// Hint labels for every session row and every pane of the current tab, in that order.
    /// What `f` labels: in Sessions the sessions and the panes; elsewhere the rows of the view's list. A session's
    /// label
    /// is its constant id (`SessionIDs`), not a letter that moves with the list; the panes' and rows' labels steer
    /// clear
    /// of the ids and of the view keys, so the set stays prefix-free.
    var hintTargets: [(label: String, target: HintTarget)] {
        let keys = hintKeyLabels.map(\.keys)
        var named: [(label: String, target: HintTarget)] = []
        let targets: [HintTarget] = switch view {
        case .sessions:
            (currentTab?.tree.panes.map { HintTarget.pane($0.id) } ?? [])
                + list.ordered.flatMap { sessionHelpers(for: $0) }.map { HintTarget.helper($0.id) }
        case .browse, .prs, .watch: itemIDs(view).indices.map { HintTarget.row(view, $0) }
        case .autopilotDone: autopilotDoneLines.indices.map { HintTarget.row(.autopilotDone, $0) }
        case .autopilot, .autopilotWhere, .autopilotRepo, .recall: []
        case .repos: worktreeRows.indices.map { HintTarget.row(.repos, $0) }
        case .notes: (0 ..< (notesPage?.count ?? 0)).map { HintTarget.row(.notes, $0) }
        case .history: historyRows.indices.map { HintTarget.row(.history, $0) }
        case .log: callLog.rows.indices.map { HintTarget.row(.log, $0) }
        case .ledger: ledger.rows.indices.map { HintTarget.row(.ledger, $0) }
        case .dashboard: dashboard.board.shipped.indices.map { HintTarget.row(.dashboard, $0) }
        case .mindmap: mindmap.siblings.indices.map { HintTarget.row(.mindmap, $0) }
        case .standup: standup.rows.indices.map { HintTarget.row(.standup, $0) }
        case .telemetry: telemetry.board.rows.indices.map { HintTarget.row(.telemetry, $0) }
        case .audit: (0 ..< audit.currentCount).map { HintTarget.row(.audit, $0) }
        case .trace: []
        case .goals: (0 ..< goals.rowCount).map { HintTarget.row(.goals, $0) }
        }
        var avoided = keys
        if view == .sessions {
            let shown = list.ordered
            let shownIDs = Set(shown.map(\.id))
            // Sessions in a folded group have no row; their id still jumps there and opens the group.
            let hidden = list.sections.flatMap(\.sessions).filter { !shownIDs.contains($0.id) }
            // An id a view key starts (a rebound key) has no hint: it would never be reachable.
            for session in shown + hidden {
                guard let id = session.shortID,
                      !keys.contains(where: { $0.lowercased().hasPrefix(id) || id.hasPrefix($0.lowercased()) })
                else { continue }
                named.append((id, .session(session.id)))
            }
            avoided += named.map(\.label)
        }
        return named + zip(HintLabels.generate(count: targets.count, avoiding: avoided), targets).map { ($0, $1) }
    }

    /// The letters no session id starts with: the first letters of the view keys, as bound, and `g`.
    var sessionIDReservedFirst: Set<Character> {
        Set(hintKeyLabels.compactMap { $0.keys.lowercased().first }).union(SessionIDs.defaultReservedFirst)
    }

    /// The view keys HINT draws in the top bar, as bound. Row labels steer clear of them (`HintLabels`).
    var hintKeyLabels: [HintKeys.Label] { HintKeys.labels(in: engine.keymaps[.normal] ?? Keymap()) }

    func hintLabel(for target: HintTarget) -> String? {
        guard mode == .hint else { return nil }
        return hintTargets.first { $0.target == target }?.label
    }

    // MARK: Keys

    /// Returns true when the key was used by the app, false when it should go on to the terminal.
    func handle(_ stroke: KeyStroke) -> Bool {
        // An ask that was answered since the last key is gone: its scope goes with it.
        if let id = askFocus, !needsYouAsks.contains(where: { $0.id == id }) { askFocus = nil }
        rowCardKey()
        let used = handleKey(stroke)
        if tutor != nil { observeTutor(stroke) }
        return used
    }

    private func handleKey(_ stroke: KeyStroke) -> Bool {
        if recencyKey(stroke) { return true }
        if sessionPillKey(stroke) { return true }
        // Configure… over Settings owns the keys it does not type into: ⎋ closes it, the rest wait.
        if settingsShown, configure != nil {
            if stroke == .escape { configure = nil }
            return true
        }
        if tutorPicker != nil {
            answerTutorPicker(stroke)
            return true
        }
        if answerFinishedTutor(stroke) { return true }
        // A step just done shows green; ↩ only dismisses it (it would otherwise open whatever is under the cursor).
        if tutor?.justDone != nil, stroke == KeyStroke("CR"), startWork == nil, confirmation == nil, overlay == nil,
           mode == .normal
        {
            return true
        }
        if overlay == .help, typeIntoHelp(stroke) { return true }
        // `?` then `t`: the lesson for the view you are on.
        if overlay == .help, stroke == KeyStroke("t") {
            let lesson = Tutor.lessonID(forView: view.rawValue)
            overlay = nil
            onTutorRequest?(.start(lesson: lesson, world: nil))
            return true
        }
        if confirmation != nil {
            answerConfirmation(stroke)
            return true
        }
        if importPicker != nil {
            answerImportPicker(stroke)
            return true
        }
        if agentImport != nil {
            answerAgentImport(stroke)
            return true
        }
        if handoverPreview != nil {
            answerHandoverPreview(stroke)
            return true
        }
        if handoverForm != nil {
            answerHandover(stroke)
            return true
        }
        if taskPicker != nil {
            answerTaskPicker(stroke)
            return true
        }
        if hostRootsChooser != nil {
            answerHostRootsChooser(stroke)
            return true
        }
        if hostsPicker != nil {
            answerHostsPicker(stroke)
            return true
        }
        if linkPicker != nil {
            answerLinkPicker(stroke)
            return true
        }
        if runReader != nil {
            if stroke == .escape || stroke == KeyStroke("q") || stroke == KeyStroke("CR") { runReader = nil }
            return true
        }
        if nudge != nil { return answerNudge(stroke) }
        if awaySummary != nil {
            answerAwaySummary(stroke)
            return true
        }
        if pilotExplain != nil {
            answerPilotExplain(stroke)
            return true
        }
        if repoSetup != nil {
            answerRepoSetup(stroke)
            return true
        }
        if pathImport != nil {
            answerPathImport(stroke)
            return true
        }
        if addRepoDialog != nil {
            answerAddRepo(stroke)
            return true
        }
        if browse.palette != nil {
            answerBrowsePalette(stroke)
            return true
        }
        if browse.builder != nil {
            answerBrowseBuilder(stroke)
            return true
        }
        if browse.orgBuilder != nil {
            answerBrowseOrgBuilder(stroke)
            return true
        }
        if browse.bulk != nil {
            answerBrowseBulk(stroke)
            return true
        }
        if browse.jumpSheet {
            // A ⌘ shortcut the sheet does not take is the app menu's, as everywhere.
            if stroke.modifiers.contains(.command), stroke != KeyStroke("k", .command) { return false }
            answerBrowseJumpSheet(stroke)
            return true
        }
        if firstRun != nil {
            if stroke == KeyStroke("CR") || stroke == KeyStroke("CR", .command) || stroke == .escape {
                firstRun = nil
                firstRunTask?.cancel()
            } else if stroke == KeyStroke("r") {
                Task { await refreshFirstRun() }
            } else if stroke == KeyStroke("e") {
                NSWorkspace.shared.open(configFile)
            } else if stroke == KeyStroke("t") {
                firstRun = nil
                firstRunTask?.cancel()
                onTutorRequest?(.start(lesson: Tutor.tour.id, world: nil))
            }
            return true
        }
        if resume != nil {
            handleResume(stroke)
            return true
        }
        if goals.form != nil || goals.draft != nil || goals.sourceForm != nil, answerGoalText(stroke) { return true }
        if goals.swarmForm != nil || goals.planDraft != nil, answerSwarmText(stroke) { return true }
        if goals.personas.draft != nil, answerPersonaText(stroke) { return true }
        if goals.wizard.typing != nil, answerWizardText(stroke) { return true }
        if goals.railTyping { typeGoalRailFilter(stroke); return true }
        if view == .goals, answerLeadText(stroke) { return true }
        if recallUI.typing != nil, answerRecallText(stroke) { return true }
        if railPopout.typing, railModal == .popout {
            typeRailFilter(stroke)
            return true
        }
        if glance.typing, case .glanceRepos? = railPopover {
            typeGlanceFilter(stroke)
            return true
        }
        if filtering {
            if stroke == KeyStroke("v", .command) {
                if let text = NSPasteboard.general.string(forType: .string) { pasteFilter(text) }
            } else {
                typeFilter(stroke)
            }
            return true
        }
        if startWork != nil {
            handleStartWork(stroke)
            return true
        }
        if diffNote != nil, overlay == .diff {
            typeDiffNote(stroke)
            return true
        }
        if helpers.steer != nil {
            typeSteer(stroke)
            return true
        }
        if browse.runs.input != nil {
            typeBrowseInput(stroke)
            return true
        }
        if howWeWork.sheet != nil {
            answerNoteSheet(stroke)
            return true
        }
        let before = engine.mode
        let outcome = engine.handle(stroke)
        switch outcome {
        case .terminal:
            if var session = currentSession {
                let now = Date()
                lastTyped[session.id] = now
                if now.timeIntervalSince(session.touched) > 60 { session.lastTouched = now }
                if now.timeIntervalSince(session.lastActivity) > 60 || session.lastTouched == now {
                    if now.timeIntervalSince(session.lastActivity) > 60 { session.lastActivity = now }
                    commit(.sessionUpserted(session))
                }
            }
            return false
        case let .text(stroke):
            typeText(stroke)
        case .pending, .cleared:
            break
        case let .run(invocation):
            flash = nil
            perform(invocation)
        case let .unbound(keys):
            // A ⌘ shortcut Heed does not bind is the app menu's, as in any Mac app: ⌘W closes the window, ⌘Q quits,
            // ⌘H hides, ⌘M minimises.
            if keys.count == 1, keys[0].modifiers.contains(.command) { return false }
            post("\(KeyNotation.format(keys)) is not bound", severity: .info, source: "keys")
        }
        if engine.mode != before { modeChanged(from: before) }
        return true
    }

    /// Back to NORMAL from VISUAL, as ⎋ does.
    func leaveVisual() {
        guard mode == .visual else { return }
        engine.enter(.normal)
        modeChanged(from: .visual)
    }

    private func modeChanged(from previous: Mode) {
        defer { noticeBarChanged() }
        if previous == .command {
            commandText = ""
            completionAnchor = nil
            completionIndex = nil
        }
        if previous == .hint { hintText = "" }
        if previous == .visual {
            // Browse keeps the range as picks, so the bulk keys have something to act on once VISUAL is left.
            if view == .browse, let anchor = visualAnchor?.index(in: view.rawValue) {
                let ids = itemIDs(.browse)
                let current = cursor(in: .browse)
                for index in min(anchor, current) ... max(anchor, current) where ids.indices.contains(index) {
                    picked[.browse, default: []].insert(ids[index])
                }
            }
            toggledRows = []
            visualAnchor = nil
            sessionSelection.end()
            diffCursor.clearSelection()
        }
        if mode == .visual, overlay == .diff, diffCursor.selection == nil { diffCursor.startSelection() }
        if mode == .visual, view == .sessions, overlay == nil {
            sessionSelection.begin(on: currentSession?.id)
        }
        if mode == .visual {
            let index: Int? = switch view {
            case .repos: repoCursor
            case .notes: howWeWork.cursor
            case .browse, .prs, .watch: itemCursor[view] ?? 0
            default: nil
            }
            visualAnchor = index.map { VisualAnchor(view: view.rawValue, index: $0) }
        }
        if mode == .insert {
            terminalFocusRequest += 1
            touchCurrentSession()
        }
    }

    /// What ⌘V pastes, when `stroke` is ⌘V and the pasteboard has text.
    func pasted(_ stroke: KeyStroke) -> String? {
        stroke == KeyStroke("v", .command) ? NSPasteboard.general.string(forType: .string) : nil
    }

    private func typeText(_ stroke: KeyStroke) {
        switch mode {
        case .command:
            completionAnchor = nil
            completionIndex = nil
            if stroke == KeyStroke("BS"), commandText.isEmpty {
                engine.enter(.normal)
            } else if stroke == KeyStroke("v", .command) {
                if let text = NSPasteboard.general.string(forType: .string) {
                    commandLine.paste(text.replacingOccurrences(of: "\n", with: " "))
                }
            } else if stroke.modifiers.contains(.option), !stroke.isNamed {
                // ⌥ with a character types nothing here, as before.
            } else {
                commandLine.handle(stroke)
            }
        case .hint:
            if stroke == KeyStroke("BS") {
                hintText = HintTyping.back(typed: hintText)
                if hintText.isEmpty { hintThenInsert = hintInsertOrigin }
                return
            }
            guard !stroke.isNamed, stroke.modifiers.isEmpty else { return }
            let targets = hintTargets
            let keyLabels = hintKeyLabels
            switch HintTyping.type(
                stroke.key,
                typed: hintText,
                thenInsert: hintThenInsert,
                labels: targets.map(\.label),
                keys: keyLabels.map(\.keys)
            ) {
            case let .wait(typed, thenInsert):
                hintText = typed
                hintThenInsert = thenInsert
            case let .jump(label, thenInsert):
                hintThenInsert = thenInsert
                if let target = targets.first(where: { $0.label == label })?.target { jump(to: target) }
            case let .run(keys):
                // A view's key, typed in full: leave HINT, then do what the key does.
                engine.enter(.normal)
                hintText = ""
                hintThenInsert = false
                if let label = keyLabels.first(where: { $0.keys == keys }) {
                    perform(CommandInvocation(name: label.command))
                }
            case .stay:
                break
            case .passThrough:
                // Not a label: the key is a NORMAL key, and HINT was showing it. Leave, then run it.
                engine.enter(.normal)
                hintText = ""
                hintThenInsert = false
                _ = handleKey(stroke)
            }
        default:
            break
        }
    }

    // MARK: Commands

    func perform(_ command: CommandInvocation) {
        // What you run is the cause of whatever it starts, unless it runs under one already (an Autopilot rule's).
        if Cause.current == nil { return Cause.$current.withValue(keyCause(command)) { perform(command) } }
        // A key for the session on screen, pressed where none is: say so, rather than act on the hidden selection.
        if SessionKeyGuard.watches(command.name) {
            switch SessionKeyGuard.decide(
                command: command.name, view: settingsShown ? "settings" : view.rawValue,
                key: keyText(for: command.name),
                sessionsKey: keyText(for: "view.sessions"), overlayOpen: overlay != nil,
                targeted: command.target != nil
            ) {
            case .run: break
            case let .say(text): return say(text)
            case .ignore: return
            }
        }
        let count = command.count ?? 1
        // A right-click names what it acts on; keys leave it to the cursor. A session is selected first, so a list
        // that regrouped while the menu was open still acts on the session clicked.
        let outerTarget = commandTarget
        commandTarget = command.target
        defer { commandTarget = outerTarget }
        switch command.target {
        case let .session(id): select(sessionID: id)
        case let .row(name, id): if let list = AppView(rawValue: name) { moveCursor(list, to: id) }
        case let .tab(id): if let index = currentTabs.firstIndex(where: { $0.id == id }) { selectTab(index) }
        case let .diffLine(file, row): pointDiff(file: file, row: row)
        default: break
        }
        // Going to a view from Settings leaves Settings, even for the view that is already underneath it.
        if settingsShown, command.name.hasPrefix("view.") { settingsShown = false }
        // Now's cursor back in its list leaves the helpers' tiles.
        if view == .watch, command.name.hasPrefix("row.") { helpers.tile = nil }
        switch command.name {
        case "row.next": moveRow(by: count)
        case "row.prev": moveRow(by: -count)
        case "row.first": setRow(command.count.map { $0 - 1 } ?? 0)
        case "row.last": setRow(command.count.map { $0 - 1 } ?? Int.max)
        case "row.halfpage.down": moveRow(by: 10 * count)
        case "row.halfpage.up": moveRow(by: -10 * count)
        case "group.next": moveGroup(forward: true)
        case "group.prev": moveGroup(forward: false)
        case "session.attention":
            view = .sessions
            if let next = list.nextNeedingYou(after: cursor) {
                setCursor(next)
            } else if let folded = list.foldedNeedingYou {
                // Folded away: ga opens the group to reach it.
                select(sessionID: folded.id)
            } else if askFocus == nil, !needsYouAsks.isEmpty {
                focusAsks()
            } else {
                flash = "nobody needs you"
            }
        case "asks.focus": focusAsks(matching: command.arguments.joined(separator: " "))
        case "asks.leave": askFocus = nil
        case "asks.none": say("that key acts on a session: ⎋ goes back to them")
        case "session.pin" where sessionSelectActive: pinSelectedSessions()
        case "session.pin": togglePin()
        case "session.rename", "session.autoname": renameSession(command)
        case "session.kind": changeKind(command)
        case "sessions.close.ready": confirmCloseReady()
        case "session.park" where mode == .visual && !sessionSelectActive,
             "session.close" where mode == .visual && !sessionSelectActive:
            say("\(command.name == "session.close" ? "x" : "zz") acts on sessions: select them on the Sessions list")
        case "session.park" where sessionSelectActive: parkSelectedSessions()
        case "session.park": updateCurrent { $0.parked.toggle() }
        case "session.close" where sessionSelectActive: confirmCloseSelectedSessions()
        case "session.close": confirmClose()
        case "session.delete" where sessionSelectActive: confirmDeleteSelectedSessions()
        case "session.delete": confirmDelete()
        case "session.import.path": openPathImport()
        case "session.import.agent": openAgentImport()
        case "session.import":
            if command.arguments.isEmpty {
                openImportPicker()
            } else {
                importPath(command.arguments.joined(separator: " "))
            }
        case "session.back": goBack()
        case "session.mru.next", "session.mru.prev": stepRecency(backward: command.name == "session.mru.prev")
        case "session.agent": typeIntoAgent()
        case "pin.jump": jumpToPin(Int(command.arguments.first ?? "") ?? 1)
        case "session.go": goToSession(command.arguments.first ?? "")
        case "work.start" where command.arguments.first == "--agent":
            // `:agent codex`: Start work with that agent chosen.
            let name = command.arguments.dropFirst().first ?? ""
            openStartWork(prompt: "")
            if startWork?.choose(agent: name) == false {
                flash = "no agent \(name) (\(settings.agents.map(\.name).joined(separator: ", ")))"
            }
        case "work.start": openStartWork(prompt: command.arguments.joined(separator: " "))
        case "work.start.panel": openStandaloneStartWork()
        case "resume": Task { await offerResume(domain: currentDomain, asked: true) }
        case "summary": showAwaySummary()
        case "session.open": openSession(matching: command.arguments.joined(separator: " "))
        case "tab.go":
            if let n = command.arguments.first.flatMap(Int.init) ?? command.count, currentTabs.indices.contains(n - 1) {
                selectTab(n - 1)
            } else {
                flash = "no tab \(command.arguments.first ?? "") (this session has \(currentTabs.count))"
            }
        case "filter.clear":
            filtering = false
            clearFilter(view)
        case "app.activate": activateHeed()
        case "pr.track": trackPull(command.arguments.first)
        case "pr.untrack": untrackPull(command.arguments.first)
        case "select.pin": pinSelected()
        case "agent.switch":
            switchAgent(
                to: command.arguments.first, model: command.arguments.dropFirst().first,
                effort: command.arguments.dropFirst(2).first
            )
        case "agent.resume": resumeAgent(command.target, fresh: false)
        case "agent.fresh": resumeAgent(command.target, fresh: true)
        case "agent.resume.copy": copyResumeCommand(command.target)
        case "session.reconnect": reconnect(command.target)
        case "agent.resume.dismiss":
            dismissResumeBanner(command.target)
            dismissHandoverOffer(command.target)
        case "session.handover": handOver(command)
        case "session.handover.preview": handoverBrief(command, copy: false)
        case "session.handover.copy": handoverBrief(command, copy: true)
        case "work.again":
            // Again from a session that started from external work: the new one holds its setup back too.
            openStartWork(
                prompt: currentSession?.prompt ?? "", chat: currentSession?.isChat == true,
                external: currentSession?.origin?.work, externalEntry: .reopen
            )
        case "chat.promote": promoteChat()
        case "chat.new": openStartWork(prompt: command.arguments.joined(separator: " "), fromCursor: false, chat: true)
        case "worktree.new":
            openStartWork(prompt: "")
            if let repo = reposUnderCursor.first {
                let location = worktreeRows.indices.contains(repoCursor)
                    ? worktreeRows[repoCursor].location : .local
                startWork?.choose(repo: StartContext.id(repo, location))
            }
        case "repo.scan": rescan()
        case "repo.add":
            if command.arguments.isEmpty { openAddRepo() } else { addRepo(command.arguments.joined(separator: " ")) }
        case "repo.reveal": revealRepo()
        case "select.shell": openWorktreeShell()
        case "select.reveal": revealWorktree()
        case "browse.tab": openBrowseTab(command.arguments.first)
        case "notes.open", "notes.add", "notes.edit", "notes.toggle", "notes.addnow", "notes.remove", "notes.more",
             "notes.fewer", "notes.auto", "notes.card.edit", "notes.card.undo", "notes.card.dismiss", "notes.card.ok",
             "notes.sheet.done", "notes.sheet.edit", "notes.sheet.every", "notes.sheet.claude", "notes.sheet.repos",
             "notes.sheet.repo", "notes.sheet.remove":
            performNotes(command)
        case "undoes.ok", "undoes.restore", "undoes.replace", "undoes.notrelated", "undoes.open", "undoes.dismiss":
            performUndoes(command)
        case "cleanup.rules": perform(CommandInvocation(name: "settings.open", arguments: ["worktrees"]))
        // From the bottom of the agent's tab, `pane.down` goes on to the Runs card; any move off the card goes back.
        case "pane.left": leaveRuns(); moveFocus(.left)
        case "pane.right": leaveRuns(); moveFocus(.right)
        case "pane.up": leaveRuns(); moveFocus(.up)
        case "pane.down": if !focusRunsBelow() { moveFocus(.down) }
        case "pane.split.right": split(.horizontal)
        case "pane.split.below": split(.vertical)
        case "pane.zoom": updateTab { $0.zoomed.toggle() }
        case "pane.close": confirmClosePane()
        case "pane.plan": togglePlan()
        case "tab.close": closeTab()
        case "tab.next": cycleTab(by: count)
        case "tab.prev": cycleTab(by: -count)
        case "tab.new": newTab()
        case "tab.move.left": moveActiveTab(by: -count)
        case "tab.move.right": moveActiveTab(by: count)
        case "pane.wider": resizePane(.horizontal, by: count)
        case "pane.narrower": resizePane(.horizontal, by: -count)
        case "pane.taller": resizePane(.vertical, by: count)
        case "pane.shorter": resizePane(.vertical, by: -count)
        case "pane.equalize": updateTab { $0.tree = $0.tree.equalized() }
        case "task.run": runTask(named: command.arguments.joined(separator: " ").nilIfEmpty)
        case "task.run.tab": runTask(named: command.arguments.joined(separator: " ").nilIfEmpty, inTab: true)
        case "task.refresh": refreshTasks()
        case "task.rerun": rerunLastTask()
        case "task.show": showRunsCard()
        case "task.stop": stopRunningTask()
        case "taskrun.send", "taskrun.again", "taskrun.stop", "taskrun.copy", "taskrun.zoom", "taskrun.next",
             "taskrun.prev", "taskrun.close", "taskrun.close.finished", "taskrun.close.all", "taskrun.leave":
            performTaskRun(command.name)
        case "view":
            // Insights opens on its dashboard, and the timeline is History with every event unfolded.
            if command.arguments.first == "insights" {
                view = .dashboard
            } else if ["autopilot", "watch"].contains(command.arguments.first) {
                performAutopilot(CommandInvocation(name: "view.autopilot"))
            } else if command.arguments.first == "timeline" {
                showEveryEvent()
            } else if command.arguments.first == "repos" {
                openBrowseTab("worktrees")
            } else if let target = AppView(rawValue: command.arguments.first ?? "") {
                view = target
            }
        case "view.insights", "view.history": view = .dashboard
        case "view.log": view = .log
        case "history.calls": view = view == .log ? .dashboard : .log
        case "view.timeline": showEveryEvent()
        case "view.ledger": view = .ledger
        case "view.mindmap": view = .mindmap
        case "view.standup": view = .standup
        case "view.dashboard": view = .dashboard
        case "view.goals": view = .goals
        case "view.recall", "recall.ask", "recall.page.next", "recall.page.prev", "recall.page", "recall.org.next",
             "recall.org.prev", "recall.only", "recall.scope", "recall.scope.clear", "recall.open", "recall.back",
             "recall.another", "recall.outdated", "recall.rename", "recall.merge", "recall.end.dropped",
             "recall.session", "recall.notes", "recall.follow", "recall.component", "recall.chip":
            performRecall(command)
        case "goal.doc": toggleGoalDoc()
        case "goal.overview": showGoalOverview()
        case "goal.guide": toggleGoalGuide()
        case "goal.jump": jumpToGoal()
        case "goal.new": newGoal(command.arguments, from: command.target)
        case "goal.promote": promoteToGoal(from: command.target)
        case "goal.promote.go": confirmPromotion()
        case "goal.promote.skip": skipHandoff()
        case "goal.promote.dismiss": setPromotionAside(from: command.target)
        case "goal.attach": attachGoal(command.arguments)
        case "goal.detach": detachGoal()
        case "goal.archive": archiveGoal()
        case "goal.delete": deleteGoal()
        case "goal.open": openGoalRow()
        case "goal.focus": goals.toggleFocus()
        case "goal.edit": editGoal()
        case "goal.restore": restoreGoal(command.arguments)
        case "goal.lead": showGoalSub(.lead)
        case "goal.board": showGoalSub(.board)
        case "goal.plan": planGoal(asked: true)
        case "goal.proposal.accept": answerProposal(.accept, command.arguments)
        case "goal.proposal.reject": answerProposal(.reject, command.arguments)
        case "goal.proposal.edit": answerProposal(.edit, command.arguments)
        case "goal.undo": undoGoalEdit()
        case "goal.sharpen": sharpenGoal()
        case "goal.unassigned": showUnassigned()
        case "goal.unassigned.how": toggleUnassignedHow()
        case "goal.ask.yes": answerGoalYes()
        case "goal.ask.no": answerGoalNo()
        case "goal.ask.move": answerGoalMove(command.arguments)
        case "goal.ask.ignore": answerGoalIgnore()
        case "goal.attach.undo": undoGoalAttach()
        case "goal.attach.find": findGoalNow()
        case "goal.personas": toggleGoalPersonas()
        case "persona.session": spawnPersona(.session)
        case "persona.chat": spawnPersona(.chat)
        case "persona.reviewer": spawnPersona(.reviewer)
        case "persona.edit": editPersona()
        case "persona.derive": derivePersonas(asked: true)
        case "persona.share": sharePersona()
        case "persona.use": usePersona(command.arguments)
        case "goal.bar": pinGoalBar(command.arguments)
        case "goal.bars.accept": confirmGoalBars()
        case "goal.reopen": reopenGoal()
        case "goal.mirror": toggleGoalMirror()
        case "goal.tracker": setGoalTracker(command.arguments)
        case "goal.mirror.sync": syncGoalMirrorNow()
        case "goal.mirror.open": openGoalOnGitHub()
        case "goal.mirror.yes": answerMirrorAsk(yes: true)
        case "goal.mirror.no": answerMirrorAsk(yes: false)
        case "goal.source.add": addGoalSource(command.arguments)
        case "goal.source.remove": removeGoalSource(command.arguments)
        case "goal.source.edit": editGoalSource(command.arguments)
        case "goal.source.rule": setGoalSourceRule(command.arguments)
        case "goal.source.accept": acceptGoalSource()
        case "goal.source.dismiss": dismissGoalSource()
        case "goal.source.sync": syncGoalSourcesNow()
        case "goal.swarm": showGoalSub(.plan)
        case "lead.say": beginLeadTyping(command.arguments)
        case "lead.pace": beginLeadTyping(["Change the pace: "])
        case "lead.jump": jumpToLeadAsk()
        case "lead.restart": restartSelectedLead()
        case "goal.summary": toggleGoalSummary()
        case "rail.filter": beginRailFilter()
        case "rail.agent": toggleRailAgent(command.arguments.first ?? "")
        case "rail.fold": toggleRailSection(command.arguments.first ?? "")
        case "board.pick": pickBoardPart(command.arguments.first)
        case "lead.updates": setLeadUpdates(command.arguments.first)
        case "item.expand": expandRunningItem(command.arguments.first)
        case "item.edit": beginItemEdit(command.arguments.first)
        case "worker.open": openWorkerGlance(command.arguments.first)
        case "swarm.task.retry": retryTask(command.arguments.first)
        case "swarm.new": newSwarm(command.arguments, from: command.target)
        case "swarm.start": startSwarmOnGoal()
        case "swarm.stop": stopSwarm()
        case "swarm.approve": approvePlan()
        case "swarm.accept": acceptPlanChange()
        case "swarm.reject": rejectPlanChange(command.arguments)
        case "swarm.task.edit": editPlanTaskFromAnyPane()
        case "swarm.task.add": addPlanTask(command.arguments)
        case "swarm.task.move": movePlanTask(command.arguments.first)
        case "swarm.task.drop": dropPlanTask()
        case "swarm.replan": replanSwarm(command.arguments)
        case "swarm.answer": answerSwarm(command.arguments)
        case "swarm.answer.option": answerSwarmOption(command.arguments.first)
        case "swarm.controller": askController()
        case "swarm.similar": armSimilar()
        case "swarm.overrule": overruleSwarm(command.arguments)
        case "swarm.log.who": cycleLogActor(command.arguments.first)
        case "swarm.log.jump": jumpSteering()
        case "swarm.send": sendSwarmMessage(command.arguments)
        case "swarm.diff": togglePlanDiff()
        case "swarm.restore": restorePlan(command.arguments)
        case "swarm.pause": toggleSwarmPause()
        case "swarm.task.pause": toggleTaskPause()
        case "swarm.task.swap": swapTaskAgent(command.arguments.first)
        case "swarm.task.host": setTaskHost(command.arguments.first)
        case "swarm.host": setSwarmHost(command.arguments.first)
        case "swarm.task.open": openTaskWorker(command.arguments.first)
        case "swarm.land": landTask()
        case "swarm.order": toggleMergeOrder()
        case "swarm.followup": followUpSwarm()
        case "swarm.summary": rewriteSwarmSummary()
        case "swarm.stuck": setStuckSettings(command.arguments)
        case "swarm.merge": setSwarmMerge(command.arguments.first)
        case "swarm.rule.delete": deleteRepeatRule(command.arguments.first)
        case "review.recheck": recheckReviewers(command.arguments)
        case "reviewer.spawn": spawnReviewer(command.arguments)
        case "reviewer.remove": removeReviewer(command.arguments)
        case "goal.evaluations": toggleGoalEvaluations()
        case "eval.fix": fixFriction()
        case "eval.accept": acceptFriction()
        case "eval.rewalk": rewalk(command.arguments)
        case "eval.lens": pickEvaluationLens(command.arguments)
        case "history.dashboard": view = .dashboard
        case "dashboard.range": dashboard.cycleRange(command.arguments.first)
        case "history.ledger": view = view == .ledger ? .dashboard : .ledger
        case "history.list": view = view == .history ? .dashboard : .history
        case "history.standup": view = view == .standup ? .dashboard : .standup
        case "history.audit": view = view == .audit ? .dashboard : .audit
        case "audit.grants":
            guard view == .audit else { return flash = "\(keyText(for: "history.audit")) opens Audit first" }
            audit.toggleSection()
        case "audit.revoke": revokeSelectedGrant()
        case "audit.export": exportAudit()
        case "audit.session":
            guard let id = audit.selected?.action.session else { return flash = "no session behind it" }
            guard sessions.contains(where: { $0.id == id }) else { return flash = "its session is closed" }
            show(sessionID: id)
        case "history.telemetry":
            view = view == .telemetry ? .dashboard : .telemetry
            if view == .telemetry { telemetry.reload() }
        case "telemetry.range", "telemetry.agent", "telemetry.repo", "telemetry.model", "telemetry.kind",
             "telemetry.live", "telemetry.open", "telemetry.proxy.off", "telemetry.banner.hide":
            performTelemetry(command)
        case "session.trace", "trace.turn.next", "trace.turn.prev", "trace.span.next", "trace.span.prev":
            performTrace(command)
        case "standup.run", "standup.copy", "standup.copy.all", "standup.question", "standup.org.next",
             "standup.org.prev":
            performStandup(command)
        case "history.mindmap":
            view = view == .mindmap ? .dashboard : .mindmap
            if view == .mindmap, !isFixture { Task { await refreshLooseEnds(mindmap.instance) } }
        case "mindmap.in", "mindmap.out", "mindmap.less", "mindmap.more", "mindmap.org.next", "mindmap.org.prev",
             "mindmap.accept", "mindmap.decline", "mindmap.done", "mindmap.pin", "mindmap.nest", "mindmap.lift",
             "mindmap.rename",
             "mindmap.move", "mindmap.join", "mindmap.name", "mindmap.open", "mindmap.session", "mindmap.link.next",
             "mindmap.link.prev", "mindmap.goal":
            performMindmap(command)
        case "ledger.summarize": summarizeLedgerNow()
        case "ledger.version.older": ledger.stepVersion(by: -1)
        case "ledger.version.newer": ledger.stepVersion(by: 1)
        case "ledger.edit": editLedger(command.arguments)
        case "history.events", "history.timeline":
            if view == .history { historyBrowser.toggleEvents() } else { showEveryEvent() }
        case "history.sort": historyBrowser.sortBy(command.arguments)
        case "timeline.kind": historyBrowser.change { $0.cycleKind(command.arguments.first) }
        case "timeline.repo":
            let repos = historyBrowser.choices.repos
            historyBrowser.change { $0.cycleRepo(among: repos, named: command.arguments.first) }
        case "timeline.where":
            let places = historyBrowser.choices.places
            historyBrowser.change { $0.cyclePlace(among: places, named: command.arguments.first) }
        case "timeline.gone": historyBrowser.change { $0.showGone.toggle() }
        case "log.kind": callLog.change { $0.cycleKind(named: command.arguments.first) }
        case "log.failed": callLog.change { $0.failedOnly.toggle() }
        case "log.slow": callLog.change { $0.slowOnly.toggle() }
        case "log.writes": callLog.change { $0.githubWritesOnly.toggle() }
        case "log.caller":
            let caller = callLog.selected?.caller
            callLog.change { $0.toggleCaller($0.caller == nil ? caller : nil) }
        case "log.callers":
            let known = callLog.callers
            callLog.change { $0.cycleCaller(among: known, named: command.arguments.first) }
        case "log.see":
            view = .log
            callLog.see(caller: command.arguments.first ?? BrowseFetch.caller)
        case "log.agent":
            let agent = callLog.selected?.agent
            callLog.change { $0.toggleAgent($0.agent == nil ? agent : nil) }
        case "log.copy":
            if let call = callLog.selected {
                callLog.copy(call)
                flash = "copied: \(call.command)"
            }
        case "autopilot.open" where openTile(): break
        case "helper.do", "helper.always", "helper.other", "helper.watch", "helper.takeover", "helper.steer",
             "helper.pause", "helper.stop", "helper.zoom", "helper.close", "helper.allow", "helper.allow.always",
             "helper.deny", "helper.push", "helper.push.only", "helper.throwaway", "helper.diff", "helper.tile.next",
             "helper.tile.prev", "helper.menu.next", "helper.menu.prev", "helper.menu.pick", "helper.menu.close",
             "helper.dismiss":
            performHelper(command)
        case "view.browse", "sessions.repos.open", "sessions.worktrees.open", "browse.open", "browse.scope",
             "browse.scope.next",
             "browse.scope.prev",
             "browse.scope.toggle", "browse.repos.order", "browse.repos.refresh", "browse.foryou", "browse.seen.all",
             "browse.query.next", "browse.query.prev", "browse.query.save", "browse.older", "browse.refresh",
             "browse.sort", "browse.filter.add", "browse.filter.remove", "browse.query.rename", "browse.query.delete",
             "browse.query.up", "browse.query.down", "browse.view.new", "browse.read", "browse.fix", "browse.implement",
             "browse.copy.link", "browse.copy.ref", "browse.query.count", "browse.org.open", "browse.scope.own",
             "browse.chat", "browse.review", "browse.tell", "browse.agents", "browse.from.sessions",
             "browse.from.goals",
             "browse.run.close", "browse.run.keep",
             "browse.run.steer",
             "browse.reader.down", "browse.reader.up",
             "browse.run.review.post", "browse.run.review.edit", "browse.run.review.discard", "browse.clone.go",
             "browse.clone.only", "browse.clone.folder", "browse.select.all", "browse.bulk.session",
             "browse.bulk.goal", "browse.bulk.each", "browse.bulk.label", "browse.bulk.assign", "browse.bulk.comment",
             "browse.bulk.close":
            performBrowse(command)
        case "view.autopilot", "view.watch", "autopilot.cando", "autopilot.where", "autopilot.now", "autopilot.stalled",
             "autopilot.done", "autopilot.move", "autopilot.on", "autopilot.ask", "autopilot.off",
             "autopilot.everywhere",
             "autopilot.open", "autopilot.settings", "autopilot.what", "autopilot.repo":
            performAutopilot(command)
        case "view.sessions": view = .sessions
        case "view.prs": view = .prs
        case "overlay.help":
            overlay = overlay == .help ? nil : .help
            helpTab = nil
            helpSearch.set("")
            helpSearching = false
        case "tutor": openTutor(command.arguments)
        case "host.open": openHostsPicker()
        case "host.filter": filterByHost(command.arguments.first)
        case "host.roots": chooseHostRoots(command.arguments.first)
        case "agents.stop": confirmStopAgents()
        case "update.check":
            if Updater.shared.isRunning { Updater.shared.checkForUpdates() } else {
                flash = "updates are off in this build: release builds check GitHub once a day"
            }
        case "tutor.hide": hideTutorReminder(all: command.arguments.first == "all")
        case "inference.setup": openInferenceSetup()
        case "inference.hide": hideInferenceReminder(always: command.arguments.first == "always")
        case "whatsnew.show": showWhatsNew()
        case "nudges.hide": hideNudgePill(always: command.arguments.first == "always")
        case "hunch.download": downloadHunch(command.arguments.first)
        case "hunch.cancel": cancelHunchDownload(command.arguments.first)
        case "hunch.delete": deleteHunchModel(command.arguments.first)
        case "hunch.retrain": retrainHunch()
        case "hunch.reset": resetHunch()
        case "hunch.screen": readScreenWithHunchNow()
        case "tutor.back", "tutor.skip", "tutor.exit":
            guard tutor != nil else {
                flash = "the tutor is not running (:tutor starts it)"
                return
            }
            switch command.name {
            case "tutor.back": tutorBack()
            case "tutor.skip": tutorSkip()
            default: onTutorRequest?(.exit)
            }
        case "overlay.diff": toggleDiff()
        case "diff.hunk.next": jumpHunk(by: 1)
        case "diff.hunk.prev": jumpHunk(by: -1)
        case "diff.file.next": moveDiffFile(by: 1)
        case "diff.file.prev": moveDiffFile(by: -1)
        case "diff.scope.next": cycleDiffScope(by: 1)
        case "diff.scope.prev": cycleDiffScope(by: -1)
        case "diff.scope": chooseDiffScope(command.arguments.first)
        case "diff.source": chooseDiffSource(command.arguments.first)
        case "diff.source.next": stepDiffSource(by: 1)
        case "diff.source.prev": stepDiffSource(by: -1)
        case "diff.source.menu": diffSourceMenu.toggle()
        case "diff.send": sendQueuedNotes()
        case "diff.threads": openDiffThreads(command.target?.pulls?.first ?? command.arguments.first
                .flatMap(PullRef.init(url:)))
        case "diff.thread.next": stepDiffThread(by: 1)
        case "diff.thread.prev": stepDiffThread(by: -1)
        case "diff.thread.pick": changeDiffThread(command.arguments.first, pick: true)
        case "diff.thread.skip": changeDiffThread(command.arguments.first, pick: false)
        case "diff.note.edit": editDiffNote(command.arguments.first)
        case "diff.note.remove": removeDiffNote(command.arguments.first)
        case "diff.commit": cycleDiffCommit(command.arguments.first)
        case "diff.split": diffSplit.toggle()
        case "diff.back": diffBackToList()
        case "diff.ask":
            if diffShowsList { diffScreen = .file } else { openDiffNote() }
        case "diff.ask.now": askAboutHunk()
        case "diff.copy": copyDiffLocation()
        case "diff.edit": openDiffFile()
        case "rail.pill", "rail.pill.prev", "rail.ports", "rail.port.down", "rail.port.up", "rail.port.open",
             "rail.port.copy", "rail.timeline", "timeline.older", "timeline.newer", "timeline.down",
             "timeline.up", "timeline.tab", "timeline.copy", "rail.pulls", "rail.issues", "popout.down",
             "popout.up", "popout.open", "popout.tab", "popout.chip", "popout.filter":
            performRail(command)
        case "rail.flyout", "rail.flyout.down", "rail.flyout.up", "rail.flyout.open", "rail.drawer.full",
             "rail.drawer.next", "rail.drawer.prev", "rail.drawer.act":
            performNarrowRail(command)
        case "rowcard.show": toggleRowCard()
        case "glance.pulls", "glance.repos", "glance.down", "glance.up", "glance.open", "glance.chip", "glance.act",
             "glance.browse", "glance.filter":
            performGlance(command)
        case "notices.log", "notices.filter", "notices.copy", "notices.clear", "notices.dismiss", "notices.details",
             "notices.row", "notices.toggle", "notices.fix", "notices.retry", "notices.diagnose", "notices.shell",
             "notices.items":
            performNotices(command)
        case "worktree.menu", "worktree.sync", "worktree.reveal", "worktree.copy", "worktree.shell", "worktree.editor",
             "worktree.update", "worktree.push", "worktree.row", "worktree.run":
            performWorktree(command)
        case "overlay.close":
            // ⎋ over selected lines drops the selection first, as it leaves VISUAL anywhere else.
            if overlay == .diff, diffSourceMenu {
                diffSourceMenu = false
            } else if overlay == .diff, mode == .visual {
                engine.enter(.normal)
                modeChanged(from: .visual)
            } else if overlay == .diff, DiffFileList.escape(diffScreen, cardWidth: diffCardWidth) == .backToList {
                diffBackToList()
            } else {
                closeTopmost()
            }
        case "inspector.toggle": inspectorVisible.toggle()
        case "sidebar.toggle":
            sessionRailFlyout.dismiss()
            sidebarCollapsed.toggle()
        case "zen.toggle", "zen.quiet", "zen.appearance", "window.pin", "terminal.larger", "terminal.smaller",
             "terminal.reset":
            performZen(command)
        case "rail.toggle": toggleRail(command.arguments.first)
        case "sidebar.titles": sidebarShowsTitles.toggle()
        case "inspector.tackle", "inspector.resolve", "inspector.copy": performInspector(command)
        case "sessions.group", "sessions.sort", "sessions.rows", "sessions.reverse": changeSessionsView(command)
        case "sessions.menu", "sessions.menu.pick": performSessionsMenu(command)
        case "sessions.fold": foldCurrentGroup()
        case "pilot.green.now": makeGreenNow()
        case "pilot.green.settings": toggleQuickSettings(.green)
        case "pilot.merge.settings": toggleQuickSettings(.merge)
        case "mode.normal", "mode.insert", "mode.visual", "mode.command", "mode.hint":
            // A key has switched already (ModeEngine does); from `:` the switch happens here.
            if let target = Mode(rawValue: String(command.name.dropFirst(5))), engine.mode != target {
                engine.enter(target)
            }
            if command.name == "mode.insert", view != .sessions || currentTab == nil { engine.enter(.normal) }
            hintThenInsert = false
            hintInsertOrigin = false
        case "hint.insert":
            // The old `F`: HINT, and the label picked jumps and types. In HINT an uppercase label does the same.
            engine.enter(.hint)
            hintThenInsert = true
            hintInsertOrigin = true
        case "command.submit": submitCommandLine()
        case "command.complete": completeCommandLine(by: 1)
        case "command.complete.prev": completeCommandLine(by: -1)
        case "select.toggle": toggleRow()
        case "select.copy": if view == .browse { browseCopy(link: true) } else { copySelectedPaths() }
        case "select.open": openSelected()
        case "select.remove": confirmRemoveSelected()
        case "session.filter": if !openSessionPillFilter() { startFilter() }
        case "cleanup.run": confirmSweep()
        case "github.sync":
            Task { await syncGitHub() }
            // Browse reads its own query, not the sync's parts: File > Sync GitHub now refreshes what is on screen.
            if view == .browse {
                if isFixture { say("fixture: no IO, nothing to sync") } else { browse.fetch(.refresh) }
            }
        case "refresh.pulls": Task { await refreshTracked() }
        case "items.start": startFromItems()
        case "items.add": addItemsToSession()
        case "open.reader": openReader()
        case "open.browser": openInBrowser()
        case "open.repo": openRepo()
        case "links.pick": pickLinks()
        case "issue.add": addIssue(command.arguments.first)
        case "issue.remove": removeIssue(command.arguments.first)
        case "overlay.item": toggleItemOverlay()
        case "jump.back": closeReaderOrOverlay()
        // feedback.mode and feedback.watch were their names before the pilot settings; both still work.
        case "pilot.green", "feedback.mode": cyclePilotGreen(command.arguments.first)
        case "pilot.watch", "feedback.watch": togglePilotWatch()
        case "pilot.pause": pausePilot(command.arguments.first)
        case "pilot.retry": retryPilot()
        case "pilot.run": showRun()
        case "pilot.run.stop":
            if let ref = commandTarget?.pulls?.first, stopHelperWork(for: ref) { break }
            stopRun()
        case "pilot.why": showPilotWhy()
        case "pilot.merge": togglePilotMerge()
        case "pilot.merge.now": mergeNow(confirmed: command.arguments.first == PullActions.mergeConfirmed)
        case "pilot.merge.setup": setUpMerging()
        case "pilot.copilot":
            let refs = pilotTargets
            if refs.isEmpty { flash = noOpenPR } else { Task { await askCopilot(refs, byHand: true) } }
        case "pilot.reviewers":
            let refs = pilotTargets
            if refs.isEmpty { flash = noOpenPR } else { Task { await requestReviews(refs, byHand: true) } }
        case "pilot.reviewers.trust": trustSuggestedReviewer(command.arguments.first)
        case "pilot.reviewers.dismiss": dismissSuggestedReviewer(command.arguments.first)
        case "merge.run": runMergeCommand(command.arguments.first)
        case "merge.queue": showMergeQueue(command.arguments.first)
        case "feedback.session": startFromPull()
        case "pr.session": jumpToPullSession()
        case "history.reopen": reopenSelected()
        case "history.again":
            openStartWork(
                prompt: selectedHistory?.session.prompt ?? "", chat: selectedHistory?.session.isChat == true,
                external: selectedHistory?.session.origin?.work, externalEntry: .reopen
            )
        case "history.outcome": cycleOutcome(named: command.arguments)
        // :q in the tutor leaves the tutor, as its banner says; it never quits the app from there.
        case "app.quit": if tutor != nil { onTutorRequest?(.exit) } else { NSApp.terminate(nil) }
        case "config.edit": NSWorkspace.shared.open(configFile)
        case "tools.detect": Task { await detectTools(force: true) }
        case "settings.open":
            if let name = command.arguments.first {
                guard let page = SettingsPage.named(name) else {
                    flash = "no Settings page \(name) (\(CommandCompletions.settingsSections.joined(separator: ", ")))"
                    return
                }
                guard openSettingsPage(page, rest: Array(command.arguments.dropFirst())) else { return }
            }
            showSettings()
        case "settings.advanced":
            settingsFilter.showAdvanced.toggle()
            flash = settingsFilter.showAdvanced ? "Settings: advanced settings shown" : "Settings: advanced settings hidden"
            showSettings()
        case "settings.modified":
            settingsFilter.onlyModified.toggle()
            flash = settingsFilter.onlyModified ? "Settings: only modified settings" : "Settings: every setting"
            showSettings()
        case "settings.find":
            settingsQuery = command.arguments.joined(separator: " ")
            settingsFindAsked = true
            showSettings()
        case "settings.row", "settings.row.edge", "settings.change", "settings.toggle", "settings.search",
             "settings.keys", "settings.close":
            performSettingsKey(command)
        case "settings.configure": openConfigure()
        case "welcome": showFirstRun()
        case "repo.toolchain": openToolchain(command.arguments.first)
        case "toolchain.trust", "toolchain.start", "toolchain.skip", "toolchain.retry", "toolchain.output",
             "toolchain.dismiss", "toolchain.folder", "toolchain.cancel", "toolchain.runanyway":
            performToolchain(command)
        case "setup.review": reviewSetup()
        case "repo.setup": openRepoSetup(command.arguments.first)
        case "setup.approve": approveSetup()
        case "setup.never": neverSetup()
        case "setup.edit": editSetup()
        case "approvals.open", "approvals.next", "approvals.prev", "approvals.allow", "approvals.deny",
             "approvals.deny.reason", "approvals.always", "approvals.allow.all", "approvals.deny.all",
             "approvals.allow.read", "approvals.session":
            _ = performApprovals(command)
        case "goal.wizard", "goal.tldr", "wizard.leave", "wizard.discard", "wizard.next", "wizard.keep", "wizard.step",
             "wizard.row", "wizard.pick", "wizard.answer", "wizard.expand", "wizard.raw", "wizard.invite",
             "wizard.invite.pick", "wizard.add", "wizard.edit", "wizard.remove", "wizard.use", "wizard.define",
             "wizard.handoff.edit", "tldr.copy", "tldr.act":
            _ = performWizard(command)
        case "go.row", "go.pick", "go.step", "go.part", "go.pin", "go.unpin", "go.tracker", "go.sub", "go.lead",
             "go.start", "go.save":
            _ = performGo(command)
        case "goals.group", "goals.sort", "goals.show", "goals.rows", "goals.fold":
            _ = performGoalsList(command)
        case "page.move", "page.fold", "page.steer", "page.pick", "page.answer":
            _ = performSplit(command)
        case "personas.open", "personas.move", "personas.toggle", "personas.try", "personas.edit", "personas.share",
             "personas.join", "personas.add", "personas.pick", "personas.read", "personas.repo", "personas.describe",
             "personas.overlap", "personas.drafted", "personas.define", "personas.answer", "personas.option",
             "personas.next", "personas.save", "personas.close":
            _ = performPersonas(command)
        case "panel.ask", "panel.notnow", "panel.never", "panel.send", "panel.talk", "panel.say", "panel.dismiss",
             "panel.close", "panel.row", "panel.pr", "panel.open", "personas.sessions", "personas.signal",
             "personas.signal.toggle":
            _ = performSessionPanel(command)
        case "helpers.loose", "helpers.never", "helpers.back", "helpers.menu", "side.move", "side.ask", "side.issue",
             "side.dismiss", "side.undo", "side.type", "side.go", "side.tick", "side.close":
            _ = performSideHelpers(command)
        default:
            flash = "\(command.name): not built yet"
        }
    }

    /// What the command being performed acts on, when a right-click menu named it (see `CommandTarget`).
    private(set) var commandTarget: CommandTarget?

    /// The cursor onto a row named by id, in the view you are in: a list that changed while a menu was open still
    /// acts on the row clicked.
    func moveCursor(_ list: AppView, to id: String) {
        guard list == view else { return }
        if list == .goals { return goals.point(to: id) }
        let ids: [String] = switch list {
        case .repos: worktreeRows.map(\.id)
        case .notes: notesPage.map { $0.rows.map(\.id) + $0.noticed.map(\.id) } ?? []
        case .history: historyRows.map(\.id)
        case .log: callLog.rows.map { String($0.id) }
        case .ledger: ledger.rows.map(\.id)
        case .dashboard: dashboard.board.shipped.map(\.id)
        case .mindmap: mindmap.siblings.map(\.id)
        case .standup: standup.rows.map(\.id)
        case .telemetry: telemetry.board.rows.map(\.id)
        case .audit: audit.rowIDs
        case .sessions, .goals: []
        default: itemIDs(list)
        }
        if let index = ids.firstIndex(of: id) { setRow(index) }
    }

    /// `<Esc>` in NORMAL: the reader, an overlay, then back from a view to Sessions.
    func closeTopmost() {
        if pilotQuick != nil {
            pilotQuick = nil
        } else if closeRail() {
            return
        } else if issueReader != nil {
            issueReader = nil
        } else if reader != nil {
            reader = nil
        } else if overlay != nil {
            overlay = nil
        } else if statusPopover != nil {
            statusPopover = nil
        } else if zen.shape.size == .mini {
            // The Mini card collapses to its pill, and the pill opens the card again.
            toggleMiniPill()
        } else {
            // Nothing left to close: ⎋ takes an error off the status card (the log keeps it).
            notices.dismiss(errors: true, now: Date())
            noticeClock = Date()
        }
        // Never a view change: views are places of their own, not layers over Sessions.
    }

    private func submitCommandLine() {
        let line = commandText.trimmingCharacters(in: .whitespaces)
        engine.enter(.normal)
        commandText = ""
        guard !line.isEmpty else { return }
        let invocation = CommandAliases.resolve(line)
        guard Commands.spec(invocation.name) != nil else {
            flash = "unknown command: \(invocation.name)"
            return
        }
        perform(invocation)
    }

    /// ⇥ and ↓ (`by: 1`), ⇧⇥ and ↑ (`by: -1`): one match is taken; several are first narrowed to what they share,
    /// then taken in turn, the list staying as it was for the line you typed.
    private func completeCommandLine(by step: Int) {
        let anchor = completionAnchor ?? commandText
        let matches = CommandCompletions.candidates(anchor, completionContext)
        guard !matches.isEmpty else { return }
        if matches.count == 1 {
            commandText = matches[0].line
            completionAnchor = nil
            completionIndex = nil
            return
        }
        if completionAnchor == nil {
            let shared = matches.map(\.line).reduce(matches[0].line) { String($0.commonPrefix(with: $1)) }
            if shared.count > commandText.count {
                commandText = shared
                return
            }
        }
        completionAnchor = anchor
        let next = completionIndex.map { $0 + step } ?? (step > 0 ? 0 : matches.count - 1)
        completionIndex = (next % matches.count + matches.count) % matches.count
        commandText = matches[completionIndex ?? 0].line
    }

    /// Every match for the command line, while it is open: for the line typed, not the one cycled to.
    var commandCompletions: [CommandCompletion] {
        guard mode == .command else { return [] }
        let line = completionAnchor ?? commandText
        // The names (before a space) need no context; building it reads every session, agent and goal.
        return CommandCompletions.candidates(line, line.contains(" ") ? completionContext : CompletionContext())
    }

    /// The hint of each command in `:`'s list, indexed once per keymap, scope and mode (a row looked its own up, which
    /// scanned every binding: 200 ms for the empty line).
    @ObservationIgnored private var cachedKeyHints: (key: [AnyHashable], hints: CommandKeyHints)?

    func commandKeyHints() -> CommandKeyHints {
        let key: [AnyHashable] = [engine.keymapsGeneration, engine.scope, mode]
        if let cached = cachedKeyHints, cached.key == key { return cached.hints }
        let hints = CommandKeyHints(
            keymaps: engine.keymaps, scoped: engine.scopedKeymaps, scope: engine.scope, mode: mode
        )
        cachedKeyHints = (key, hints)
        return hints
    }

    /// What `:` completes arguments over: this session's tabs, PRs and issues, every session, pin, host and agent.
    private var completionContext: CompletionContext {
        var context = CompletionContext()
        let ordered = list.ordered
        context.sessions = ordered.map(\.title)
        context.pins = list.pins.map(\.title)
        context.tabs = currentTabs.map(\.title)
        context.hosts = Array(Set(config.hosts.keys).union(sessions.compactMap(\.host))).sorted()
        context.agents = settings.agents.map(\.name)
        context.currentAgent = currentSession?.agent
        context.catalogs = settings.agents.reduce(into: [:]) { $0[$1.name] = modelCatalog($1.name) }
        context.mergeRepos = mergeQueues.keys.sorted()
        let choices = historyBrowser.choices
        context.timelineRepos = choices.repos.map { String($0.split(separator: "/").last ?? "") }
        context.timelinePlaces = choices.places
        context.logCallers = callLog.callers
        context.goals = goals.snapshot.ordered.filter { $0.status != .archived }.map { ($0.id, $0.title) }
        context.goalVersions = goals.versions.map { ($0.number, $0.note) }
        if let session = currentSession {
            context.pulls = session.trackedPRs.map(\.url)
            context.issues = issues(of: session).map(\.url)
        }
        return context
    }

    // MARK: Rows

    private func moveRow(by delta: Int) {
        if overlay == .diff {
            if diffShowsList {
                diffCursor.moveFile(by: delta, in: diffFiles)
            } else {
                diffCursor.move(by: delta, in: diffFiles)
            }
            return
        }
        if view == .sessions, moveAsk(by: delta) { return }
        switch view {
        case .repos: setRow(repoCursor + delta)
        case .notes: setRow(howWeWork.cursor + delta)
        case .history: setRow(historyCursor + delta)
        case .log: setRow(callLog.cursor + delta)
        case .ledger: setRow(ledger.cursor + delta)
        case .dashboard: setRow(dashboard.cursor + delta)
        case .mindmap: setRow(mindmap.cursor + delta)
        case .standup: setRow(standup.cursor + delta)
        case .telemetry: setRow(telemetry.cursor + delta)
        case .audit: setRow(audit.currentCursor + delta)
        case .trace: telemetry.moveTurn(delta)
        case .goals: setRow(goals.rowCursor + delta)
        case .recall: recallUI.move(delta)
        case .browse, .prs, .watch: setRow((itemCursor[view] ?? 0) + delta)
        case .autopilotDone: setRow(autopilotBrowser.doneCursor + delta)
        case .autopilot, .autopilotWhere, .autopilotRepo:
            performAutopilot(CommandInvocation(
                name: "autopilot.move",
                arguments: [delta < 0 ? "k" : "j"],
                count: abs(delta)
            ))
        case .sessions: setCursor(cursor + delta)
        }
    }

    /// The current list's group of each row, and the cursor: sidebar groups, repos, days.
    private var rowGroups: (keys: [String], cursor: Int) {
        switch view {
        case .sessions: (list.ordered.map { sessionGroup($0).rawValue }, cursor)
        case .repos: (worktreeRows.map(\.repo.slug), repoCursor)
        case .notes: ([], howWeWork.cursor)
        case .browse: (browse.rows.map(\.repo.slug), cursor(in: .browse))
        case .prs: (pullRows.map(\.ref.repo.slug), cursor(in: .prs))
        // Now's cards are its groups.
        case .watch: (pilotRows.map { AutopilotNow.section(of: autopilotPull($0))?.rawValue ?? "" }, cursor(in: .watch))
        case .autopilotDone:
            (autopilotDays.flatMap { day in day.entries.map { _ in day.title } }, autopilotBrowser.doneCursor)
        case .autopilot, .autopilotWhere, .autopilotRepo, .recall: ([], 0)
        // A day is a group: { and } go from day to day.
        case .history: (historyRows.map { Calendar.current.startOfDay(for: $0.at).description }, historyCursor)
        // A run of calls from one caller (a sync, a repo refresh) is a group.
        case .log: (callLog.rows.map(\.caller), callLog.cursor)
        case .ledger: (ledger.rows.map { Calendar.current.startOfDay(for: $0.updatedAt).description }, ledger.cursor)
        case .dashboard: (dashboard.board.shipped.map(\.repo), dashboard.cursor)
        case .mindmap: (mindmap.siblings.map(\.kind.rawValue), mindmap.cursor)
        case .standup, .telemetry, .trace: ([], 0)
        case .audit:
            audit.section == .actions
                ? (audit.rows.map { Calendar.current.startOfDay(for: $0.action.at).description }, audit.cursor)
                : (audit.grantRows.map(\.grant.kind.rawValue), audit.grantCursor)
        // Active, done and archived goals are groups.
        case .goals: goals.focus == .goals ? (goals.rows.map(\.status.rawValue), goals.cursor) : ([], 0)
        }
    }

    private func moveGroup(forward: Bool) {
        // A folded group beside this one opens as the key arrives at it.
        if view == .sessions, let current = currentSession,
           let folded = list.foldedNeighbour(of: current.id, forward: forward), let first = folded.sessions.first
        {
            var folds = sessionFolds
            folds.open(folded.id)
            sessionFolds = folds
            return select(sessionID: first.id)
        }
        let (keys, from) = rowGroups
        let target = forward ? RowGroups.next(keys, from: from) : RowGroups.previous(keys, from: from)
        if let target { return setRow(target) }
        // Past the last group shown, `}` goes on into a folded one at the end (Parked): it opens and the cursor lands
        // in it.
        if view == .sessions, forward, let current = currentSession,
           let at = list.sections.firstIndex(where: { $0.sessions.contains { $0.id == current.id } }),
           let folded = list.sections[(at + 1)...].first(where: \.collapsed), let first = folded.sessions.first
        {
            var folds = sessionFolds
            folds.open(folded.id)
            sessionFolds = folds
            select(sessionID: first.id)
        }
    }

    private func setRow(_ index: Int) {
        if overlay == .diff {
            if diffShowsList {
                diffCursor.moveTo(file: min(max(index, 0), max(diffFiles.count - 1, 0)), row: 0, in: diffFiles)
            } else {
                diffCursor.moveTo(row: index, in: diffFiles)
            }
            return
        }
        if view == .watch { mergeQueueShown = nil }
        if [.browse, .prs, .watch].contains(view) {
            let count = itemIDs(view).count
            guard count > 0 else { return }
            itemCursor[view] = min(max(index, 0), count - 1)
        } else if view == .history {
            historyBrowser.setCursor(index)
        } else if view == .log {
            callLog.setCursor(index)
        } else if view == .ledger {
            ledger.setCursor(index)
        } else if view == .dashboard {
            dashboard.setCursor(index)
        } else if view == .mindmap {
            mindmap.setCursor(index)
        } else if view == .standup {
            standup.setCursor(index)
        } else if view == .telemetry {
            telemetry.setCursor(index)
        } else if view == .audit {
            audit.setCursor(index)
        } else if view == .goals {
            goals.setCursor(index)
        } else if view == .autopilotDone {
            autopilotBrowser.setDoneCursor(index, count: autopilotDoneLines.count)
        } else if view == .autopilotWhere {
            autopilotBrowser.setRow(index, rows: autopilotRowCount)
        } else if view == .autopilotRepo {
            autopilotBrowser.setRepoRow(index)
        } else if view == .autopilot {
            autopilotBrowser.setCard(index)
        } else if view == .notes {
            moveNotesCursor(index)
        } else if view == .repos {
            let count = worktreeRows.count
            guard count > 0 else { return }
            repoCursor = min(max(index, 0), count - 1)
        } else {
            setCursor(index)
        }
    }

    private func setCursor(_ index: Int) {
        askFocus = nil
        let count = list.ordered.count
        guard count > 0 else { return }
        let clamped = min(max(index, 0), count - 1)
        if clamped != cursor { previousSessionID = currentSession?.id }
        cursor = clamped
        markTitleSeen()
        // The Runs card is the session's: another session has its own, with its own keys.
        updateScope()
    }

    /// What sessions on a goal are told at launch and resume (`[goals] tell_agents`), kept in the work settings every
    /// launch reads.
    /// What sessions are told from the Mindmap, by session id (`AppModel+Mindmap`).
    func setMemoryBriefs(_ briefs: [String: String]) {
        if settings.memoryBriefs != briefs { settings.memoryBriefs = briefs }
    }

    /// What sessions are told from the repo's "How we work here" notes, by repo (`AppModel+Notes`).
    func setNoteBriefs(_ briefs: [String: String]) {
        if settings.noteBriefs != briefs { settings.noteBriefs = briefs }
    }

    func applyGoalPointers() {
        let pointers = config.goals.tellAgents ? GoalPointer.bySession(goals.snapshot, files: goals.files) : [:]
        if settings.goalPointers != pointers { settings.goalPointers = pointers }
        let plugin = config.goals.tellAgents ? integration.plugin : nil
        if settings.goalPlugin != plugin { settings.goalPlugin = plugin }
        setNoteBriefs(howWeWork.briefs)
        applyGoalBriefs()
    }

    /// You went into the session under the cursor (INSERT in it): it was touched now, at most once a minute.
    private func touchCurrentSession() {
        guard view == .sessions, var session = currentSession else { return }
        let now = Date()
        guard now.timeIntervalSince(session.touched) > 60 else { return }
        session.lastTouched = now
        commit(.sessionUpserted(session))
    }

    /// `sessions.group` `sessions.sort` `sessions.rows`: the named choice, or the next one.
    private func changeSessionsView(_ command: CommandInvocation) {
        var view = sessionsView
        let argument = command.arguments.first?.lowercased()
        switch command.name {
        case "sessions.group":
            guard let grouping = argument.map({ SessionsView.Grouping.named($0) })
                ?? SessionsView.next(view.grouping) else { return flash = "group by status, repo, goal or none" }
            view.grouping = grouping
            flash = "sessions by \(grouping.title)"
        case "sessions.sort":
            guard let sort = argument.map({ SessionsView.Sort.named($0) }) ?? SessionsView.next(view.sort) else {
                return flash = "sort by status, recent, idle, created, name or size"
            }
            view.sort = sort
            flash = "sessions sorted: \(sort.title)"
        case "sessions.reverse":
            view.reverse.toggle()
            flash = view.reverse ? "sessions in reverse order" : "sessions in their order"
        default:
            guard let rows = argument.map({ SessionsView.Rows.named($0) }) ?? SessionsView.next(view.rows) else {
                return flash = "rows: quiet or dense"
            }
            view.rows = rows
            flash = "sessions: \(rows.title.lowercased()) rows"
        }
        sessionsView = view
    }

    /// The Group, Sort or View menu under the filter: opened by its button (or `:sessions.menu sort`), a choice taken
    /// by its number. Choosing closes it, except Reverse, which leaves it open to show the order turn.
    private func performSessionsMenu(_ command: CommandInvocation) {
        switch command.name {
        case "sessions.menu":
            let word = command.arguments.first?.lowercased()
            if word == "filter" {
                if railPopover == .sessionsFilter {
                    railPopover = nil
                } else {
                    glance = GlanceState()
                    railModal = nil
                    railPopover = .sessionsFilter
                }
                return
            }
            guard let control = word.flatMap({ SessionsView.Control(rawValue: $0) })
            else { return flash = "open group, sort, filter or view" }
            if railPopover == .sessionsMenu(control) {
                railPopover = nil
            } else {
                glance = GlanceState()
                railModal = nil
                railPopover = .sessionsMenu(control)
            }
        default:
            guard let number = command.arguments.first.flatMap({ Int($0) }) else { return }
            if railPopover == .sessionsFilter {
                // The Filter menu stays open: a state toggles in the filter, and the chips and the count follow.
                let states = sessionFilterStates
                guard states.indices.contains(number - 1) else { return }
                return toggleFilter(.sessions, "state", states[number - 1].value)
            }
            guard case let .sessionsMenu(control)? = railPopover,
                  let choice = control.choice(number, in: sessionsView) else { return }
            railPopover = nil
            perform(CommandInvocation(name: control.command, arguments: [choice.argument]))
        }
    }

    /// Whether a session's work is done with, and why (`CloseReadiness`).
    func closeReadiness(of session: Session) -> CloseReadiness.Ready? {
        let group = SessionGroup.of(session, pilot: sessionPilot(session))
        return CloseReadiness.check(
            session, pulls: github, pending: pendingChanges(of: session),
            followUps: ledger.entries[session.id]?.followUps, group: group
        )
    }

    /// `sessions.close.ready` (`X`): every session in the Can close band, closed after one confirmation.
    private func confirmCloseReady() {
        let ready = sessions.compactMap { session in closeReadiness(of: session).map { (session, $0) } }
        guard !ready.isEmpty else { return flash = "nothing is done with yet" }
        ask(Confirmation(
            title: "Close \(ready.count) session\(ready.count == 1 ? "" : "s") that \(ready.count == 1 ? "is" : "are") done?",
            lines: ready.prefix(8).map { "\($0.0.title): \($0.1.reason)" }
                + (ready.count > 8 ? ["and \(ready.count - 8) more"] : [])
                + ["Their worktrees stay; they move to History, where R reopens them"],
            accept: "Close"
        ) { [weak self] in
            for (session, readiness) in ready {
                self?.closeSession(session.id, outcome: readiness.outcome)
            }
        })
    }

    /// The kind of work a session shows: its own, else its PR's conventional title, else its branch's prefix.
    func kind(of session: Session) -> WorkKind? {
        SessionBadges.kind(of: session, pullTitles: session.trackedPRs.compactMap { github.pull($0)?.title })
    }

    /// `session.kind [kind]`: that kind on the session under the cursor, or the next one.
    private func changeKind(_ command: CommandInvocation) {
        guard var session = currentSession, !session.isChat else { return flash = "a chat has no kind" }
        if let word = command.arguments.first {
            guard let kind = WorkKind(rawValue: word.lowercased()) else {
                return flash = "a kind is feat, fix, refactor, docs, chore or plan"
            }
            session.kind = kind
        } else {
            session.kind = SessionBadges.next(after: kind(of: session))
        }
        commit(.sessionUpserted(session))
        flash = "\(session.title): \(session.kind?.rawValue ?? "")"
    }

    func select(sessionID: String) {
        // A session in a folded group opens it: what was asked for is shown.
        if list.index(of: sessionID) == nil,
           let section = list.sections.first(where: { $0.collapsed && $0.sessions.contains { $0.id == sessionID } })
        {
            var folds = sessionFolds
            folds.open(section.id)
            sessionFolds = folds
        }
        if let index = list.index(of: sessionID) { setCursor(index) }
    }

    /// Folds or opens a sidebar group (`sessions.fold`, a click on its header). The session under the cursor keeps its
    /// group open, so folding the cursor's own group first moves the cursor to the nearest row outside it.
    func toggleFold(_ sectionID: String) {
        guard let section = list.sections.first(where: { $0.id == sectionID }), section.foldable else { return }
        var folds = sessionFolds
        folds.toggle(sectionID)
        if folds.isFolded(sectionID), let current = currentSession,
           section.sessions.contains(where: { $0.id == current.id })
        {
            let inside = Set(section.sessions.map(\.id))
            let ordered = list.ordered
            let after = ordered.indices.first { $0 > cursor && !inside.contains(ordered[$0].id) }
            let before = ordered.indices.last { $0 < cursor && !inside.contains(ordered[$0].id) }
            guard let target = after ?? before else { return flash = "nothing else to move to" }
            setCursor(target)
        }
        sessionFolds = folds
    }

    /// `za`: fold or open the group the cursor's session is in.
    private func foldCurrentGroup() {
        guard view == .sessions else { return }
        // Nothing under the cursor (every group is folded): `za` opens the first one.
        guard let current = currentSession else {
            guard let first = list.sections.first(where: \.collapsed) else { return }
            var folds = sessionFolds
            folds.open(first.id)
            sessionFolds = folds
            return
        }
        guard let section = list.sections.first(where: { $0.sessions.contains { $0.id == current.id } }) else { return }
        guard section.foldable else { return flash = "no groups to fold" }
        toggleFold(section.id)
    }

    /// The summary's keys: j/k over what waits on you, ↩ goes to that session, ⎋ closes.
    private func answerAwaySummary(_ stroke: KeyStroke) {
        switch stroke {
        case KeyStroke("j"), KeyStroke("Down"): awaySummary?.move(by: 1)
        case KeyStroke("k"), KeyStroke("Up"): awaySummary?.move(by: -1)
        case KeyStroke("CR"):
            if let id = awaySummary?.selected?.id { openAwaySession(id) } else { awaySummary = nil }
        case .escape, KeyStroke("q"): awaySummary = nil
        default: break
        }
    }

    /// Closes the summary on a session that waits on you.
    func openAwaySession(_ id: String) {
        awaySummary = nil
        view = .sessions
        select(sessionID: id)
    }

    private func goBack() {
        guard let previous = previousSessionID else { return }
        select(sessionID: previous)
    }

    /// `:go ka`: the session with that id, wherever it is in the list; a folded group opens for it.
    private func goToSession(_ typed: String) {
        guard !typed.isEmpty else { return flash = "go to which session? give its id, as in :go ka" }
        guard let session = SessionIDs.session(named: typed, in: sessions) else {
            return flash = "no session has the id \(typed.lowercased())"
        }
        view = .sessions
        select(sessionID: session.id)
    }

    private func jumpToPin(_ number: Int) {
        let pins = list.pins
        guard pins.indices.contains(number - 1) else {
            flash = "no pinned session \(number)"
            return
        }
        view = .sessions
        select(sessionID: pins[number - 1].id)
    }

    private func togglePin() {
        guard let session = currentSession else { return }
        if !session.pinned, list.pins.count >= SessionGroup.maxPins {
            flash = "already \(SessionGroup.maxPins) pins; unpin one first"
            return
        }
        updateCurrent { $0.pinned.toggle() }
    }

    /// Edits the current session and keeps the cursor on it, even when the edit moves it to another group.
    private func updateCurrent(_ edit: (inout Session) -> Void) {
        guard var session = currentSession else { return }
        edit(&session)
        commit(.sessionUpserted(session))
        select(sessionID: session.id)
    }

    // MARK: Setup and trust

    /// What heed would set each repo's new worktrees up with, by record id: repos without `setup` in config, where it
    /// found something. Detected after each repo scan (local repos) and when work starts.
    private(set) var setupProposals: [String: SetupProposal] = [:]

    // Toolchain (`AppModel+Toolchain`): extensions hold no state, so it is declared here.
    /// The getting-ready cards, by the pane that waits behind each.
    var toolchainRuns: [String: ToolchainRun] = [:]
    /// The plan each card's agent starts from, with the prompt it was given.
    @ObservationIgnored var toolchainStart: [String: StartWorkPlan] = [:]
    /// The steps of each card, running: Start now and the cap stop them.
    @ObservationIgnored var toolchainTasks: [String: Task<Void, Never>] = [:]
    /// The clone and worktree steps of sessions that began before their repos were cloned, by the pane that waits
    /// (`AppModel+Bootstrap`), and the newest change each has told, so a late one is not taken for a new.
    @ObservationIgnored var bootstrapJobs: [String: BootstrapJob] = [:]
    @ObservationIgnored var bootstrapSequence: [String: Int] = [:]
    @ObservationIgnored var bootstrapFinishing: Set<String> = []
    /// Watches for the network to return after an offline failure (`NWPathMonitor`).
    @ObservationIgnored var toolchainMonitor: NWPathMonitor?
    /// What heed kept of each repo's toolchain, by main checkout path; loaded on first use.
    @ObservationIgnored var toolchainStoreLoaded: ToolchainStore?
    /// First-run work started from Add repo, by main checkout path: a session started meanwhile waits for it.
    @ObservationIgnored var toolchainAddTasks: [String: Task<Void, Never>] = [:]
    /// The repo whose Toolchain page Browse's Worktrees tab shows instead of its list.
    var toolchainPageRepo: Repo?
    /// What the page shows, by repo slug.
    var toolchainPages: [String: ToolchainPageState] = [:]

    /// Looks at each repo's main checkout for what to propose, for repos whose setup is not configured.
    private func detectSetup(_ records: [RepoRecord]) async {
        let unset = records.filter { settings.setup.commands(for: $0.repo) == nil }
        var found: [String: SetupProposal] = [:]
        await Bounded.forEach(unset) { record in
            await (record.id, SetupDetection.detect(at: record.path, on: record.location))
        } each: { _, answer in
            if !answer.1.isEmpty { found[answer.0] = answer.1 }
        }
        for record in unset {
            setupProposals[record.id] = found[record.id]
        }
    }

    /// The proposal waiting for a repo: detected, and its setup still unset in config.
    func setupProposal(for record: RepoRecord) -> SetupProposal? {
        guard settings.setup.commands(for: record.repo) == nil,
              SetupRules.proposalApplies(installPerWorktree: settings.installPerWorktree)
        else { return nil }
        return setupProposals[record.id]
    }

    /// A proposal set from outside the detection: the fake world's, for screenshots.
    func propose(_ proposal: SetupProposal, for record: RepoRecord) { setupProposals[record.id] = proposal }

    /// The proposal for a repo wherever it is cloned (Settings speaks of repos, not clones).
    func setupProposal(for repo: Repo) -> SetupProposal? {
        repos.filter { $0.repo == repo }.lazy.compactMap { self.setupProposal(for: $0) }.first
    }

    /// After a start: a repo whose setup heed could propose says so, once per launch.
    func proposeSetup(for records: [RepoRecord]) {
        Task {
            await detectSetup(records)
            guard let record = records.first(where: { setupProposal(for: $0) != nil && !setupHinted.contains($0.id) }),
                  let proposal = setupProposal(for: record)
            else { return }
            setupHinted.insert(record.id)
            flash = "\(record.repo.name) could set up new worktrees with \(proposal.commands.joined(separator: " && ")): "
                + ":setup.review to approve"
        }
    }

    private var setupHinted: Set<String> = []

    /// The repo a setup command acts on: the Repos row's, else the current session's first.
    private var setupTarget: RepoRecord? {
        if view == .repos, worktreeRows.indices.contains(repoCursor) {
            let worktree = worktreeRows[repoCursor]
            return repos.first { $0.repo == worktree.repo && $0.location == worktree.location }
        }
        guard let session = currentSession, let repo = session.repos.first else { return nil }
        return repos.first { $0.repo == repo && $0.location == session.location }
    }

    /// `setup.review` (`S` in Repos): what heed would run in the repo's new worktrees, to approve, edit, or never run.
    private func reviewSetup() {
        guard let record = setupTarget else { return flash = "no repo here" }
        if let commands = settings.setup.commands(for: record.repo) {
            return flash = commands.isEmpty
                ? "\(record.repo.name): no setup (Settings › Orgs & repos, or :setup.edit, to change)"
                : "\(record.repo.name) sets up with \(commands.joined(separator: " && ")) (:setup.edit to change)"
        }
        Task {
            if setupProposals[record.id] == nil { await detectSetup([record]) }
            guard let proposal = setupProposal(for: record) else {
                return flash = "nothing to propose for \(record.repo.name): :setup.edit sets commands by hand"
            }
            ask(Confirmation(
                title: "Set up new worktrees of \(record.repo.slug)?",
                lines: proposal.lines + [
                    "Runs in each new worktree's pane before the agent starts; a failure stops there",
                    "Saved as setup in config.toml ([repos.\"\(record.repo.slug)\"])",
                ],
                accept: "Approve", cancel: "Not now", destructive: false,
                action: { [weak self] in self?.approveSetup(record) },
                alternatives: [
                    .init(label: "Edit", key: "e") { [weak self] in self?.editSetup(record) },
                    .init(label: "Never", key: "x") { [weak self] in self?.neverSetup(record) },
                ]
            ))
        }
    }

    /// `setup.approve`: the detected commands become the repo's `setup`.
    private func approveSetup(_ record: RepoRecord? = nil) {
        guard let record = record ?? setupTarget else { return flash = "no repo here" }
        guard let proposal = setupProposals[record.id] else {
            return flash = "nothing detected for \(record.repo.name) (:setup.review looks again)"
        }
        setConfig(["repos", record.repo.slug, "setup"], .array(proposal.commands.map { .string($0) }))
        flash = "\(record.repo.name): new worktrees run \(proposal.commands.joined(separator: " && "))"
    }

    /// `setup.never`: `setup = []`, so heed stops proposing.
    private func neverSetup(_ record: RepoRecord? = nil) {
        guard let record = record ?? setupTarget else { return flash = "no repo here" }
        setConfig(["repos", record.repo.slug, "setup"], .array([]))
        flash = "\(record.repo.name): no setup, and no more proposals"
    }

    /// `setup.edit`: Settings › Orgs & repos on the repo, on the tab its setup list is on.
    private func editSetup(_ record: RepoRecord? = nil) {
        guard let record = record ?? setupTarget else { return flash = "no repo here" }
        settingsScope = .repo(record.repo)
        orgRepoTab = Overrides.tab(of: "setup")
        settingsPage = .orgsAndRepos
        showSettings()
    }

    /// The org or repo Settings › Orgs & repos shows next.
    var settingsScope: OverrideScope?

    /// The tab Settings › Orgs & repos shows, the same whichever org or repo is selected. A UI preference kept between
    /// launches in UserDefaults; shots neither read nor write it, fixtures do not write it.
    var orgRepoTab: OverrideTab = ShotMode.active
        ? .general
        : UserDefaults.standard.string(forKey: "orgRepoTab").flatMap(OverrideTab.init(rawValue:)) ?? .general
    {
        didSet { if !isFixture { UserDefaults.standard.set(orgRepoTab.rawValue, forKey: "orgRepoTab") } }
    }

    /// The tab Settings › Autopilot shows, kept between launches like `orgRepoTab`.
    var pilotTab: SettingsTab = ShotMode.active
        ? .green
        : UserDefaults.standard.string(forKey: "pilotTab").flatMap(SettingsTab.init(rawValue:))
        .flatMap { SettingsPage.pilot.tabs.contains($0) ? $0 : nil } ?? .green
    {
        didSet { if !isFixture { UserDefaults.standard.set(pilotTab.rawValue, forKey: "pilotTab") } }
    }

    /// The tab Settings › Agents shows for every agent (Sessions, Model calls), kept between launches.
    var agentTab: SettingsTab = ShotMode.active
        ? .sessions
        : UserDefaults.standard.string(forKey: "agentTab").flatMap(SettingsTab.init(rawValue:))
        .flatMap { SettingsPage.agents.tabs.contains($0) ? $0 : nil } ?? .sessions
    {
        didSet { if !isFixture { UserDefaults.standard.set(agentTab.rawValue, forKey: "agentTab") } }
    }

    /// The agent Settings › Agents shows next (`:settings.open agents codex`); nil: Every agent, `""` too.
    var settingsAgent: String?

    /// The Settings sidebar's folded groups and pages, kept between launches; shots neither read nor write it.
    var settingsFolded: Set<SettingsNode> = ShotMode.active
        ? []
        : Set((UserDefaults.standard.stringArray(forKey: "settingsFolded") ?? []).compactMap(SettingsNode.init))
    {
        didSet {
            if !isFixture { UserDefaults.standard.set(
                settingsFolded.map(\.description).sorted(),
                forKey: "settingsFolded"
            ) }
        }
    }

    /// Settings' two switches at the foot of the tree (Show advanced, Only modified), kept between launches like the
    /// fold state; shots neither read nor write them.
    var settingsFilter: SettingsFilter = ShotMode.active
        ? SettingsFilter()
        : SettingsFilter(
            showAdvanced: UserDefaults.standard.bool(forKey: "settingsShowAdvanced"),
            onlyModified: UserDefaults.standard.bool(forKey: "settingsOnlyModified")
        )
    {
        didSet {
            guard !isFixture else { return }
            UserDefaults.standard.set(settingsFilter.showAdvanced, forKey: "settingsShowAdvanced")
            UserDefaults.standard.set(settingsFilter.onlyModified, forKey: "settingsOnlyModified")
        }
    }

    /// The settings decided on in Configure… (Keep default included), which are no longer gaps; kept with heed's UI
    /// state, never in config.toml. Shots neither read nor write it.
    var settingsChosen: ChosenSettings = ShotMode.active ? ChosenSettings() : ChosenSettings.load() {
        didSet { if !isFixture { settingsChosen.save() } }
    }

    /// Configure… while it is open over Settings: what it will write, nothing written yet.
    var configure: ConfigureDraft?

    /// Reset all, under Only modified: removes every key the page's changed rows have, as each row's ↺ would.
    func unsetConfig(all paths: [[String]]) {
        for path in paths {
            unsetConfig(path)
        }
    }

    /// `:settings.open <page> [tab]`, `:settings.open agents <agent> [tab]`: false (and a flash) for a tab or agent
    /// the page does not have.
    func openSettingsPage(_ page: SettingsPage, rest: [String]) -> Bool {
        var rest = rest
        switch page {
        case .orgsAndRepos:
            if let name = rest.first {
                guard let tab = OverrideTab.named(name) else {
                    flash = "no Orgs & repos tab \(name) (\(OverrideTab.allCases.map(\.rawValue).joined(separator: ", ")))"
                    return false
                }
                orgRepoTab = tab
            }
        case .agents:
            if let name = rest.first, SettingsTab.named(name, on: .agents) == nil {
                guard settings.agent(name) != nil || name == "every" else {
                    flash = "no agent \(name) (\(settings.agents.map(\.name).joined(separator: ", ")))"
                    return false
                }
                settingsAgent = name == "every" ? "" : name
                rest.removeFirst()
            }
            fallthrough
        case .pilot:
            if let name = rest.first {
                guard let tab = SettingsTab.named(name, on: page) else {
                    let names = page.tabs.map(\.commandName).joined(separator: ", ")
                    flash = "no \(page.title) tab \(name) (\(names))"
                    return false
                }
                if page == .pilot { pilotTab = tab } else { agentTab = tab }
            }
        default:
            break
        }
        settingsPage = page
        return true
    }

    // MARK: Confirmation

    /// A destructive action waiting for y (or ↩) / n (or ⎋, q).
    struct Confirmation {
        var title: String
        /// What will happen, one line each.
        var lines: [String]
        /// What will be left alone, and why.
        var kept: [String] = []
        var accept: String
        var cancel = "Cancel"
        /// Red accept button for removals; neutral for the rest.
        var destructive = true
        var action: @MainActor () -> Void
        /// A third answer, between cancel and accept: its label, its key, and what it does.
        /// Other answers besides accept and cancel, each with its own key; `destructive` ones are drawn red.
        var alternatives: [Alternative] = []

        struct Alternative {
            var label: String
            var key: String
            var destructive = false
            var action: @MainActor () -> Void
        }

        /// What cancelling does besides closing the dialog.
        var onCancel: (@MainActor () -> Void)?
    }

    /// Asks; a question still open is replaced, and counts as cancelled (its `onCancel` runs), so whatever waited on
    /// its answer (a start waiting on trust) is not left waiting.
    func ask(_ confirmation: Confirmation) {
        if mode == .insert {
            engine.enter(.normal)
            modeChanged(from: .insert)
        }
        let replaced = self.confirmation
        self.confirmation = confirmation
        replaced?.onCancel?()
    }

    private func answerConfirmation(_ stroke: KeyStroke) {
        switch stroke {
        case KeyStroke("y"), KeyStroke("CR"):
            let action = confirmation?.action
            confirmation = nil
            action?()
        case KeyStroke("n"), KeyStroke("q"), .escape:
            let cancel = confirmation?.onCancel
            confirmation = nil
            flash = "cancelled"
            cancel?()
        default:
            if let alternative = confirmation?.alternatives.first(where: { stroke == KeyStroke($0.key) }) {
                confirmation = nil
                alternative.action()
            }
        }
    }

    func acceptConfirmation() { answerConfirmation(KeyStroke("y")) }
    func chooseAlternative(_ key: String) {
        answerConfirmation(KeyStroke(key))
    }

    func cancelConfirmation() { answerConfirmation(.escape) }

    /// `agents.stop`: with zmx, agents outlive heed; this ends every one of them (and every shell in a pane).
    private func confirmStopAgents() {
        guard TerminalSurfaces.shared.persist == .zmx else {
            return flash = "agents stop when heed quits ([sessions] persist = \"none\")"
        }
        let running = sessions.count { [.working, .blocked, .asking].contains($0.state.state) }
        ask(Confirmation(
            title: "Stop every agent?",
            lines: [
                running > 0 ? "\(running) agent\(running == 1 ? " is" : "s are") working and will stop" :
                    "Agents and shells in every pane stop",
                "Sessions stay; their panes reopen as shells, and resume works as after a restart",
            ],
            accept: "Stop all"
        ) { [weak self] in
            Task { @MainActor in
                let count = await TerminalSurfaces.shared.stopAll()
                self?.flash = "stopped \(count) terminal\(count == 1 ? "" : "s")"
            }
        })
    }

    /// Set once a quit was confirmed, so the second terminate goes through.
    private(set) var quitConfirmed = false

    /// ⌘Q or Quit in the menu bar with agents running: Heed comes forward and asks. True when it asked (the quit
    /// waits for the answer), false when nothing runs and quitting can go ahead.
    func confirmQuitIfAgentsRun() -> Bool {
        // With zmx, quitting leaves the session agents running: heed reattaches to them on its next launch. Browse's
        // runs are ACP processes of this app, so they stop either way.
        let running = TerminalSurfaces.shared.persist == .zmx ? [] : sessions.filter {
            [.working, .blocked, .asking].contains($0.state.state)
        }
        let browseLines = BrowseQuitNotice.lines(for: browse.runs.runs)
        guard !running.isEmpty || !browseLines.isEmpty, confirmation == nil else { return confirmation != nil }
        activateHeed()
        var lines: [String] = []
        if !running.isEmpty {
            lines += ["\(running.count) agent\(running.count == 1 ? " is" : "s are") running and will stop"]
                + running.prefix(5).map { "\($0.title) · \($0.state.state.rawValue)" }
                + (running.count > 5 ? ["and \(running.count - 5) more"] : [])
                + ["Sessions stay and can resume on the next launch"]
        }
        lines += browseLines
        ask(Confirmation(title: "Quit Heed?", lines: lines, accept: "Quit") { [weak self] in
            self?.quitConfirmed = true
            NSApp.terminate(nil)
        })
        return true
    }

    /// On the way out: Browse's agents are closed, so no ACP process outlives the app. Their worktrees stay for the
    /// next launch's sweep, which keeps any that hold work.
    func closeBrowseAgents() async {
        // And no clone is left running, nor half of one on disk.
        await cancelAllBootstraps()
        let runs = browse.runs
        let clients = runs.clients
        for (id, client) in clients {
            if let session = runs.sessionIDs[id] { await client.cancel(sessionID: session) }
            await client.close()
        }
    }

    private func confirmClose() {
        guard let session = currentSession else { return }
        let running = [.working, .blocked, .asking].contains(session.state.state)
        ask(Confirmation(
            title: "Close \(session.title)?",
            lines: [
                running ? "\(session.agent) is \(session.state.state.rawValue): it stops with the panes" :
                    "Its panes close",
                session.isChat ? "Its folder stays; the chat moves to History, where R reopens it"
                    : "The worktree stays; the session moves to History, where R reopens it",
            ],
            accept: "Close"
        ) { [weak self] in self?.closeCurrent() })
    }

    /// `dd` in Sessions: the session and its worktrees. Worktrees with unsaved work are kept (and said so).
    private func confirmDelete() {
        guard let session = currentSession else { return }
        confirmDelete(of: session, leavingVisual: false)
    }

    func confirmDelete(of session: Session, leavingVisual: Bool) {
        let (removals, kept, lines) = deletion(of: session)
        ask(Confirmation(
            title: "Delete \(session.title)?",
            lines: ["The agent and its panes stop; the session moves to History"] + lines,
            kept: kept,
            accept: "Delete"
        ) { [weak self] in
            self?.deleteSession(session.id, removals: removals, kept: kept)
            if leavingVisual { self?.leaveVisual() }
        })
    }

    /// What deleting a session removes: its worktrees, minus those with work not saved anywhere else. A scratch chat's
    /// folder goes with it (`deleteSession`); a folder you picked never does.
    func deletion(of session: Session) -> ([SweepPlan.Removal], [String], [String]) {
        if let chat = session.chat {
            let scratch = chat.kind == .scratch && session.location.isLocal && Chats.isScratch(chat.path)
            return ([], [], [scratch ? "remove its scratch folder \(Paths.tilde(chat.path))"
                    : "\(Paths.tilde(chat.path)) stays: heed never removes a folder you picked"])
        }
        // A worktree another session works in (a handover's new session) is not this session's to remove.
        let shared = worktrees.filter { worktree in
            !worktree.isMain && session.owns(worktree)
                && sessions.contains { $0.id != session.id && $0.owns(worktree) && !$0.isChat }
        }
        let mine = worktrees.filter { !$0.isMain && session.owns($0) && !shared.contains($0) }
        var (removals, kept) = planRemoval(mine, sessionsFollow: false)
        kept += shared.map { "\($0.repo.name)/\($0.branch ?? $0.path): another session works in it" }
        let lines = removals.map { removal in
            "remove \(removal.worktree.repo.name)/\(removal.worktree.branch ?? "")"
                + (removal.deleteBranch ? " and its local branch" : "") + Self.saving(removal)
        } + (mine.isEmpty && !session.isChat ? ["No worktree to remove"] : [])
        return (removals, kept, lines)
    }

    func deleteSession(_ id: String, removals: [SweepPlan.Removal], kept: [String]) {
        if !isFixture { removeSessionFiles(id) }
        railDismissals.forget(session: id)
        if let session = sessions.first(where: { $0.id == id }), let chat = session.chat, chat.kind == .scratch,
           session.location.isLocal, !isFixture
        {
            let removal = SweepPlan.ChatRemoval(id: id, title: session.title, path: chat.path, closedDays: 0)
            closeSession(id)
            let domain = currentDomain
            Task {
                let (changes, failures) = await Task.detached { Sweep.removeChatFolders([removal], domain: domain) }
                    .value
                commit(changes)
                if let failure = failures.first { flash = "could not remove the scratch folder: \(failure)" }
            }
            return
        }
        closeSession(id)
        if !removals.isEmpty { removeWorktrees(removals, kept: kept) }
    }

    private func confirmSweep() {
        guard config.cleanup.enabled else {
            flash = "automatic cleanup is off ([cleanup] enabled, or Settings); dd on the Worktrees tab removes worktrees by hand"
            return
        }
        let plan = sweepPlan
        guard !plan.isEmpty else {
            flash = plan.summary
            return
        }
        ask(Confirmation(
            title: "Clean up worktrees?",
            lines: plan.removals.map {
                "remove \($0.worktree.repo.name)/\($0.worktree.branch ?? "") (\($0.idleText))"
            } + plan.chatRemovals.map { "remove chat scratch folder \($0.name) (closed \($0.closedDays)d)" }
                + plan.expired.map {
                    "drop \($0.repo.name) \($0.name) (saved \(Int(Clock.now.timeIntervalSince($0.archivedAt) / 86400))d ago)"
                },
            kept: plan.skips.map { "\($0.worktree.repo.name)/\($0.worktree.branch ?? ""): \($0.reason)" },
            accept: "Clean up"
        ) { [weak self] in Task { await self?.runSweep(explicit: true) } })
    }

    /// Shell panes close at once; an agent pane asks, since its agent stops with it.
    private func confirmClosePane() {
        guard let tab = currentTab, let pane = tab.tree.panes.first(where: { $0.id == tab.focused }) else { return }
        // The plan closes as `pane.plan` does: it is remembered as your choice.
        if pane.role == .plan { return togglePlan() }
        guard pane.role == .agent else {
            closePane()
            return
        }
        ask(Confirmation(
            title: "Close the \(pane.title) pane?",
            lines: ["The agent in it stops; the session and its worktree stay"],
            accept: "Close"
        ) { [weak self] in self?.closePane() })
    }

    private func closeCurrent() {
        guard let session = currentSession else { return }
        closeSession(session.id)
    }

    /// The promoted chat to History as promoted, naming the session it became; its files copied first when asked.
    func finishPromotion(_ promotion: Promotion, into plan: StartWorkPlan) {
        let worktree = worktrees.first { $0.branch == plan.name && plan.repos.first?.repo == $0.repo }?.path
        if promotion.copyFiles, promotion.canCopy, let worktree, plan.location.isLocal {
            let from = promotion.folder.path
            let files = promotion.files
            Task.detached { Promote.copy(files, from: from, to: worktree) }
        }
        closeSession(promotion.chatID, outcome: .promoted, note: "promoted → \(plan.name)")
        flash = "promoted “\(promotion.chatTitle)” to \(plan.name)"
    }

    /// A session to History, its panes closed; its worktree stays.
    func closeSession(_ id: String, outcome: Outcome? = nil, note: String? = nil) {
        guard var session = sessions.first(where: { $0.id == id }) else { return }
        let minutes = Int(Date().timeIntervalSince(session.createdAt) / 60)
        if let note { session.record(note) }
        session.record("ended after \(minutes / 60)h \(minutes % 60)m")
        // The panes are read before the close drops the layout.
        let panes = layouts[id]?.tabs.flatMap(\.tree.panes) ?? []
        // A clone still going stops with the session, and what it made goes (`AppModel+Bootstrap`).
        stopBootstrap(of: id)
        closeTaskRuns(of: id)
        setSubagents(nil, of: id)
        let closing = outcome ?? HistoryEntry.outcome(closing: session)
        planSessionClosed(id, outcome: closing.rawValue)
        commit(.sessionClosed(HistoryEntry(session: session, closedAt: Date(), outcome: closing)))
        for pane in panes {
            TerminalSurfaces.shared.close(paneID: pane.id)
        }
        cursor = min(cursor, max(list.ordered.count - 1, 0))
        flash = "closed; \(session.isChat ? "folder" : "worktree") kept · in history (gh)"
    }

    /// The list's cursor stays on a row after one went.
    func clampCursor() { cursor = min(cursor, max(list.ordered.count - 1, 0)) }

    private func jump(to target: HintTarget) {
        let thenInsert = hintThenInsert
        hintThenInsert = false
        hintText = ""
        switch target {
        case let .session(id):
            select(sessionID: id)
            engine.enter(.normal)
        case let .helper(id):
            if let helper = helpers.run(id),
               let session = sessions.first(where: { $0.id == helper.sessionID || $0.trackedPRs.contains(helper.ref) })
            {
                select(sessionID: session.id)
                openHelper(id)
            }
            engine.enter(.normal)
        case let .pane(id):
            updateTab { $0.focused = id }
            engine.enter(thenInsert ? .insert : .normal)
            if thenInsert { terminalFocusRequest += 1 }
        case let .row(view, index):
            // f moves the cursor there; F also opens it.
            engine.enter(.normal)
            switch view {
            case .notes:
                moveNotesCursor(index)
                if thenInsert { perform(CommandInvocation(name: "notes.edit")) }
            case .repos:
                repoCursor = index
                if thenInsert { openSelected() }
            case .history:
                historyBrowser.setCursor(index)
            case .log:
                callLog.setCursor(index)
            case .ledger:
                ledger.setCursor(index)
            case .dashboard:
                dashboard.setCursor(index)
            case .mindmap:
                mindmap.setCursor(index)
            case .standup:
                standup.setCursor(index)
            case .telemetry:
                telemetry.setCursor(index)
                if thenInsert { perform(CommandInvocation(name: "telemetry.open")) }
            case .goals:
                goals.setCursor(index)
                if thenInsert { openGoalRow() }
            default:
                itemCursor[view] = index
                if thenInsert { openReader() }
            }
        }
    }

    // MARK: Repos view

    private func toggleRow() {
        if sessionSelectActive {
            if let id = currentSession?.id { toggleSessionPick(id, cursorBefore: id) }
            return
        }
        if [.browse, .prs, .watch].contains(view) {
            let ids = itemIDs(view)
            let index = itemCursor[view] ?? 0
            guard ids.indices.contains(index) else { return }
            if picked[view, default: []].contains(ids[index]) {
                picked[view]?.remove(ids[index])
            } else {
                picked[view, default: []].insert(ids[index])
            }
            return
        }
        let rows = worktreeRows
        guard view == .repos, rows.indices.contains(repoCursor) else { return }
        let id = rows[repoCursor].id
        if toggledRows.contains(id) { toggledRows.remove(id) } else { toggledRows.insert(id) }
    }

    private var actionRows: [Worktree] {
        let rows = worktreeRows
        let selected = selectedRows
        if let clicked = commandTarget?.row(in: AppView.repos.rawValue), !selected.contains(clicked) {
            return rows.filter { $0.id == clicked }
        }
        if !selected.isEmpty { return rows.filter { selected.contains($0.id) } }
        return rows.indices.contains(repoCursor) ? [rows[repoCursor]] : []
    }

    private func copySelectedPaths() {
        if case let .say(text) = VisualSelectGuard
            .decide(command: "select.copy", view: view.rawValue) { return say(text) }
        let paths = actionRows.map(\.path)
        guard !paths.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string)
        flash = "copied \(paths.count) path\(paths.count == 1 ? "" : "s")"
        engine.enter(.normal)
        modeChanged(from: .visual)
    }

    /// `↩` in Repos (`o` in VISUAL): a worktree with a session jumps to it; ones without are imported as sessions,
    /// resuming the agent session kept there when there is one. Asks first, showing what each will resume.
    private func openSelected() {
        switch VisualSelectGuard.decide(command: "select.open", view: view.rawValue) {
        case .run: break
        case .openOnGitHub:
            if mode == .visual {
                engine.enter(.normal)
                modeChanged(from: .visual)
            }
            return perform(CommandInvocation(name: "open.browser"))
        case let .say(text): return say(text)
        }
        let rows = actionRows
        if mode == .visual {
            engine.enter(.normal)
            modeChanged(from: .visual)
        }
        openOrImport(rows)
    }

    // MARK: Import picker

    private func answerAgentImport(_ stroke: KeyStroke) {
        guard var picker = agentImport else { return }
        if let text = pasted(stroke) {
            picker.paste(text)
            agentImport = picker
            return
        }
        switch picker.handle(stroke) {
        case .handled: agentImport = picker
        case .cancel: agentImport = nil
        case let .picked(agentSession):
            agentImport = nil
            importAgentSession(agentSession)
        }
    }

    // MARK: Import a path

    /// `P` in Sessions: a path typed with directory completion, previewed as it changes, imported with ↩.
    struct PathImport {
        /// What is typed, with its cursor.
        var input: EditableText
        var query: String {
            get { input.text }
            set { input.set(newValue) }
        }

        /// Directories completing the query; the cursor picks one for ⇥.
        var candidates: [String] = []
        var cursor = 0
        /// What is at the query: "globex/curb · fix/x", or why nothing can be imported there.
        var preview: String?
        var importable = false
    }

    /// The dialog's lookups and folder completions: a newer keystroke cancels the older.
    @ObservationIgnored var addRepoFieldTask: Task<Void, Never>?
    /// What `gh repo list` last answered, loaded from the caches folder on first use.
    @ObservationIgnored var repoListCache: RepoListCache?
    /// The palette is asking gh for its lists: opening it again meanwhile asks nothing more.
    @ObservationIgnored var paletteListsLoading = false
    /// A rebuild of Browse's origins is waiting its turn (`scheduleBrowseOrigins`).
    @ObservationIgnored var browseOriginsTask: Task<Void, Never>?
    /// The 500 ms wait before the thread under the cursor loads (`browseSelectionChanged`).
    @ObservationIgnored let browseThreadLoad = LatestTask()
    /// Shots only: the lists the fake world's Add or clone dialog opens on, instead of the usual fixture's.
    @ObservationIgnored var shotRepoLists: RepoListCache?
    /// Shots only: a narrower Add or clone dialog.
    var shotAddRepoWidth: CGFloat?
    private var pathPreviewTask: Task<Void, Never>?

    private func openPathImport() {
        pathImport = PathImport(input: EditableText("~/"))
        refreshPathImport()
    }

    func cancelPathImport() { pathImport = nil }

    private func answerPathImport(_ stroke: KeyStroke) {
        guard var state = pathImport else { return }
        switch stroke {
        case .escape:
            pathImport = nil
            return
        case KeyStroke("CR"):
            pathImport = nil
            importPath(state.query)
            return
        case KeyStroke("Tab"):
            // Complete to the highlighted directory, ready for the next component.
            // The list may still be on its way after fast typing; one folder listing now is cheap.
            let candidates = state.candidates.isEmpty ? PathCompletion.candidates(for: state.query) : state.candidates
            guard candidates.indices.contains(state.cursor) else { return }
            state.query = Paths.abbreviate(candidates[state.cursor]) + "/"
        case KeyStroke("n", .control), KeyStroke("j", .control), KeyStroke("Down"):
            state.cursor = min(state.cursor + 1, max(state.candidates.count - 1, 0))
            pathImport = state
            return
        case KeyStroke("p", .control), KeyStroke("k", .control), KeyStroke("Up"):
            state.cursor = max(state.cursor - 1, 0)
            pathImport = state
            return
        case KeyStroke("w", .control) where state.input.cursor == state.query.count && state.input.selection == nil,
             KeyStroke("BS", .option) where state.input.cursor == state.query.count && state.input.selection == nil:
            // At the end: up a folder, as always; elsewhere they delete the word before the cursor.
            state.query = PathCompletion.droppingLastComponent(state.query)
        default:
            let before = state.query
            guard state.input.handle(stroke) else { return }
            guard state.query != before else {
                pathImport = state
                return
            }
        }
        state.cursor = 0
        pathImport = state
        refreshPathImport()
    }

    /// Completions and the preview, off the main actor; a newer keystroke cancels an older lookup.
    private func refreshPathImport() {
        guard let query = pathImport?.query else { return }
        if ShotMode.active {
            // Screenshots never read the real disk: a made-up tree under /Users/you.
            let folders = [
                "/Users/you/code/wt/docs-toolkit",
                "/Users/you/code/wt/markgraph",
                "/Users/you/Projects/sandbox",
            ]
            updatePathImport(query) {
                let typed = query.replacingOccurrences(of: "~", with: "/Users/you")
                $0.candidates = folders.filter { $0.hasPrefix(typed) && $0 != typed.trimmingCharacters(in: ["/"]) }
                $0.preview = query.contains("toc") ? "acme/docs-toolkit · toc-ordering" : nil
                $0.importable = query.contains("toc")
            }
            return
        }
        pathPreviewTask?.cancel()
        pathPreviewTask = Task { [weak self] in
            let candidates = await Task.detached { PathCompletion.candidates(for: query) }.value
            guard !Task.isCancelled else { return }
            self?.updatePathImport(query) { $0.candidates = candidates }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let path = Paths.expand(query)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
                self?.updatePathImport(query) {
                    $0.preview = query.isEmpty ? nil : "no such folder"
                    $0.importable = false
                }
                return
            }
            let found = await Git.locate(path)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            guard let found else {
                updatePathImport(query) {
                    $0.preview = "not inside a git worktree"
                    $0.importable = false
                }
                return
            }
            let name = "\(found.record.repo.slug) · \(found.worktree.branch ?? "detached")"
                + (found.worktree.isMain ? " (main checkout)" : "")
            let hasSession = worktrees.first { $0.path == found.worktree.path }.flatMap { session(for: $0) } != nil
            updatePathImport(query) {
                $0.preview = hasSession ? "\(name): has a session, ↩ jumps to it" : name
                $0.importable = true
            }
        }
    }

    private func updatePathImport(_ query: String, _ edit: (inout PathImport) -> Void) {
        guard var state = pathImport, state.query == query else { return }
        edit(&state)
        pathImport = state
    }

    static func looksLikePath(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("/") || trimmed.hasPrefix("~")
    }

    /// Imports the worktree at `path` (any worktree of any repo): the repo is added if Heed did not know it (and kept
    /// in `[worktrees] repo_paths` when it lies outside the scanned roots), then the worktree imports like any other.
    func importPath(_ raw: String) {
        let path = Paths.expand(raw.trimmingCharacters(in: .whitespaces))
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        flash = "looking at \(Paths.abbreviate(path))…"
        Task {
            guard let (worktree, listed) = await adoptRepo(at: path) else { return }
            openOrImport([listed.first { $0.path == worktree.path } ?? worktree])
        }
    }

    /// `:repo.add <path>`: the repo at `path` joins Repos with its worktrees, and is kept in `[worktrees] repo_paths`
    /// when it lies outside the scanned roots.
    func addRepo(_ raw: String) {
        let path = Paths.expand(raw.trimmingCharacters(in: .whitespaces))
        guard !raw.trimmingCharacters(in: .whitespaces).isEmpty else {
            flash = ":repo.add <path> adds a repo outside \(settings.repoRoots.joined(separator: ", "))"
            return
        }
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        flash = "looking at \(Paths.abbreviate(path))…"
        Task {
            guard let (worktree, listed) = await adoptRepo(at: path) else { return }
            showWorktrees(of: worktree.repo)
            flash = "added \(worktree.repo.slug): \(listed.count) worktree\(listed.count == 1 ? "" : "s")"
        }
    }

    /// The repo and worktrees at `path`, made known: added to the domain (and to repo_paths if outside the roots).
    func adoptRepo(at path: String) async -> (worktree: Worktree, listed: [Worktree])? {
        guard let found = await Git.locate(path) else {
            flash = "not inside a git worktree: \(Paths.abbreviate(path))"
            return nil
        }
        if !repos.contains(where: { $0.id == found.record.id }) {
            commit(.repoUpserted(found.record))
            let roots = settings.repoRoots.map { Paths.expand($0) }
            if !roots.contains(where: { found.record.path.hasPrefix($0 + "/") }) {
                setConfig(
                    ["worktrees", "repo_paths"],
                    .array((settings.repoPaths + [Paths.abbreviate(found.record.path)]).map { .string($0) })
                )
            }
        }
        var listed = found.all
        for index in listed.indices {
            listed[index].status = try? await Git.status(at: listed[index].path)
        }
        commit(.worktreesListed(repo: found.record.repo, listed))
        return (found.worktree, listed)
    }

    private func openImportPicker() {
        let rank = Dictionary(sortedRepos.enumerated().map { ($1.id, $0) }) { first, _ in first }
        let candidates = worktrees.filter {
            session(for: $0) == nil && $0.location.isLocal && !($0.branch.map(Runs.isRunBranch) ?? false)
        }.sorted {
            if $0.isMain != $1.isMain { return !$0.isMain }
            return $0.repo.slug == $1.repo.slug ? $0.path < $1.path
                : (rank[$0.repo.slug] ?? .max, $0.repo.slug) < (rank[$1.repo.slug] ?? .max, $1.repo.slug)
        }
        // Open even when every listed worktree has a session: a typed path imports any other.
        // The path below its root, so a root's own words (code, Projects) do not match every worktree.
        let roots = settings.pathRoots
        importPicker = Typeahead(items: candidates) {
            [$0.repo.slug, $0.branch ?? "", Paths.split($0.path, roots: roots).relative]
        }
    }

    private func answerImportPicker(_ stroke: KeyStroke) {
        guard var picker = importPicker else { return }
        if let text = pasted(stroke) {
            picker.paste(text)
            importPicker = picker
            return
        }
        // A typed path imports whatever worktree is there, known or not.
        if stroke == KeyStroke("CR"), Self.looksLikePath(picker.query), picker.matches.isEmpty {
            importPicker = nil
            importPath(picker.query)
            return
        }
        switch picker.handle(stroke) {
        case .handled: importPicker = picker
        case .cancel: importPicker = nil
        case let .picked(worktree):
            importPicker = nil
            openOrImport([worktree])
        }
    }

    func pickImport(_ worktree: Worktree) {
        importPicker = nil
        openOrImport([worktree])
    }

    func cancelImportPicker() { importPicker = nil }

    private func openOrImport(_ rows: [Worktree]) {
        guard !rows.isEmpty else { return }
        // On a host: ↩ registers what a scan found. Sessions there are not supported yet.
        if rows.contains(where: { !$0.location.isLocal }) {
            if rows.contains(where: { registration(of: $0) == .discovered }) { return register(rows) }
            if let existing = session(for: rows[0]) {
                view = .sessions
                return select(sessionID: existing.id)
            }
            return importOnHost(rows)
        }
        let missing = rows.filter { session(for: $0) == nil }
        if missing.isEmpty, let session = session(for: rows[0]) {
            view = .sessions
            select(sessionID: session.id)
            return
        }
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        let defaultAgent = settings.agent(settings.defaultAgent)
        flash = "looking for agent sessions…"
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                let newest = Import.newestSessions(for: missing.map(\.path))
                return missing.map { ($0, newest[$0.path]) }
            }.value
            flash = nil
            let lines = found.map { worktree, agentSession -> String in
                let name = "\(worktree.repo.name)/\(worktree.branch ?? worktree.head)"
                guard let agentSession, settings.agent(agentSession.agent) != nil else {
                    return "\(name): starts \(defaultAgent?.name ?? "a shell") fresh"
                }
                let age = agentSession.modified.formatted(.relative(presentation: .named))
                let prompt = agentSession.prompt.map { " · “\($0.prefix(50))”" } ?? ""
                return "\(name): resumes the \(agentSession.agent) session from \(age)\(prompt)"
            }
            ask(Confirmation(
                title: found
                    .count == 1 ? "Import this worktree as a session?" : "Import \(found.count) worktrees as sessions?",
                lines: lines,
                accept: "Import",
                destructive: false
            ) { [weak self] in self?.importWorktrees(found, defaultAgent: defaultAgent) })
        }
    }

    private func importWorktrees(_ found: [(Worktree, Import.AgentSession?)], defaultAgent: AgentProfile?) {
        commitImported(found.map { worktree, agentSession in
            // A session of an agent not in your config starts your default agent fresh, never resumes under another.
            if let agentSession, let agent = settings.agent(agentSession.agent) {
                return Import.session(for: worktree, agent: agent, resume: agentSession, integration: integration)
            }
            return Import.session(for: worktree, agent: defaultAgent, resume: nil, integration: integration)
        })
        flash = "imported \(found.count) session\(found.count == 1 ? "" : "s")"
    }

    /// Commits imported sessions, one list of changes each: their agent panes start at once, the first is selected
    /// and you are typing into its agent.
    func commitImported(_ imports: [[DomainChange]]) {
        var firstID: String?
        for changes in imports {
            for case let .layoutChanged(_, layout) in changes {
                for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                    TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                }
            }
            for case let .sessionUpserted(session) in changes where firstID == nil {
                firstID = session.id
            }
            commit(changes)
        }
        view = .sessions
        if let firstID { select(sessionID: firstID) }
        if let tab = currentTab, let agent = tab.tree.panes.first(where: { $0.role == .agent }) { focusPane(agent.id) }
        enterInsert()
    }

    /// " · saves 2 unpushed commits as heed/archive/x" for a removal with work that exists nowhere else.
    private static func saving(_ removal: SweepPlan.Removal) -> String {
        removal.saving.map { " · saves \($0) as heed/archive/\(Archive.name(of: removal.worktree))" } ?? ""
    }

    /// What a removal saves, from why the sweep would not remove it (`Sweep.unsafe`).
    private static func unsaved(_ reason: String) -> String {
        switch reason {
        case "never pushed": "its commits (never pushed)"
        case "status unknown": "anything not pushed"
        default: reason
        }
    }

    /// Which of `rows` go (all but pinned sessions' worktrees; work that exists nowhere else is saved as an archive ref
    /// first) and why the rest stay.
    private func planRemoval(_ rows: [Worktree], sessionsFollow: Bool = true) -> (
        removals: [SweepPlan.Removal], kept: [String]
    ) {
        var kept: [String] = []
        var removals: [SweepPlan.Removal] = []
        for worktree in rows {
            let users = sessions.filter { $0.branch == worktree.branch && $0.repos.contains(worktree.repo) }
            if sessionsFollow, users.contains(where: \.pinned) {
                kept.append("\(worktree.repo.name)/\(worktree.branch ?? worktree.path): pinned session")
            } else {
                removals.append(SweepPlan.Removal(
                    worktree: worktree, idleDays: 0, sessions: sessionsFollow ? users.map(\.id) : [],
                    deleteBranch: config.cleanup.deleteBranch && worktree.branch != nil,
                    saving: Sweep.unsafe(worktree).map(Self.unsaved)
                ))
            }
        }
        return (removals, kept)
    }

    private func confirmRemoveSelected() {
        switch VisualSelectGuard.decide(command: "select.remove", view: view.rawValue) {
        case .run: break
        case .openOnGitHub:
            if mode == .visual {
                engine.enter(.normal)
                modeChanged(from: .visual)
            }
            return perform(CommandInvocation(name: "open.browser"))
        case let .say(text): return say(text)
        }
        let rows = actionRows
        if mode == .visual {
            engine.enter(.normal)
            modeChanged(from: .visual)
        }
        guard !rows.isEmpty else {
            flash = "nothing selected"
            return
        }
        let (removals, kept) = planRemoval(rows)
        guard !removals.isEmpty else {
            flash = "kept: \(kept.joined(separator: "; "))"
            return
        }
        let closing = Set(removals.flatMap(\.sessions)).count
        ask(Confirmation(
            title: removals.count == 1
                ? "Remove \(removals[0].worktree.repo.name)/\(removals[0].worktree.branch ?? "worktree")?"
                : "Remove \(removals.count) worktrees?",
            lines: removals.map { removal in
                "\(removal.worktree.repo.name)/\(removal.worktree.branch ?? removal.worktree.path)"
                    + (removal.deleteBranch ? " · local branch too" : "") + Self.saving(removal)
            } +
                (closing > 0 ?
                    ["\(closing) session\(closing == 1 ? "" : "s") on them move\(closing == 1 ? "s" : "") to History"] :
                    []),
            kept: kept,
            accept: "Remove"
        ) { [weak self] in self?.removeWorktrees(removals, kept: kept) })
    }

    private func removeWorktrees(_ removals: [SweepPlan.Removal], kept: [String]) {
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        for id in Set(removals.flatMap(\.sessions)) {
            for pane in layouts[id]?.tabs.flatMap(\.tree.panes) ?? [] {
                TerminalSurfaces.shared.close(paneID: pane.id)
            }
        }
        let skipped = kept
        Task {
            // The ledger's summary of the work goes first (or 30 s pass): it reads the worktree.
            await summarizingFirst(removals.map(\.worktree)) { [self] in
                let result = await Sweep.execute(
                    SweepPlan(removals: removals, skips: [], next: nil), domain: currentDomain
                )
                commit(result.changes)
                let saved = result.saved.compactMap(\.said)
                let report = Sweep.Report.make(done: "", failures: result.failures, notes: result.notes)
                for note in result.notes {
                    post(note, severity: .warn, source: "cleanup")
                }
                post(
                    "removed \(removals.count - result.failures.count)"
                        +
                        (saved
                            .isEmpty ? "" : " · \(saved[0])" + (saved.count > 1 ? " and \(saved.count - 1) more" : ""))
                        + (skipped.isEmpty ? "" : " · kept \(skipped.count): \(skipped[0])"),
                    severity: .info, source: "cleanup"
                )
                // The failures go last: the card then shows them, with Details.
                if let diagnostic = report.diagnostic { post(diagnostic, severity: .warn, source: "cleanup") }
            }
        }
    }

    private func rescan() {
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        flash = "scanning \(settings.repoRoots.joined(separator: ", "))…"
        Task {
            await refreshRepos()
            flash = "\(repos.count) repos · \(worktreeCount) worktrees"
        }
    }

    // MARK: History

    /// History in display order (newest first), filtered by `/` text and the outcome chip.
    /// Insights' History in display order (newest first): its work and its loose events, narrowed by the outcome,
    /// the filters and `/`.
    var historyRows: [HistoryFeed.Line] { historyBrowser.lines }

    /// The history entry of the History line under the cursor.
    var selectedHistory: HistoryEntry? { historyBrowser.selectedEntry }

    private func cycleOutcome(named words: [String]) {
        historyBrowser.cycleOutcome(named: words)
    }

    /// The timeline's old ways in (`:timeline`, `view.timeline`, `history.timeline` from elsewhere): History with
    /// every event unfolded.
    private func showEveryEvent() {
        view = .history
        if !historyBrowser.everyEvent { historyBrowser.toggleEvents() }
    }

    /// What the dashboard reads of the goals, as Goals has them loaded.
    var dashboardGoals: DashboardBrowser.GoalsSource {
        .init(goals: goals.snapshot.goals, evidence: goals.snapshot.evidence, qualities: goals.qualities)
    }

    private func reopenSelected() {
        // In History an event's own line reopens its session, when it is in History; on the dashboard, the session
        // of the PR under the cursor.
        let picked = view == .ledger ? ledger.selected.flatMap { entry in history.first { $0.id == entry.id } }
            : view == .dashboard ? dashboard.selected?.session.flatMap { id in history.first { $0.id == id } }
            : selectedHistory
        guard let entry = picked else {
            if [.history, .ledger, .dashboard].contains(view) {
                flash = "nothing to reopen: its session is not in History"
            }
            return
        }
        if tutor != nil {
            // The tutor: the session comes back as it would, its agent pane in its worktree, nothing resumed.
            let path = worktrees.first { $0.branch == entry.session.branch }?.path ?? "/Users/you/code"
            let pane = PaneSpec(role: .agent, title: entry.session.agent, directory: path, command: nil)
            commit([
                .historyRemoved(entry.id), .sessionUpserted(entry.session),
                .layoutChanged(session: entry.id, SessionLayout(tabs: [PaneTab(title: "agent", tree: .leaf(pane))])),
            ])
            view = .sessions
            select(sessionID: entry.id)
            return
        }
        guard !isFixture else {
            flash = "fixture: no IO"
            return
        }
        let domain = currentDomain
        let settings = settings
        let integration = integration
        let hosts = config.hosts
        flash = "reopening \(entry.session.title)…"
        Task {
            do {
                let changes = try await Reopen.execute(
                    entry,
                    domain: domain,
                    settings: settings,
                    integration: integration,
                    hosts: hosts
                )
                for case let .layoutChanged(_, layout) in changes {
                    for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                    }
                }
                commit(changes)
                view = .sessions
                select(sessionID: entry.id)
                // Work from an external contributor: a worktree made again is not set up, as when it first started.
                let held = ExternalGate.decide(recorded: entry.session.origin, entry: .reopen)
                // Its strip: what stays skipped, and Run anyway… (a session of your own work gets none).
                if held.holdsBack, let reopened = sessions.first(where: { $0.id == entry.id }) {
                    await offerHeldToolchain(for: reopened)
                }
                flash = "reopened \(entry.session.title)"
                    +
                    (held
                        .holdsBack ?
                        ": it started from work by \(held.work?.who ?? "someone"), so heed runs no setup for it" : "")
            } catch {
                flash = "reopen failed: \(error)"
            }
        }
    }

    // MARK: GitHub lists

    /// `:session.open anchors`: the first session matching every word, as the filter matches.
    private func openSession(matching words: String) {
        guard !words.isEmpty else {
            flash = ":session.open <words> goes to the first session matching them"
            return
        }
        guard let session = list.ordered.first(where: { session in
            FilterQuery.matches(words, [session.title, session.branch, session.agent] + session.repos.map(\.name))
        }) else {
            flash = "no session matches \(words)"
            return
        }
        view = .sessions
        select(sessionID: session.id)
    }

    /// `gU` (`:track <url>`): the current session tracks that PR; with no URL, the one on the clipboard.
    /// `:pr.untrack [url]`: the session stops following a PR (the one in the overlay, or the session's only one), and
    /// no rule adds it back.
    private func untrackPull(_ argument: String?) {
        guard let session = currentSession else { return flash = "no session here" }
        let pull = argument.flatMap(PullRef.init(url:)) ?? openPull
            ?? (session.trackedPRs.count == 1 ? session.trackedPRs.first : nil)
        guard let pull, session.trackedPRs.contains(pull) else {
            return flash = session.trackedPRs.isEmpty ? "this session tracks no PR"
                : "which PR? :pr.untrack <url>, or open it (go) first"
        }
        updateCurrent { session in
            session.trackedPRs.removeAll { $0 == pull }
            session.untrackedPRs.append(pull)
            session.record("stopped tracking PR \(pull.repo.name)#\(pull.number) (by you)")
        }
        flash = "stopped tracking \(pull.repo.name)#\(pull.number); :pr.track adds it back"
    }

    /// After a PR's detail arrives: the sessions tracking it also take the PRs that link to it and are yours, opened
    /// since the session started (a follow-up, a companion change in another repo).
    private func trackLinked(_ detail: PullDetail) {
        guard let references = detail.references, !references.isEmpty else { return }
        let changes = sessions.filter { $0.trackedPRs.contains(detail.ref) }.compactMap { session -> DomainChange? in
            var updated = session
            let added = PullTracking.linked(
                references, session: session, viewer: github.viewer, taken: taken(by: references, besides: session)
            ).track
                .filter { updated.track($0.ref, because: "links to \(detail.ref.repo.name)#\(detail.ref.number)") }
            return added.isEmpty ? nil : .sessionUpserted(updated)
        }
        commit(changes)
        for case let .sessionUpserted(session) in changes {
            for ref in session.trackedPRs where pullDetails[ref.description] == nil {
                fetchDetail(ref)
            }
        }
    }

    /// PRs that mention this one but are someone else's (or older than the session): shown, not tracked.
    func suggestedLinks(for ref: PullRef) -> [PullDetail.Reference] {
        guard let references = pullDetails[ref.description]?.references,
              let session = sessions.first(where: { $0.trackedPRs.contains(ref) })
        else { return [] }
        return PullTracking.linked(
            references, session: session, viewer: github.viewer, taken: taken(by: references, besides: session)
        ).suggest
    }

    /// The referenced PRs another session tracks or is on the branch of: a PR has one session.
    private func taken(by references: [PullDetail.Reference], besides session: Session) -> Set<PullRef> {
        Set(references.map(\.ref).filter {
            PullOwnership.isTaken($0, besides: session, in: sessions, pull: github.pull($0), worktrees: worktrees)
        })
    }

    private func trackPull(_ argument: String?) {
        let text = argument ?? NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let pull = PullRef(url: text) else {
            flash = argument == nil ? "copy a PR URL first, or :track <url>" : "not a PR URL: \(text)"
            return
        }
        guard currentSession != nil else {
            flash = "no session to track \(pull.repo.name)#\(pull.number)"
            return
        }
        guard currentSession?.trackedPRs.contains(pull) == false else {
            flash = "already tracking \(pull.repo.name)#\(pull.number)"
            return
        }
        updateCurrent { session in
            session.untrackedPRs.removeAll { $0 == pull }
            session.track(pull, because: "by you")
        }
        // By hand moves it here: the session that had it stops tracking it.
        if let session = currentSession {
            commit(PullOwnership.release(pull, besides: session, in: sessions, at: Clock.now))
        }
        flash = "tracking \(pull.repo.name)#\(pull.number)"
        if !isFixture { Task { await syncGitHub(parts: [.pulls]) } }
    }

    /// VISUAL `m` in Repos: pins the sessions on the selected worktrees; when all are pinned already, unpins them.
    private func pinSelected() {
        if sessionSelectActive { return pinSelectedSessions() }
        switch VisualSelectGuard.decide(command: "select.pin", view: view.rawValue) {
        case .run: break
        case .openOnGitHub:
            if mode == .visual {
                engine.enter(.normal)
                modeChanged(from: .visual)
            }
            return perform(CommandInvocation(name: "open.browser"))
        case let .say(text): return say(text)
        }
        let targets = actionRows.compactMap(session(for:))
        if mode == .visual {
            engine.enter(.normal)
            modeChanged(from: .visual)
        }
        guard !targets.isEmpty else {
            flash = "no sessions on the selected worktrees"
            return
        }
        let pin = !targets.allSatisfy(\.pinned)
        let room = SessionGroup.maxPins - list.pins.count
        let changing = targets.filter { $0.pinned != pin }
        guard !pin || changing.count <= room else {
            flash = "only \(room) pin\(room == 1 ? "" : "s") left of \(SessionGroup.maxPins)"
            return
        }
        commit(changing.map { session in
            var session = session
            session.pinned = pin
            return .sessionUpserted(session)
        })
        flash = "\(pin ? "pinned" : "unpinned") \(changing.count) session\(changing.count == 1 ? "" : "s")"
    }

    var pullRows: [PullRequest] {
        let filter = filter(for: .prs)
        return github.pulls.filter {
            FilterQuery.matches(filter, [$0.title, $0.ref.repo.slug, "#\($0.ref.number)", $0.headBranch])
        }
    }

    func itemIDs(_ view: AppView) -> [String] {
        switch view {
        case .browse: browse.rows.map(\.id)
        case .prs: pullRows.map(\.id)
        case .watch: pilotRows.map(\.id)
        default: []
        }
    }

    func cursor(in view: AppView) -> Int { itemCursor[view] ?? 0 }

    /// Picked ids in a list: toggled ones plus the VISUAL range.
    func pickedIDs(_ view: AppView) -> Set<String> {
        var result = picked[view] ?? []
        if mode == .visual, self.view == view, let anchor = visualAnchor?.index(in: view.rawValue) {
            let ids = itemIDs(view)
            let current = cursor(in: view)
            for index in min(anchor, current) ... max(anchor, current) where ids.indices.contains(index) {
                result.insert(ids[index])
            }
        }
        return result
    }

    /// What `s`, `a`, `m` act on: the picked items, else the one under the cursor.
    func actionIDs(_ view: AppView) -> [String] {
        // A right-click on a row that is not picked acts on that row alone, as Finder does.
        ActionTargets.resolve(
            ids: itemIDs(view), picked: pickedIDs(view), cursor: cursor(in: view),
            clicked: commandTarget?.row(in: view.rawValue)
        )
    }

    func clearPicks() {
        picked[view] = []
        if mode == .visual {
            engine.enter(.normal)
            modeChanged(from: .visual)
        }
    }

    /// The prompt for the picked items (Browse): each with its repo and `Closes` line, and heed's notes for the ones
    /// from an external contributor (`externals`, by id).
    private func itemsPrompt(external externals: [String: BrowseOrigin.External]) -> Prompt {
        let ids = actionIDs(view)
        switch view {
        case .browse:
            let items = browse.rows.filter { ids.contains($0.id) }
            return BrowseWorkPrompts.together(
                items, related: BrowseGrouping.suggest(items, reads: browse.reads) != nil,
                instructions: startInstructions(items.map(\.repo)), external: Set(externals.keys)
            )
        default: return ""
        }
    }

    /// Picks `ids` in a list (Browse's `a`).
    func pick(_ ids: Set<String>, in view: AppView) { picked[view] = ids }

    /// The `start_instructions` of the repos work starts from, each once.
    func startInstructions(_ repos: [Repo]) -> String {
        var seen: [String] = []
        for repo in repos {
            let text = config.pilot.resolve(repo).startInstructions
            if !text.isEmpty, !seen.contains(text) { seen.append(text) }
        }
        return seen.joined(separator: "\n")
    }

    private func startFromItems() {
        guard view == .browse else { return }
        let ids = actionIDs(.browse)
        let items = browse.rows.filter { ids.contains($0.id) }
        guard !items.isEmpty else { return }
        // Browse: one session for all the picks, in every repo they are in (the first, with most picks, is primary).
        let chosen = browseSessionRepos(ids)
        let prompt = itemsPrompt(external: [:])
        guard !prompt.isEmpty else { return }
        clearPicks()
        issueReader = nil
        // Work from an external contributor gets no setup in its session, and its prompt says why (BrowseOrigin).
        withBrowseOrigins(items) { [self] externals in
            let prompt = BrowseWorkPrompts.together(
                items, related: BrowseGrouping.suggest(items, reads: browse.reads) != nil,
                instructions: startInstructions(items.map(\.repo)), external: Set(externals.keys)
            )
            openStartWork(prompt: prompt.text, repos: chosen, external: ExternalWork(Array(externals.values)))
        }
    }

    private func addItemsToSession() {
        let picked = browse.rows.filter { actionIDs(view).contains($0.id) }
        let prompt = itemsPrompt(external: view == .browse ? browseExternals(picked) : [:])
        guard !prompt.isEmpty, let session = currentSession, let layout = layouts[session.id],
              let (_, paneID) = agentPane(in: layout)
        else {
            flash = "no session to add to"
            return
        }
        guard session.state.state != .blocked, session.state.state != .asking else {
            flash = "\(session.title) is waiting on you; answer it first"
            return
        }
        clearPicks()
        // Typed straight away as always (it queues in the agent's own prompt), unless its channel takes it.
        let title = session.title
        Task { @MainActor in
            let outcome = await self.sendToAgent(
                prompt, typed: prompt.oneLine, pane: paneID, state: .idle,
                lastTyped: nil
            )
            self.flash = outcome == .typed(fallback: nil) ? "added to \(title)" : "added to \(title) \(outcome.summary)"
        }
    }

    private var urlUnderCursor: String? {
        if let url = commandTarget?.url { return url }
        if let issue = issueReader { return issue.url }
        if let ref = openPull { return ref.url }
        let index = cursor(in: view)
        switch view {
        case .browse: return browseSelected?.url
        case .prs: return pullRows.indices.contains(index) ? pullRows[index].url : nil
        case .watch: return pilotRows.indices.contains(index) ? pilotRows[index].ref.url : nil
        case .sessions: return currentSession?.trackedPRs.first?.url
        case .dashboard: return dashboard.selected?.pull?.url
        case .history: return selectedHistory?.session.trackedPRs.last?.url
        case .audit: return audit.section == .actions ? audit.selected?.action.url : nil
        default: return nil
        }
    }

    /// `gB`: what is under the cursor. In Sessions (outside the overlay and reader) the session's links: one opens,
    /// several offer the picker, none opens its repo.
    private func openInBrowser() {
        if view == .browse { return browseOpenOnGitHub() }
        if view == .sessions, issueReader == nil, openPull == nil, commandTarget?.url == nil,
           let session = currentSession
        {
            let links = links(of: session)
            switch links.count {
            case 0: return openRepo()
            case 1: return open(links[0], browser: true)
            default: linkPicker = LinkPicker(title: "Open in the browser", links: links, open: openLinks(links))
            }
            return
        }
        guard let text = urlUnderCursor, let url = URL(string: text) else {
            flash = "nothing to open"
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: Links

    /// A session's issues: added by hand, closed by its prompt, closed by its PRs.
    func issues(of session: Session) -> [IssueRef] {
        let closedByPulls = session.trackedPRs.flatMap { ref in
            (pullDetails[ref.description]?.closes ?? []).map { IssueRef(repo: $0.repo, number: $0.number) }
        }
        return IssueLinks.issues(
            added: session.issues, prompt: session.prompt, defaultRepo: session.repos.first,
            closedByPulls: closedByPulls, hidden: session.hiddenIssues
        )
    }

    /// Everything a session links to on GitHub, in the inspector's order: open PRs, merged, closed, then issues.
    func links(of session: Session) -> [SessionLink] {
        IssueLinks.ordered(
            pulls: session.trackedPRs, state: { self.github.pull($0)?.state }, issues: issues(of: session),
            closed: { self.issueInfo[$0]?.closed ?? false }, updated: { self.github.pull($0)?.updatedAt }
        )
    }

    /// An issue as the reader shows it: from the issue sync when it has it, else from what was fetched for the link.
    func issue(for ref: IssueRef) -> Issue? {
        if let known = github.issues.first(where: { $0.repo == ref.repo && $0.number == ref.number }) { return known }
        guard let info = issueInfo[ref] else { return nil }
        return Issue(
            repo: ref.repo, number: ref.number, title: info.title, url: ref.url, body: info.body, labels: info.labels,
            author: info.author, updatedAt: info.updatedAt
        )
    }

    /// A link clicked or picked: a PR opens in the diff on its review threads, an issue the reader; `browser` (⌘-click,
    /// `gB`) opens it
    /// on GitHub instead.
    func open(_ link: SessionLink, browser: Bool = false) {
        linkPicker = nil
        if browser {
            if let url = URL(string: link.url) { NSWorkspace.shared.open(url) }
            return
        }
        switch link {
        case let .pull(ref):
            if let index = list.ordered.firstIndex(where: { $0.trackedPRs.contains(ref) }), view == .sessions {
                setCursor(index)
            }
            openDiffThreads(ref)
        case let .issue(ref):
            if let issue = issue(for: ref) {
                issueReader = issue
            } else {
                flash = "fetching \(ref.repo.name)#\(ref.number)…"
                Task {
                    await refreshIssueInfo(force: [ref])
                    if let issue = issue(for: ref) { issueReader = issue } else { open(link, browser: true) }
                }
            }
        case .repo:
            open(link, browser: true)
        }
    }

    /// Which links are still open: PRs neither merged nor closed, issues not closed (unknown counts as open).
    private func openLinks(_ links: [SessionLink]) -> Set<SessionLink> {
        Set(links.filter { link in
            switch link {
            case let .pull(ref): github.pull(ref).map { $0.state == .open } ?? true
            case let .issue(ref): !(issueInfo[ref]?.closed ?? false)
            case .repo: false
            }
        })
    }

    /// The repos under the cursor, for `gR`: a session's (all of them), a Repos row's, an item's.
    var reposUnderCursor: [Repo] {
        if let repos = commandTarget?.repos { return repos }
        if let issue = issueReader { return [issue.repo] }
        if let ref = openPull { return [ref.repo] }
        let index = cursor(in: view)
        switch view {
        case .sessions: return currentSession?.involvedRepos ?? []
        case .notes: return notesRepo.map { [$0] } ?? []
        case .repos:
            // The worktree's, else the repo Browse is on.
            if worktreeRows.indices.contains(repoCursor) { return [worktreeRows[repoCursor].repo] }
            return pickedRepo.map { [$0] } ?? []
        case .browse:
            if let item = browseSelected { return [item.repo] }
            if case let .repo(repo)? = browse.scope { return [repo] }
            return []
        case .prs: return pullRows.indices.contains(index) ? [pullRows[index].ref.repo] : []
        case .watch: return pilotRows.indices.contains(index) ? [pilotRows[index].ref.repo] : []
        case .autopilotWhere: return autopilotWhereRepo.map { [$0] } ?? []
        case .autopilotRepo: return autopilotRepoShown.map { [$0] } ?? []
        case .autopilotDone: return autopilotDoneSelected?.ref.map { [$0.repo] } ?? []
        case .autopilot: return []
        case .history:
            if case let .event(item) = historyBrowser.selected, selectedHistory == nil {
                return item.repository.map { [$0] } ?? []
            }
            return selectedHistory?.session.repos ?? []
        case .dashboard: return dashboard.selected?.pull.map { [$0.repo] } ?? []
        case .standup, .trace: return []
        case .telemetry, .audit: return []
        case .mindmap:
            return (mindmap.focused?.entry.flatMap { ledger.entries[$0] }?.repos ?? []).compactMap { slug in
                let parts = slug.split(separator: "/", maxSplits: 1)
                return parts.count == 2 ? Repo(org: String(parts[0]), name: String(parts[1])) : nil
            }
        case .ledger:
            return ledger.selected?.repos.compactMap { slug in
                let parts = slug.split(separator: "/", maxSplits: 1)
                return parts.count == 2 ? Repo(org: String(parts[0]), name: String(parts[1])) : nil
            } ?? []
        case .goals:
            guard let link = goals.selectedLink else { return [] }
            return (sessions + history.map(\.session)).first { $0.id == link.target }?.repos ?? []
        case .log, .recall: return []
        }
    }

    /// `gR`: the repo under the cursor on GitHub; a session in several repos offers the picker.
    private func openRepo() {
        let repos = reposUnderCursor.filter { $0.org != "local" }
        switch repos.count {
        case 0: flash = "no repo here"
        case 1: open(.repo(repos[0]), browser: true)
        default: linkPicker = LinkPicker(title: "Open a repo", links: repos.map(SessionLink.repo))
        }
    }

    /// `:links.pick`: the picker over the session's links (and its repos when it has none).
    private func pickLinks() {
        guard let session = currentSession else { return flash = "no session here" }
        let links = links(of: session)
        linkPicker = LinkPicker(
            title: "Open in the browser", links: links.isEmpty ? session.involvedRepos.map(SessionLink.repo) : links,
            open: openLinks(links)
        )
    }

    private func answerLinkPicker(_ stroke: KeyStroke) {
        guard var picker = linkPicker else { return }
        switch picker.handle(stroke) {
        case .handled: linkPicker = picker
        case .cancel: linkPicker = nil
        case let .open(links):
            linkPicker = nil
            for link in links {
                open(link, browser: true)
            }
        }
    }

    func cancelLinkPicker() { linkPicker = nil }

    /// `:issue.add <url>` (or the copied URL): links an issue to the session.
    private func addIssue(_ argument: String?) {
        let text = argument ?? NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let ref = IssueRef(url: text) else {
            return flash = argument == nil ? "copy an issue URL first, or :issue.add <url>" : "not an issue URL: \(text)"
        }
        guard currentSession != nil else { return flash = "no session to link \(ref.repo.name)#\(ref.number) to" }
        updateCurrent { session in
            session.hiddenIssues.removeAll { $0 == ref }
            if !session.issues.contains(ref) { session.issues.append(ref) }
        }
        flash = "linked \(ref.repo.name)#\(ref.number)"
        Task { await refreshIssueInfo(force: [ref]) }
    }

    /// `:issue.remove [url]`: takes an issue off the session (the given one, else its first).
    private func removeIssue(_ argument: String?) {
        guard let session = currentSession else { return }
        guard let ref = argument.flatMap(IssueRef.init(url:)) ?? issues(of: session).first else {
            return flash = "no issue on this session"
        }
        updateCurrent { session in
            session.issues.removeAll { $0 == ref }
            if !session.hiddenIssues.contains(ref) { session.hiddenIssues.append(ref) }
        }
        flash = "unlinked \(ref.repo.name)#\(ref.number)"
    }

    /// Fetches titles and states for the issues sessions link to: those not seen in ten minutes, and `force`.
    func refreshIssueInfo(force: [IssueRef] = []) async {
        guard !isFixture else { return }
        let now = Date()
        let wanted = Set(sessions.flatMap(issues(of:))).filter { ref in
            now.timeIntervalSince(issueInfoFetchedAt[ref] ?? .distantPast) > 600
        }.union(force)
        guard !wanted.isEmpty,
              let fetched = try? await GitHub.issueInfo(Array(wanted), caller: "issues.info") else { return }
        for ref in wanted {
            issueInfoFetchedAt[ref] = now
        }
        issueInfo.merge(fetched) { _, new in new }
    }

    private func jumpToPullSession() {
        // Browse: the session started from the item (it closes the issue, or tracks the PR), whatever its kind.
        if view == .browse, commandTarget?.pulls == nil {
            guard let item = browseSelected, let id = browse.origins.session(for: item)
            else { return say("no session started from this") }
            reader = nil
            overlay = nil
            return openBrowseOrigin(session: id)
        }
        let ref: PullRef
        if case let .pull(target) = commandTarget {
            ref = target
        } else if let open = openPull {
            ref = open
        } else {
            let index = cursor(in: .prs)
            let rows = pullRows
            guard view == .prs, rows.indices.contains(index) else { return }
            ref = rows[index].ref
        }
        reader = nil
        overlay = nil
        if let session = sessions.first(where: { $0.trackedPRs.contains(ref) }) {
            view = .sessions
            select(sessionID: session.id)
        } else {
            flash = "no session tracks \(ref)"
        }
    }

    // MARK: PR reader and review threads

    /// The PR the diff modal is on, when its source is one pull request.
    var diffPull: PullRef? {
        guard overlay == .diff, case let .pull(ref) = diffSource else { return nil }
        return ref
    }

    /// The PR the modal or the reader is about.
    var openPull: PullRef? { reader ?? diffPull }

    /// The PR under the cursor where `o` was pressed: a PRs row, or the session's first PR.
    private var pullUnderCursor: PullRef? {
        let index = cursor(in: view)
        switch view {
        case .prs: return pullRows.indices.contains(index) ? pullRows[index].ref : nil
        case .watch:
            let rows = pilotRows
            return rows.indices.contains(index) ? rows[index].ref : nil
        case .autopilotDone: return autopilotDoneSelected?.ref
        case .sessions: return currentSession?.trackedPRs.first
        // What shipped on the dashboard; the work under the cursor in History.
        case .dashboard: return dashboard.selected?.pull
        case .history: return selectedHistory?.session.trackedPRs.last
        default: return nil
        }
    }

    private func openReader() {
        // Browse's reader is the pane beside the list, which ↩ loads: "Read it" must not open GitHub.
        if view == .browse { return perform(CommandInvocation(name: "browse.open")) }
        // A goal's ask in Needs you: to the goal, its reviewers when they wait.
        if view == .sessions, commandTarget == nil, let ask = askSelected {
            if ask.reason != .goalAttach, ask.reason != .goalProposals, let goal = GoalAttention.goal(of: ask) {
                view = .goals
                goals.point(to: goal)

                // What a goal asks of you lands on its Lead page, where the question is a card.
                if ask.reason == .goalPersonaGap, goals.pane != .personas { goals.togglePersonas() }
                if ask.reason == .swarmAsk { jumpToLeadAsk() } else if ask.reason != .goalPersonaGap {
                    showGoalSub(.lead)
                }
                return
            }
            return openGoalProposals(ask.id)
        }
        if let id = commandTarget?.runID, let run = runs.first(where: { $0.id == id }) {
            open(run: run)
        } else if let ref = pullUnderCursor {
            reader = ref
            fetchDetail(ref)
        } else {
            openInBrowser()
        }
    }

    /// `go`: the PR or issue under the cursor, or in Sessions the session's PR in the diff, on its review threads;
    /// again closes it.
    private func toggleItemOverlay() {
        switch commandTarget {
        // A PR or issue named by a right-click opens, whatever is open: in Sessions the diff, elsewhere the reader.
        case let .pull(ref) where view == .sessions: return open(.pull(ref))
        case let .pull(ref):
            reader = ref
            return fetchDetail(ref)
        case let .issue(ref): return open(.issue(ref))
        default: break
        }
        if issueReader != nil || reader != nil || diffPull != nil {
            closeReaderOrOverlay()
        } else if view == .sessions {
            guard let ref = currentSession?.trackedPRs.first else { return flash = "this session tracks no PR yet" }
            openDiffThreads(ref)
        } else {
            openReader()
        }
    }

    private func closeReaderOrOverlay() {
        if issueReader != nil {
            issueReader = nil
        } else if reader != nil {
            reader = nil
        } else if overlay != nil {
            overlay = nil
        } else {
            goBack()
        }
    }

    private func startFromPull() {
        guard let ref = openPull else { return }
        let detail = pullDetails[ref.description]
        let pipeline = feedback[ref.description]
        var prompt: Prompt = "Continue PR \(name: ref.repo.name)#\(ref.number): \(detail?.title)"
        if let open = pipeline?.items.filter({ $0.status != .resolved }), !open.isEmpty {
            prompt += "\n" + open.map { "- \($0.promptLine)" }.joined(separator: "\n")
        }
        reader = nil
        overlay = nil
        // Whose pull request it is decides what heed sets up for the session (`ExternalGate.prReaderStart`): read
        // before the form opens, so its notice is there before anything starts.
        guard !(isFixture || tutor != nil) else { return openStartWork(prompt: prompt.text) }
        let known = PullTrustBook.shared.authorship(ref)
        if known == nil { flash = "reading who wrote #\(ref.number)…" }
        let context = externalGateContext
        Task {
            let subjects = await ExternalGate.resolve([.pull(ref, authorship: known)], context: context)
            let outcome = ExternalGate.decide(subjects, entry: .prReaderStart, context: context)
            var text = prompt
            if outcome.holdsBack { text += "\n\n" + BrowseOrigin.notes() }
            openStartWork(prompt: text.text, external: outcome.work, externalEntry: .prReaderStart)
        }
    }

    /// PRs whose detail is being fetched now, and those whose last fetch failed: a card says "reading it" or "no
    /// details
    /// yet" from these instead of drawing a bare header.
    private(set) var loadingDetails: Set<String> = []
    private(set) var failedDetails: Set<String> = []

    /// Fetches a PR's detail off the main actor; the merge into its pipeline happens in `commit`. Reports checks that
    /// went from failing to passing (the CI loop).
    func fetchDetail(_ ref: PullRef) {
        guard !isFixture else { return }
        let key = ref.description
        loadingDetails.insert(key)
        Task {
            defer { loadingDetails.remove(key) }
            guard let detail = try? await GitHub.pullDetail(ref, caller: "pr.detail") else {
                failedDetails.insert(key)
                return
            }
            failedDetails.remove(key)
            let wasOpen = pullDetails[ref.description].map { $0.state != "MERGED" } ?? false
            let before = feedback[ref.description]?.items.filter { $0.status != .resolved }.map(\.id) ?? []
            // The pipeline carries what the settings say before the fetch merges in, so new items arrive as the
            // PR's green mode wants (queued when auto).
            var pipeline = feedback[ref.description] ?? PullFeedback(ref: ref)
            if pipeline.settle(pilotSettings(for: ref)) || feedback[ref.description] == nil {
                commit(.feedbackChanged(pipeline))
            }
            commit(.pullDetailFetched(detail))
            jumpToFirstThread()
            // A sync replaces what heed knew of who the PR is from.
            PullTrustBook.shared.record(PullAuthorship(detail), for: ref)
            trackLinked(detail)
            let fixed = feedback[ref.description]?.items
                .filter { before.contains($0.id) && $0.status == .resolved } ?? []
            let checks = fixed.compactMap { if case let .check(name) = $0.kind { name } else { nil } }
            if !checks.isEmpty { flash = "\(checks.joined(separator: ", ")) passing now on #\(ref.number)" }
            // A merge is what leaves the queue's other PRs behind.
            if wasOpen, detail.state == "MERGED", pilot(for: ref).merge != .off,
               pilotSettings(for: ref).updateBranches
            {
                runMergeQueue(ref.repo.slug, why: "#\(ref.number) merged")
            }
            // Before delivery, so a conflict Copilot takes does not also go to the agent.
            await askCopilot([ref], byHand: false)
            await requestReviews([ref], byHand: false)
            fetchFailedLogs(ref, detail)
            if feedback[ref.description]?.autoFeed == .auto { deliver(ref, explicit: false) }
            mergeIfTurnedGreen(ref, detail)
        }
    }

    /// Jobs whose failed log was asked for already, so a log that cannot be had is not asked for on every fetch.
    private var askedLogs: Set<String> = []

    /// For each open failed-check item without a log: the job's failed steps, saved under the caches folder, so the
    /// prompt can point the agent at the actual error instead of "build failed".
    private func fetchFailedLogs(_ ref: PullRef, _ detail: PullDetail) {
        guard !isFixture, let pipeline = feedback[ref.description] else { return }
        let wanted = pipeline.items.compactMap { item -> (id: String, check: String, job: String)? in
            guard case let .check(name) = item.kind, item.status != .resolved, item.logPath == nil,
                  let job = GitHub.jobID(fromDetailsURL: detail.failingChecks.first { $0.name == name }?.url),
                  !askedLogs.contains(job)
            else { return nil }
            return (item.id, name, job)
        }
        guard !wanted.isEmpty else { return }
        askedLogs.formUnion(wanted.map(\.job))
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed/logs")
        Task {
            var saved: [String: String] = [:]
            for item in wanted {
                guard let log = try? await GitHub.failedLog(repo: ref.repo, job: item.job, caller: "pilot.failedLog"),
                      !log.isEmpty else { continue }
                let name = "\(ref.repo.org)-\(ref.repo.name)-\(ref.number)-\(item.check)"
                    .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "-")
                let file = folder.appendingPathComponent("\(name).log")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                guard (try? log.write(to: file, atomically: true, encoding: .utf8)) != nil else { continue }
                saved[item.id] = file.path
            }
            guard !saved.isEmpty, var pipeline = feedback[ref.description] else { return }
            for index in pipeline.items.indices {
                if let path = saved[pipeline.items[index].id] { pipeline.items[index].logPath = path }
            }
            commit(.feedbackChanged(pipeline))
        }
    }

    /// Details for the PRs active sessions track and watch, so auto-feed sees new feedback: the one on screen every
    /// time, the others only when the last sync says their checks or threads moved, or every fifth poll.
    private func refreshWatchedDetails() async {
        resumeExpiredPauses()
        endTimedOutRuns()
        endTimedOutReviews()
        tickSwarms()
        checkGoalQuality()
        checkGoalPersonas()
        // Held because you were working in the session: try again, now that time has passed.
        for ref in pendingDelivery {
            deliver(ref, explicit: false)
        }
        for id in pendingNotes {
            deliverNotes(id, explicit: false)
        }
        runDueMergeQueues()
        let open = [diffPull, reader].compactMap(\.self)
        let now = Date()
        let refs = Set(sessions.flatMap(\.trackedPRs)).filter { ref in
            // Unwatched PRs keep only their summary from the sync; opening one still fetches it (`open`). Merged and
            // closed ones are done: polling them would only take turns from the open ones.
            guard pilot(for: ref).watching, isOpen(ref) else { return false }
            return open.contains(ref) || syncSchedule.needsDetail(
                pull: github.pull(ref), detail: pullDetails[ref.description], now: now
            )
        }
        // Tracked PRs the sync's search did not bring, and nothing was read of: a card with no facts is not an option.
        let unknown = PullTracking.needingFirstDetail(sessions: sessions, github: github, details: pullDetails)
        // Open in the cache, and no sync has read them for ten minutes: the sync's tracked query could not answer for
        // them, and a detail read is the other way to learn they merged (watched or not).
        let asked = Set(staleAsked.filter { now.timeIntervalSince($0.value) < 300 }.keys)
        let stale = PullTracking.stale(sessions: sessions, github: github, now: now, age: 600, skip: asked)
        staleAsked = staleAsked.filter { now.timeIntervalSince($0.value) < 300 }
        for ref in Set(open).union(refs).union(unknown).union(stale.prefix(5)).prefix(10) {
            if stale.contains(ref) { staleAsked[ref] = now }
            fetchDetail(ref)
        }
    }

    // MARK: Pilot

    /// A PR as the Watch view lists it.
    struct PilotRow: Identifiable {
        let ref: PullRef
        let pull: PullRequest?
        let status: PilotStatus
        let effective: PullFeedback.Effective
        let session: Session?
        var id: String { ref.description }
        var title: String { pull?.title ?? session?.title ?? "#\(ref.number)" }
    }

    /// A PR's pilot settings: its repo's, with get it merged as its swarm says when it is a swarm's PR.
    func pilotSettings(for ref: PullRef) -> PilotSettings {
        var settings = config.pilot.resolve(ref.repo)
        guard let pull = swarmPulls[ref.description] else { return settings }
        settings.merge = pull.merge.mode(repo: settings.merge)
        // How careful, on a swarm Go started: Quick asks Copilot and trusts its review; a part that waits for you
        // is never merged by heed.
        if let care = pull.care {
            let plan = CarePlan.of(care, profile: nil)
            settings.reviewers += plan.pilotReviewers.filter { !settings.reviewers.contains($0) }
            settings.trustedReviewers += plan.trustedReviewers.filter { !settings.trustedReviewers.contains($0) }
        }
        if pull.waitsForYou { settings.merge = .off }
        return settings
    }

    /// What applies to a PR now: a choice made on it by hand, else its org or repo settings, else `[pilot]`.
    func pilot(for ref: PullRef) -> PullFeedback.Effective {
        PullFeedback.effective(feedback[ref.description], pilotSettings(for: ref))
    }

    func pilotStatus(for ref: PullRef) -> PilotStatus {
        if let known = pilotMemo?.pulls[ref] { return known }
        let status = PilotStatus.of(
            pull: github.pull(ref), pipeline: feedback[ref.description], settings: pilotSettings(for: ref),
            hasSession: trackedRefs.contains(ref), detail: pullDetails[ref.description], now: Clock.now
        )
        pilotMemo?.pulls[ref] = status
        return status
    }

    /// Every PR a session tracks, most urgent group first, then most recently updated; narrowed by `/`.
    var pilotRows: [PilotRow] {
        let rows = allPilotRows
        // The rail's Running now and Stalled (the `autopilot:` facet) narrow Now to what each holds.
        guard view == .watch, let facet = autopilotBrowser.nowFacet else { return rows }
        return rows.filter { facet.matches(autopilotPull($0)) }
    }

    /// Every PR heed follows, whichever Autopilot query is showing: what the rail counts.
    var allPilotRows: [PilotRow] {
        let order = PilotStatus.Group.allCases
        let filter = filter(for: .watch)
        let refs = Set(sessions.flatMap(\.trackedPRs))
        let sorted = refs.map { ref in
            PilotRow(
                ref: ref, pull: github.pull(ref), status: pilotStatus(for: ref), effective: pilot(for: ref),
                session: sessions.first { $0.trackedPRs.contains(ref) }
            )
        }
        .filter { row in
            filter.isEmpty || FilterQuery.matches(
                filter, [row.title, row.ref.repo.slug, "#\(row.ref.number)", row.status.group.rawValue]
            )
        }
        .sorted {
            let (left, right) = (order.firstIndex(of: $0.status.group)!, order.firstIndex(of: $1.status.group)!)
            if left != right { return left < right }
            return ($0.pull?.updatedAt ?? .distantPast) > ($1.pull?.updatedAt ?? .distantPast)
        }
        // Autopilot's Now: by card (stalled, green, merge, Copilot, not watched), merged and closed ones gone to Done.
        let byRef = Dictionary(sorted.map { ($0.ref, $0) }) { first, _ in first }
        return AutopilotNow.ordered(sorted.map(autopilotPull)).compactMap { byRef[$0.ref] }
    }

    /// A PR as Now sorts it.
    func autopilotPull(_ row: PilotRow) -> AutopilotPull {
        let asked = feedback[row.ref.description]?.items.contains { $0.copilotAskedAt != nil && $0.status != .resolved }
        return AutopilotPull(
            ref: row.ref, status: row.status, merge: row.effective.merge, copilotAsked: asked == true
        )
    }

    /// The one line that says what the pilot is doing for a PR: the inspector's PR card, the Watch view's detail.
    /// `mentionsRun` adds a live run ("a codex run is on it (4m)"); the PR card shows the run in a box of its own.
    func pilotLine(for ref: PullRef, mentionsRun: Bool = true) -> String {
        let effective = pilot(for: ref)
        let pipeline = feedback[ref.description]
        // Merged or closed, nothing is left to watch: saying "watching" made it look still running.
        switch github.pull(ref)?.state {
        case .merged: return "merged · done"
        case .closed: return "closed · done"
        case .open, nil: break
        }
        guard effective.watching else { return "not watched · \(keyText(for: "pilot.watch")) to watch" }
        var parts = ["watching", "green \(effective.green.configName)", "merge \(effective.merge.configName)"]
        if let pipeline {
            if pipeline.isPaused(Clock.now) {
                parts
                    .append(pipeline
                        .pausedForever ? "paused" :
                        "paused \(PilotDuration.text((pipeline.pausedUntil ?? Clock.now).timeIntervalSince(Clock.now)))")
            }
            let queued = pipeline.count(.queued), new = pipeline.count(.new), sent = pipeline.count(.sent)
            if new > 0 { parts.append("\(new) new") }
            if queued > 0 { parts.append("\(queued) queued") }
            if sent > 0 { parts.append("\(sent) sent") }
            if pipeline
                .rounds >
                0 { parts.append("round \(min(pipeline.rounds, effective.maxRounds)) of \(effective.maxRounds)") }
        }
        if mentionsRun, let run = workingRun(for: ref) {
            parts.append("a \(run.agent) run is on it (\(RunRow.duration(run)))")
        } else if mentionsRun, helpers.live(on: ref) != nil {
            parts.append("a helper is on it")
        }
        if case let .stuck(reason) = pilotStatus(for: ref) { parts.append("stuck: \(reason)") }
        if pendingDelivery.contains(ref),
           let reason = pilotLog.first(where: { $0.ref == ref && $0.kind == .waiting })?.text
        {
            parts.append(reason)
        }
        return parts.joined(separator: " · ")
    }

    /// What decides a session's Watching or Stalled: its most urgent PR state, whether heed acts on any of its PRs, and
    /// whether you typed in it since heed last did something there.
    func sessionPilot(_ session: Session) -> SessionPilot {
        let refs = session.trackedPRs
        guard !refs.isEmpty else { return SessionPilot() }
        if let known = pilotMemo?.sessions[session.id] { return known }
        let pilot = sessionPilotNow(session)
        pilotMemo?.sessions[session.id] = pilot
        return pilot
    }

    private func sessionPilotNow(_ session: Session) -> SessionPilot {
        let refs = session.trackedPRs
        let acting = refs.contains { pilotStatus(for: $0).heedActing(pilot(for: $0)) }
        // The log is newest first.
        let lastAction = pilotLog.first { refs.contains($0.ref) && PilotEvent.actions.contains($0.kind) }?.at
        let helperNeedsYou = liveRuns.values.filter { refs.contains($0.ref) }.contains { live in
            runStates[live.paneID].map { $0 == .asking || $0 == .blocked } ?? false
        }
        return SessionPilot(
            status: pilotStatus(of: session), acting: acting,
            yours: SessionPilot.yours(lastTyped: lastTyped[session.id], lastAction: lastAction),
            helperNeedsYou: helperNeedsYou
        )
    }

    /// What a session row in Watching or Stalled says instead of the agent's line, from its most urgent acting PR.
    func watchLabel(of session: Session) -> String? {
        let refs = session.trackedPRs
        let order = PilotStatus.Group.allCases
        let candidates = refs.map { (ref: $0, status: pilotStatus(for: $0)) }.filter {
            if case .stalled = $0.status { return true }
            return $0.status.heedActing(pilot(for: $0.ref))
        }
        guard let pick = candidates.min(by: {
            order.firstIndex(of: $0.status.group)! < order.firstIndex(of: $1.status.group)!
        }) else { return nil }
        if let live = liveRuns.values.first(where: { $0.ref == pick.ref }),
           let run = runs.first(where: { $0.id == live.runID })
        {
            return "\(run.goal == .green ? "getting it green" : "getting it merged") · a \(run.agent) run is on it"
        }
        if let helper = helpers.live(on: pick.ref) {
            return "\(helper.kind == .conflict ? "getting it merged" : "getting it green") · a helper is on it"
        }
        return WatchLabel.text(
            status: pick.status, effective: pilot(for: pick.ref), agent: session.agent, agentState: session.state.state
        )
    }

    /// The group a session is shown in (the sidebar's, so Watching and Stalled count).
    func sessionGroup(_ session: Session) -> SessionGroup {
        list.group(of: session.id) ?? SessionGroup.of(session, pilot: sessionPilot(session))
    }

    /// The most urgent pilot state among a session's PRs (the Watch view's group order), for its sidebar row.
    func pilotStatus(of session: Session) -> PilotStatus? {
        let order = PilotStatus.Group.allCases
        return session.trackedPRs.map(pilotStatus(for:)).min {
            order.firstIndex(of: $0.group)! < order.firstIndex(of: $1.group)!
        }
    }

    /// The pilot's events for one PR, newest first.
    func pilotTimeline(_ ref: PullRef) -> [PilotEvent] { pilotLog.filter { $0.ref == ref } }

    /// What the pilot commands act on: the PR in the diff, or the reader's PR; in the Autopilot and PRs views the
    /// picked rows
    /// (VISUAL) or the one under the cursor; in Sessions the session's PRs that are still open (a merged or closed
    /// one has nothing left to watch, green or merge).
    var pilotTargets: [PullRef] {
        if let refs = commandTarget?.pulls { return refs }
        if let ref = openPull { return [ref] }
        switch view {
        case .watch:
            let byID = Dictionary(pilotRows.map { ($0.id, $0.ref) }) { first, _ in first }
            return actionIDs(.watch).compactMap { byID[$0] }
        case .prs:
            let byID = Dictionary(pullRows.map { ($0.id, $0.ref) }) { first, _ in first }
            return actionIDs(.prs).compactMap { byID[$0] }
        case .browse:
            // The open pull requests among the picked rows, or the one under the cursor.
            let ids = Set(actionIDs(.browse))
            return browse.rows.filter { ids.contains($0.id) && $0.kind == .pull && $0.state == .open }
                .map { PullRef(repo: $0.repo, number: $0.number) }
        case .sessions:
            return (currentSession?.trackedPRs ?? []).filter(isOpen)
        default:
            return []
        }
    }

    /// Nothing to act on: in Sessions, say when that is because every PR is merged or closed.
    var noOpenPR: String {
        view == .sessions && !(currentSession?.trackedPRs.isEmpty ?? true) ? "no open PR here: they are all merged or closed"
            : "no PR here"
    }

    func editPilot(_ refs: [PullRef], _ edit: (inout PullFeedback) -> Void) {
        let changes = refs.map { ref -> DomainChange in
            var pipeline = feedback[ref.description] ?? PullFeedback(ref: ref)
            pipeline.settle(pilotSettings(for: ref))
            edit(&pipeline)
            return .feedbackChanged(pipeline)
        }
        // Rows regroup when their state changes; the cursor stays on the PR it was on.
        let current = view == .watch ? pilotRows.indices.contains(cursor(in: .watch))
            ? pilotRows[cursor(in: .watch)].ref : nil : nil
        commit(changes)
        if mode == .visual {
            engine.enter(.normal)
            modeChanged(from: .visual)
        }
        clearPicks()
        if let current, let index = pilotRows.firstIndex(where: { $0.ref == current }) { itemCursor[.watch] = index }
    }

    func logPilot(_ ref: PullRef, _ kind: PilotEvent.Kind, _ text: String) {
        // A held delivery is logged once per reason, not on every sync.
        if kind == .waiting, let last = pilotLog.first(where: { $0.ref == ref }), last.kind == .waiting,
           last.text == text
        {
            return
        }
        commit(.pilotLogged([PilotEvent(at: Clock.now, ref: ref, kind: kind, text: text)]))
    }

    /// `w`: watch or stop watching (all of them, when some are and some are not: watch).
    private func togglePilotWatch() {
        let refs = pilotTargets
        guard !refs.isEmpty else { return flash = noOpenPR }
        let watch = !refs.allSatisfy { pilot(for: $0).watching }
        editPilot(refs) { pipeline in
            pipeline.watching = watch
            pipeline.watchSet = true
        }
        for ref in refs {
            logPilot(ref, .watch, watch ? "watching (by you)" : "stopped watching (by you)")
        }
        flash = watch ? "watching \(refs.count) PR\(refs.count == 1 ? "" : "s")"
            : "stopped watching \(refs.count) PR\(refs.count == 1 ? "" : "s")"
        if watch { refs.forEach(fetchDetail) }
    }

    /// `zg`: the green mode, cycled from the first target's (off → ask → auto); `:pilot.green ask` sets the one named.
    private func cyclePilotGreen(_ name: String?) {
        let refs = pilotTargets
        guard let first = refs.first else { return flash = noOpenPR }
        let next = AutoFeed.chosen(name, after: pilot(for: first).green)
        editPilot(refs) { pipeline in
            pipeline.autoFeed = next
            pipeline.greenSet = true
            // Green needs watching.
            if next != .off, !pipeline.watching {
                pipeline.watching = true
                pipeline.watchSet = true
            }
        }
        for ref in refs {
            logPilot(ref, .green, "green: \(next.configName) (by you)")
            if next == .auto { deliver(ref, explicit: false) }
        }
        flash = "green \(next.configName) on \(refs.count) PR\(refs.count == 1 ? "" : "s")"
    }

    /// `zz` / VISUAL `z` / `:pilot.pause [1h|forever|off]`: silence PRs for a while. Without an argument it toggles:
    /// resume when every target is paused, else pause for `[pilot] pause`.
    /// `zr`: one more round of get it green for a stalled PR (or the picked PRs, or the session's), sent at once when
    /// it is on auto.
    private func retryPilot() {
        let refs = pilotTargets.filter { if case .stalled = pilotStatus(for: $0) { true } else { false } }
        guard !refs.isEmpty else { return flash = "nothing stalled here" }
        for ref in refs {
            let rounds = pilot(for: ref).maxRounds
            editPilot([ref]) { pipeline in pipeline.rounds = max(0, rounds - 1) }
            logPilot(ref, .retry, "another round (by you)")
            if pilot(for: ref).green == .auto { deliver(ref, explicit: false) }
        }
        flash = "another round: \(refs.count) PR\(refs.count == 1 ? "" : "s")"
    }

    private func pausePilot(_ argument: String?) {
        let refs = pilotTargets
        guard !refs.isEmpty else { return flash = noOpenPR }
        let now = Clock.now
        let choice: PilotDuration.Parsed
        if let argument {
            guard let parsed = PilotDuration.parse(argument) else {
                return flash = "pause for how long? 30m, 1h, 4h, 1d, forever or off"
            }
            choice = parsed
        } else if refs.allSatisfy({ feedback[$0.description]?.isPaused(now) == true }) {
            choice = .off
        } else {
            choice = config.pilot.defaults.pause.map(PilotDuration.Parsed.seconds) ?? .forever
        }
        editPilot(refs) { pipeline in
            switch choice {
            case .off:
                pipeline.pausedUntil = nil
                pipeline.pausedForever = false
            case .forever:
                pipeline.pausedUntil = nil
                pipeline.pausedForever = true
            case let .seconds(seconds):
                pipeline.pausedUntil = now.addingTimeInterval(seconds)
                pipeline.pausedForever = false
            }
        }
        let text = switch choice {
        case .off: "resumed (by you)"
        case .forever: "paused until resumed (by you)"
        case let .seconds(seconds): "paused for \(PilotDuration.text(seconds)) (by you)"
        }
        for ref in refs {
            logPilot(ref, .pause, text)
        }
        flash = "\(text.replacingOccurrences(of: " (by you)", with: "")): \(refs.count) PR\(refs.count == 1 ? "" : "s")"
        if case .off = choice {
            for ref in refs where pilot(for: ref).green == .auto {
                deliver(ref, explicit: false)
            }
        }
    }

    /// `pilot.why`: the explainer over whatever is open, for the PR the pilot commands act on.
    private func showPilotWhy() {
        guard let ref = pilotTargets.first else { return flash = noOpenPR }
        pilotExplain = ref
        explainRow = 0
        if pullDetails[ref.description] == nil { fetchDetail(ref) }
    }

    /// The explainer is a dialog: `j` `k` scroll it, ⎋, `q` and ↩ close it, nothing reaches what is under it.
    private func answerPilotExplain(_ stroke: KeyStroke) {
        switch stroke {
        case .escape, KeyStroke("q"), KeyStroke("CR"): pilotExplain = nil
        case KeyStroke("j"), KeyStroke("Down"): explainRow = min(explainRow + 1, max(explainRows - 1, 0))
        case KeyStroke("k"), KeyStroke("Up"): explainRow = max(explainRow - 1, 0)
        case KeyStroke("g"): explainRow = 0
        case KeyStroke("G"): explainRow = max(explainRows - 1, 0)
        default: break
        }
    }

    /// Rows the explainer scrolls over: its parts, then what holds the PR back.
    private var explainRows: Int {
        guard let ref = pilotExplain else { return 0 }
        return pilotPlanRows(for: ref).count + pilotHolds(for: ref).count
    }

    /// The agent of the session that tracks a PR: what a round borrows when no agent is configured.
    private func sessionAgent(for ref: PullRef) -> String? {
        sessions.first { $0.trackedPRs.contains(ref) }?.agent
    }

    /// The agent helpers run (`[helpers] agent`, else the default agent's when it has an adapter).
    var helperAgentName: String? { ACPAgents.chosen(config.helpers, defaultAgent: settings.defaultAgent)?.agent }

    /// What heed would do next for a PR (`PilotPlan`): the PR card's `next` line.
    func pilotPlan(for ref: PullRef) -> PilotPlan.Step {
        let step = PilotPlan.next(
            settings: pilotSettings(for: ref), pipeline: feedback[ref.description], status: pilotStatus(for: ref),
            sessionAgent: sessionAgent(for: ref), helperAgent: helperAgentName, now: Clock.now
        )
        // A pull request from an external contributor is only watched (`AutopilotExternal`).
        guard let authorship = PullTrustBook.shared.authorship(ref) else { return step }
        return AutopilotExternal.step(
            step,
            outcome: ExternalGate.decide(
                [.pull(ref, authorship: authorship)], entry: .autopilotAction, context: externalGateContext
            ),
            policy: pilotSettings(for: ref).external
        )
    }

    func pilotPlanSources(for ref: PullRef) -> [String: PilotPlan.Source] {
        PilotPlan.sources(for: ref.repo, pipeline: feedback[ref.description], in: config)
    }

    /// The explainer's parts: Watching, Get it green, A round, Conflicts, Get it merged.
    func pilotPlanRows(for ref: PullRef) -> [PilotPlan.Row] {
        PilotPlan.rows(
            settings: pilotSettings(for: ref), pipeline: feedback[ref.description], status: pilotStatus(for: ref),
            sessionAgent: sessionAgent(for: ref), helperAgent: helperAgentName, sources: pilotPlanSources(for: ref),
            now: Clock.now
        )
    }

    /// What holds a PR back, rule by rule: the green verdict, and heed's merge rules when heed merges it.
    func pilotHolds(for ref: PullRef) -> [GreenVerdict.Rule] {
        guard let detail = pullDetails[ref.description] else { return [] }
        let merge = pilot(for: ref).merge == .heed ? HeedMerge.verdict(
            detail, settings: pilotSettings(for: ref), selfReview: feedback[ref.description]?.selfReview,
            now: Clock.now, viewer: github.viewer
        ) : nil
        return PilotPlan.holds(GreenVerdict.of(detail), merge: merge)
    }

    /// Pauses whose time is up end on the next sync, said in the log.
    private func resumeExpiredPauses() {
        let now = Clock.now
        let expired = feedback.values.filter { !$0.pausedForever && ($0.pausedUntil.map { $0 <= now } ?? false) }
        guard !expired.isEmpty else { return }
        commit(expired.map { pipeline in
            var pipeline = pipeline
            pipeline.pausedUntil = nil
            return .feedbackChanged(pipeline)
        })
        commit(.pilotLogged(expired.map { PilotEvent(at: now, ref: $0.ref, kind: .pause, text: "pause ended") }))
    }

    /// After the settings change: PRs nobody set by hand follow them.
    private func settlePilots() {
        let changes = feedback.values.compactMap { pipeline -> DomainChange? in
            var pipeline = pipeline
            return pipeline.settle(pilotSettings(for: pipeline.ref)) ? .feedbackChanged(pipeline) : nil
        }
        commit(changes)
    }

    // MARK: Runs

    /// The run working on a PR now, if any.
    private func liveRun(for ref: PullRef) -> LiveRun? { liveRuns.values.first { $0.ref == ref } }

    /// Every pane a run used since launch, so its hooks never count as the session's, even after the run ended.
    private var runPanes: Set<String> = []

    /// Starts a get it green / get it merged run: a worktree of its own on `heed/<goal>/<branch>` beside the others,
    /// and a tab running the configured agent (and model) there on the feedback. The tab is appended without being
    /// selected: nothing takes your focus. Returns what it was sent to, or nil when it could not start (recorded as a
    /// failed run).
    private func startRun(_ ref: PullRef, prompt: Prompt, items: Int, sessionID: String) async -> String? {
        guard let session = sessions.first(where: { $0.id == sessionID }) else { return nil }
        let goal = Runs.goal(for: pilotStatus(for: ref)) ?? .green
        let chosen = pilotSettings(for: ref).runAgent(for: goal)
        let agentName = chosen.agent ?? session.agent
        let model = chosen.model
        let effort = chosen.effort
        func fail(_ reason: String) -> String? {
            var run = PilotRun(
                ref: ref, sessionID: sessionID, goal: goal, agent: agentName, model: model,
                startedAt: Date(), items: items, prBranch: "", branch: "", worktree: "", startSHA: nil
            )
            run.end(.failed(reason), at: Date())
            commit(.runUpdated(run))
            logPilot(ref, .helperDone, "\(goal.rawValue) run could not start: \(reason)")
            return nil
        }
        guard let agent = settings.agent(agentName) else { return fail("no agent \(agentName)") }
        let headBranch = github.pull(ref)?.headBranch
        // A run makes its own worktree from the remote branch: it needs a clone to run git from, not a worktree on the
        // PR's branch (a PR is often opened from another worktree). The base worktree when there is one, else the
        // repo's clone.
        let main = Runs.baseWorktree(
            for: ref, headBranch: headBranch, owned: worktrees.filter { session.owns($0) }, all: worktrees
        )
        let record: RepoRecord
        if let main {
            record = repos.first { $0.repo == main.repo && $0.location == main.location }
                ?? RepoRecord(repo: main.repo, path: main.path, location: main.location)
        } else if let clone = Runs.clone(for: ref, in: repos, at: session.location) {
            record = clone
        } else {
            return fail("\(ref.repo.name) is not cloned on this Mac")
        }
        guard let prBranch = headBranch ?? main?.branch else { return fail("no branch for #\(ref.number)") }
        let root = Runs.worktreeRoot(local: settings.worktreeRoot, host: session.host, hosts: config.hosts)
        let branch = Runs.branch(goal, prBranch: prBranch)
        let startSHA = await Git.remoteSHA(record, branch: prBranch)
        // Whose branch it is decides how git checks it out (`ExternalGate`: unknown is foreign) and what is set up in
        // it.
        let viewer = github.viewer
        let trustedAuthors = pilotSettings(for: ref).trustedAuthors
        let trusted = await PullTrustBook.shared.resolveOnGitHub(
            ref, viewer: viewer, trustedAuthors: trustedAuthors, caller: "pilot.author"
        )
        let worktree: String
        do {
            worktree = try await Git.addRunWorktree(
                record, path: Runs.worktreePath(root: root, repo: ref.repo, goal: goal, prBranch: prBranch),
                branch: prBranch, runBranch: branch, foreign: !trusted
            )
        } catch {
            return fail("could not make its worktree: \(error)")
        }
        // Set up like any new worktree: `.worktreeinclude` files from the main checkout (not for a PR from someone
        // outside the repo), the approved setup in its pane.
        let checkout = repos.first { $0.repo == ref.repo && $0.location == record.location }?.path ?? record.path
        if HelperSetup.steps(trusted: trusted, commands: []).copyIncludes {
            await WorktreeInclude.copy(from: checkout, to: worktree, on: record.location)
        }
        // The repo's setup runs only for a PR heed trusts (`HelperSetup`): on anyone else's it would run their code.
        let setup = HelperSetup.steps(trusted: trusted, commands: settings.setup.commands(for: ref.repo) ?? []).commands
        guard var layout = layouts[session.id] else { return fail("the session is gone") }
        let files: IntegrationFiles? = if let host = session.host {
            hostAgentFiles(host)?.integration
        } else {
            integration
        }
        // Cursor reads hooks only from the worktree's .cursor/hooks.json, as for a session's worktree.
        if agent.name == "cursor", record.location.isLocal, let heed = files?.heedBinary {
            try? AgentIntegration.installCursorHooks(worktree: worktree, heed: heed)
        }
        let agentSession = UUID().uuidString.lowercased()
        let runPrompt = Runs.prompt(prompt, prBranch: prBranch, branch: branch)
        let command = agent.launchCommand(
            prompt: runPrompt,
            extraArguments: files.map { AgentIntegration.launchArguments(
                agent: agent,
                sessionID: agentSession,
                files: $0
            ) }
                ?? [],
            environment: files.map { AgentIntegration.launchEnvironment(agent: agent, files: $0) } ?? [:],
            model: model, effort: effort
        )
        let pane = PaneSpec(
            role: .helper, title: goal.rawValue, directory: worktree,
            command: WorktreeSetup.paneCommand(setup: setup, then: command, report: true), location: session.location
        )
        auditPrompt(runPrompt, pane: pane.id, session: session.id)
        let tab = PaneTab(title: Runs.title(goal, ref: ref, pullCount: session.trackedPRs.count), tree: .leaf(pane))
        layout.tabs.append(tab)
        commit(.layoutChanged(session: session.id, layout))
        let run = PilotRun(
            ref: ref, sessionID: session.id, goal: goal, agent: agentName, model: model, startedAt: Date(),
            items: items, prBranch: prBranch, branch: branch, worktree: worktree, startSHA: startSHA
        )
        commit(.runUpdated(run))
        liveRuns[run.id] = LiveRun(
            runID: run.id, ref: ref, sessionID: session.id, tabID: tab.id, paneID: pane.id, record: record,
            worktree: worktree, branch: branch, prBranch: prBranch,
            // Caught up afterwards only when it is on the PR's branch: otherwise nothing of yours has what it pushed.
            mainPath: main?.branch == prBranch ? main?.path : nil
        )
        runStates[pane.id] = .working
        runPanes.insert(pane.id)
        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
        TerminalSurfaces.shared.prepare(pane, sessionID: session.id)
        let who = model.map { "\(agentName) \($0)" } ?? agentName
        logPilot(ref, .watch, "\(goal.rawValue): a \(who) run in \(branch)")
        return "a \(who) run"
    }

    /// Ends a run: its last screen kept, its tab closed, its worktree and branch removed, the session's worktree
    /// brought up to what it pushed (when it has no changes of its own), and how it went recorded. `outcome` forces
    /// one (timed out, stopped); otherwise it is what the remote branch shows.
    func endRun(_ id: String, outcome forced: PilotRun.Outcome? = nil) {
        guard let live = liveRuns.removeValue(forKey: id) else { return }
        // Still the PR's run until its end is read: the next round waits for it (`deliver`).
        if var run = runs.first(where: { $0.id == id }), run.state == .running {
            run.beginEnding()
            commit(.runUpdated(run))
        }
        runLastLines[id] = nil
        quietTurns.forget(pane: live.paneID)
        lastHookAt[live.paneID] = nil
        let screen = TerminalSurfaces.shared.visibleText(paneID: live.paneID).map { text in
            text.split(separator: "\n", omittingEmptySubsequences: false).suffix(40).joined(separator: "\n")
        }
        TerminalSurfaces.shared.close(paneID: live.paneID)
        runStates[live.paneID] = nil
        if var layout = layouts[live.sessionID], let index = layout.tabs.firstIndex(where: { $0.id == live.tabID }) {
            layout.removeTab(at: index)
            commit(.layoutChanged(session: live.sessionID, layout))
        }
        Task {
            let after = await Git.remoteSHA(live.record, branch: live.prBranch)
            let before = runs.first { $0.id == id }?.startSHA
            let count = if let before, let after, before != after {
                await Git.commitCount(live.record, from: before, to: after)
            } else {
                0
            }
            await Git.removeWorktree(live.record, path: live.worktree, branch: live.branch)
            if let main = live.mainPath { await Git.fastForwardIfClean(at: main, on: live.record.location) }
            guard var run = runs.first(where: { $0.id == id }) else { return }
            run.end(forced ?? Runs.outcome(before: before, after: after, commits: count), at: Date())
            run.screen = screen
            commit(.runUpdated(run))
            logPilot(live.ref, .helperDone, "\(run.goal.rawValue) run: \(run.outcome?.text ?? "ended")")
            // The next round, if one waited for this run.
            if pendingDelivery.contains(live.ref) { deliver(live.ref, explicit: false) }
        }
    }

    // MARK: Reviewer runs

    /// Starts a goal reviewer: a worktree of its own on `heed/review/<goal>-<reviewer>` at `branch` (the PR's head, or
    /// a
    /// session's branch), and a tab in `session` running `agentName` there with the agent's limits
    /// (`ReviewRun.restrictions`). Nothing takes your focus. Returns nil when it started, else why it could not.
    func startReviewRun(
        runID: String, goal: String, reviewer: String, session sessionID: String, record: RepoRecord, branch: String,
        repo: Repo, agentName: String, model: String?, basis: ReviewBasis, pull: PullRef? = nil, foreign: Bool = false,
        prompt: (String) -> Prompt
    ) async -> String? {
        guard let session = sessions.first(where: { $0.id == sessionID }) else { return "its session is gone" }
        guard let agent = settings.agent(agentName) else { return "no agent \(agentName)" }
        let root = Runs.worktreeRoot(local: settings.worktreeRoot, host: session.host, hosts: config.hosts)
        let runBranch = ReviewRun.branch(goal: goal, reviewer: reviewer)
        let worktree: String
        do {
            worktree = try await reviewWorktree(
                record, path: ReviewRun.worktreePath(root: root, repo: repo, goal: goal, reviewer: reviewer),
                branch: branch, pull: pull, runBranch: runBranch, foreign: foreign
            )
        } catch {
            return "could not make its worktree: \(error)"
        }
        await RunFolder.clearLeftovers(in: worktree, on: record.location)
        let folder: String
        do {
            folder = try await RunFolder.make(run: runID, on: record.location)
        } catch {
            await Git.removeWorktree(record, path: worktree, branch: runBranch)
            return "could not make its run folder: \(error)"
        }
        guard var layout = layouts[session.id] else {
            await Git.removeWorktree(record, path: worktree, branch: runBranch)
            await RunFolder.discard(folder, on: record.location)
            return "its session is gone"
        }
        let files: IntegrationFiles? = if let host = session.host {
            hostAgentFiles(host)?.integration
        } else {
            integration
        }
        if agent.name == "cursor", record.location.isLocal, let heed = files?.heedBinary {
            try? AgentIntegration.installCursorHooks(worktree: worktree, heed: heed)
        }
        let agentSession = UUID().uuidString.lowercased()
        // claude takes one --settings: heed's hooks ride in the run's sandbox settings.
        let integrationArguments = files
            .map { AgentIntegration.launchArguments(agent: agent, sessionID: agentSession, files: $0) } ?? []
        let sandboxed = RunSandbox.isSandboxed(agent: agent.name)
        let reviewPrompt = prompt(folder)
        let launchEnvironment = files.map { AgentIntegration.launchEnvironment(agent: agent, files: $0) } ?? [:]
        // The run's environment is chosen in the pane's shell (on the host for a host's run), after your shell config.
        let command = agent.launchCommand(
            prompt: reviewPrompt,
            extraArguments: ReviewRun.restrictions(
                agent: agent.name, worktree: worktree, folder: folder, hooks: files != nil
            ) + (agent.name == "claude" ? RunSandbox.withoutSettings(integrationArguments) : integrationArguments),
            environment: launchEnvironment, model: model,
            prefix: sandboxed
                ? RunSandbox.environment(agent: agent.name, folder: folder, keeping: Array(launchEnvironment.keys))
                : []
        )
        let title = "review: " + (ReviewerKind(rawValue: reviewer.split(separator: "-").first.map(String.init) ?? "")
            .map { $0.short.lowercased() } ?? reviewer)
        let pane = PaneSpec(
            role: .helper, title: title, directory: worktree,
            command: WorktreeSetup.paneCommand(setup: [], then: command, report: true), location: session.location
        )
        auditPrompt(reviewPrompt, pane: pane.id, session: session.id)
        let tab = PaneTab(title: title, tree: .leaf(pane))
        layout.tabs.append(tab)
        commit(.layoutChanged(session: session.id, layout))
        liveReviews[runID] = LiveReview(
            runID: runID, goal: goal, reviewer: reviewer, sessionID: session.id, tabID: tab.id, paneID: pane.id,
            agent: agent.name, record: record, worktree: worktree, branch: runBranch, basis: basis, startedAt: Date(),
            folder: folder
        )
        runStates[pane.id] = .working
        reviewPanes.insert(pane.id)
        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
        TerminalSurfaces.shared.prepare(pane, sessionID: session.id)
        return nil
    }

    /// Ends a reviewer run: its review read from its worktree, its tab closed, its worktree and branch removed, and
    /// the review recorded on its goal (`finishReview`). `failure` forces one (stopped, timed out).
    func endReviewRun(_ id: String, failure forced: String? = nil) {
        guard let live = liveReviews.removeValue(forKey: id) else { return }
        quietTurns.forget(pane: live.paneID)
        lastHookAt[live.paneID] = nil
        TerminalSurfaces.shared.close(paneID: live.paneID)
        runStates[live.paneID] = nil
        if var layout = layouts[live.sessionID], let index = layout.tabs.firstIndex(where: { $0.id == live.tabID }) {
            layout.removeTab(at: index)
            commit(.layoutChanged(session: live.sessionID, layout))
        }
        Task {
            // The run's own folder is new for each run, so whatever is in it, the run wrote.
            let report = ReviewRun.reportPath(folder: live.folder)
            let data: Data? = if forced != nil {
                nil
            } else if live.record.location.isLocal {
                RunFolder.read(report, started: live.startedAt)
            } else {
                try? await ProcessRunner.output(on: live.record.location, "cat", [report], caller: "goals.review")
                    .data(using: .utf8)
            }
            await Git.removeWorktree(live.record, path: live.worktree, branch: live.branch)
            await RunFolder.discard(live.folder, on: live.record.location)
            let read = ReviewRun.read(data)
            await finishReview(
                goal: live.goal, reviewer: live.reviewer, runID: live.runID, basis: live.basis, report: read.report,
                failure: forced ?? read.failure
            )
        }
    }

    /// Reviewer runs still working after `ReviewRun.timeout` are stopped.
    private func endTimedOutReviews() {
        let now = Date()
        for (id, live) in liveReviews where now.timeIntervalSince(live.startedAt) >= ReviewRun.timeout {
            endReviewRun(id, failure: "timed out")
        }
    }

    /// Runs still working after `run_timeout` are stopped.
    private func endTimedOutRuns() {
        let now = Date()
        for (id, live) in liveRuns {
            guard let run = runs.first(where: { $0.id == id }),
                  Runs.timedOut(run, timeout: pilotSettings(for: live.ref).runTimeout, now: now)
            else { continue }
            endRun(id, outcome: .timedOut)
        }
    }

    /// At launch: runs that were still going when heed quit are recorded as interrupted (their tabs are dropped with
    /// the layouts); what they left is removed by the sweep, safely.
    private func interruptRuns() {
        let open = runs.filter(\.isRunning)
        for var run in open {
            run.end(.interrupted, at: Date())
            commit(.runUpdated(run))
        }
    }

    /// Removes what runs left behind (`heed/…` branches and their worktrees) that is safe to remove, in every repo
    /// on this Mac. Part of the cleanup sweep, and once at launch.
    func cleanUpRunLeftovers() async -> [RunCleanup.Leftover] {
        let live = Set(liveRuns.values.map(\.branch)).union(browse.runs.liveBranches)
        var result: [RunCleanup.Leftover] = []
        for record in repos where record.location.isLocal {
            result += await RunCleanup.clean(record, live: live)
        }
        return result
    }

    /// A fixture's run tabs, as if heed had started them: working on their session's first PR.
    /// The older way, for the page that still documents it (`run_in = "background"`): s5's PR has a codex run in a
    /// tab of its own, and no helper.
    func loadBackgroundRunFixture() {
        helpers.runs = []
        replace(with: Fixtures.withBackgroundRun(currentDomain))
        adoptFixtureRuns()
    }

    /// The anchors session with seven PRs, for the Helpers card's and the triage's shots.
    func loadManyPullsFixture() {
        replace(with: Fixtures.withManyPulls(currentDomain))
    }

    /// The anchors session as the rail's boards show it: many PRs and issues, and two ports listening (shots only).
    func loadRailFixture(lists: Bool = true) {
        guard isFixture else { return }
        replace(with: lists ? Fixtures.withRailLists(currentDomain) : Fixtures.withManyPulls(currentDomain))
        if lists { issueInfo.merge(Fixtures.railIssueInfo) { _, new in new } }
        select(sessionID: "s1")
        sideHelper.looseEnds["s1"] = Fixtures.sideLooseEnds()
        ports.showFixture(Fixtures.railPorts(session: "s1"))
    }

    /// The fake world replaced by another (a shot's or a check's variant of it).
    func replaceFixture(with domain: Domain) {
        guard isFixture else { return }
        replace(with: domain)
    }

    private func adoptFixtureRuns() {
        for (sessionID, layout) in layouts {
            guard let ref = sessions.first(where: { $0.id == sessionID })?.trackedPRs.first else { continue }
            for tab in layout.tabs {
                guard let pane = tab.tree.panes.first(where: { $0.role == .helper }),
                      let run = runs.first(where: { $0.ref == ref && $0.isRunning })
                else { continue }
                liveRuns[run.id] = LiveRun(
                    runID: run.id, ref: ref, sessionID: sessionID, tabID: tab.id, paneID: pane.id,
                    record: RepoRecord(repo: ref.repo, path: ""), worktree: run.worktree, branch: run.branch,
                    prBranch: run.prBranch, mainPath: nil
                )
                runStates[pane.id] = .working
                runPanes.insert(pane.id)
            }
        }
    }

    /// `:pilot.run`: the session's running run's tab.
    private func showRun() {
        if let id = commandTarget?.runID, let run = runs.first(where: { $0.id == id }) { return open(run: run) }
        if case let .pull(ref) = commandTarget, let id = liveRuns.first(where: { $0.value.ref == ref })?.key,
           let run = runs.first(where: { $0.id == id })
        {
            return open(run: run)
        }
        guard let session = currentSession,
              let live = liveRuns.values.first(where: { $0.sessionID == session.id }),
              let index = layouts[session.id]?.tabs.firstIndex(where: { $0.id == live.tabID })
        else { return flash = "no run working in this session" }
        selectTab(index)
    }

    /// `:pilot.run.stop`: a running run ends as stopped, as closing its tab does: the one whose tab is showing, else
    /// the run of the PR here (the open PR, the Watch row, the session's PRs), else the session's.
    private func stopRun() {
        let session = currentSession
        let activeTab = currentTab?.id
        let mine = liveRuns.filter { $0.value.sessionID == session?.id }
        // A run or PR named by a right-click stops its own run or none, never another one.
        let named: (key: String, value: LiveRun)? = switch commandTarget {
        case let .run(id): liveRuns[id].map { (key: id, value: $0) }
        case let .pull(ref): liveRuns.first { $0.value.ref == ref }
        default: nil
        }
        if named == nil, commandTarget?.pulls != nil || commandTarget?.runID != nil {
            return flash = "that run has ended"
        }
        let pick = named ?? mine.first { $0.value.tabID == activeTab }
            ?? pilotTargets.lazy.compactMap { ref in self.liveRuns.first { $0.value.ref == ref } }.first
            ?? mine.min { $0.key < $1.key }
        guard let (id, live) = pick else { return flash = "no run working here" }
        endRun(id, outcome: .stopped)
        flash = "stopped the run on \(live.ref.repo.name)#\(live.ref.number)"
    }

    /// A session's run working now (its tab open): the child row under it in the sidebar.
    func workingRun(for session: Session) -> PilotRun? {
        runs.first { $0.sessionID == session.id && $0.isRunning && liveRuns[$0.id] != nil }
    }

    /// A PR's run working now: the box on its card in the inspector.
    func workingRun(for ref: PullRef) -> PilotRun? {
        runs.first { $0.ref == ref && $0.isRunning && liveRuns[$0.id] != nil }
    }

    /// The last line of a live run's screen. A fixture has no terminal, so a stand-in that never changes.
    func lastLine(of run: PilotRun) -> String? {
        isFixture ? "running tests…" : runLastLines[run.id]
    }

    /// Which round a get it green run is: rounds count when feedback is sent, so a working one is at least the first.
    /// A get it merged run has none.
    func round(of run: PilotRun) -> Int? {
        run.goal == .green ? max(1, feedback[run.ref.description]?.rounds ?? 0) : nil
    }

    /// The pending chips on a session's row: commits ahead and files changed, over its worktrees.
    func pendingChanges(of session: Session) -> PendingChanges {
        PendingChanges(worktrees.filter { session.owns($0) })
    }

    /// A Runs row: a running one jumps to its tab, an ended one opens in the reader.
    func open(run: PilotRun) {
        if run.isRunning, let live = liveRuns[run.id],
           let index = layouts[live.sessionID]?.tabs.firstIndex(where: { $0.id == live.tabID })
        {
            select(sessionID: live.sessionID)
            selectTab(index)
        } else {
            runReader = run
        }
    }

    /// Sends a PR's queued feedback to a run of its own (one per PR at a time), when delivery allows.
    func deliver(_ ref: PullRef, explicit: Bool) {
        let pullSettings = pilotSettings(for: ref)
        let pipeline = feedback[ref.description]
        let prompt = pipeline?.prompt(instructions: pullSettings.greenInstructions)
        let session = sessions.first { $0.trackedPRs.contains(ref) }
        let swarmPull = swarmPulls[ref.description]
        let decision = FeedbackDelivery.decide(FeedbackDelivery.Facts(
            explicit: explicit, queued: prompt != nil, causedByPullEvent: Cause.current?.trigger == .pullEvent,
            state: pullState(ref), effective: pilot(for: ref), roundsExhausted: pipeline?.roundsExhausted ?? false,
            paused: pipeline?.isPaused(Clock.now) ?? false, isFixture: isFixture, tutor: tutor != nil,
            runIn: pullSettings.runIn, swarm: swarmPull != nil, hasSession: session != nil,
            runWorking: liveRun(for: ref) != nil || startingRuns.contains(ref.description)
                || runs.contains(where: { $0.ref == ref && $0.isEnding }),
            needsHandback: !SwarmHandback.needs(pipeline?.items ?? []).isEmpty,
            trusted: { [github] in
                PullTrustBook.shared.trusted(ref, viewer: github.viewer, trustedAuthors: pullSettings.trustedAuthors)
            },
            handback: { swarmPull.map { self.handbackRoute($0) } ?? .pilot("") }
        ))
        guard let pipeline, let prompt else {
            if explicit { flash = "nothing queued (space queues an item)" }
            return
        }
        switch decision {
        case .nothingQueued:
            return
        case .attributeCause:
            // Audit: feedback heed sends on its own is caused by what arrived on the PR.
            let items = pipeline.queued.count
            return withCause(
                .pullEvent, "\(items) new item\(items == 1 ? "" : "s") of feedback on #\(ref.number)",
                session: session, authors: prompt.authors
            ) { deliver(ref, explicit: explicit) }
        case let .finished(state):
            pendingDelivery.remove(ref)
            if explicit { flash = "#\(ref.number) is \(state == .merged ? "merged" : "closed"): nothing to send" }
        case let .held(stuck):
            guard stuck else { return }
            flash = "auto-feed stopped on #\(ref.number): \(pipeline.maxRounds) rounds without a new approval"
            logPilot(ref, .stuck, "\(pipeline.maxRounds) rounds without a new approval: stopped sending")
        case .heldForAuthor:
            logPilot(ref, .waiting, Runs.heldForAuthor)
        case .resolveTrust:
            let viewer = github.viewer
            let trustedAuthors = pullSettings.trustedAuthors
            Task {
                let trusted = await PullTrustBook.shared.resolveOnGitHub(
                    ref, viewer: viewer, trustedAuthors: trustedAuthors, caller: "pilot.author"
                )
                if trusted { deliver(ref, explicit: false) } else { logPilot(ref, .waiting, Runs.heldForAuthor) }
            }
        case .helper:
            // An agent over ACP in its own worktree, drawn in heed. It needs no session; the one that tracks the PR is
            // told, never typed into.
            heldForExternal(ref, explicit: explicit) { [self] in
                deliverToHelper(ref, prompt: prompt, explicit: explicit)
            }
        case .noSession:
            if explicit { flash = "no session tracks #\(ref.number)" }
        case let .fixture(tutor):
            if tutor {
                var sent = pipeline
                sent.markSent(at: pullDetails[ref.description]?.headSHA)
                commit(.feedbackChanged(sent))
                flash = "sent (tutor: nothing was typed)"
            } else {
                flash = "fixture: no IO"
            }
        case .inSession:
            // A swarm PR's session is the lead's: its feedback goes to a run of its own, never typed to the lead.
            guard let session else { return }
            deliverInSession(ref, prompt: prompt, explicit: explicit, session: session)
        case .waitForRun:
            pendingDelivery.insert(ref)
            if explicit { flash = "a run is working on #\(ref.number); this goes once it ends" }
            logPilot(ref, .waiting, "\(pipeline.queued.count) queued, held: a run is working on it")
        case let .returnToWorker(worker):
            // A swarm PR's conflict or rebase goes back to its task's own worker.
            guard let swarmPull, let session else { return }
            returnToWorker(ref, pull: swarmPull, worker: worker, items: pipeline.queued, session: session.id)
        case let .waitForWorker(why):
            pendingDelivery.insert(ref)
            if explicit { flash = "#\(ref.number) waits: \(why)" }
            logPilot(ref, .waiting, "\(pipeline.queued.count) queued, held: \(why)")
        case let .startRun(handback):
            guard let session else { return }
            heldForExternal(ref, explicit: explicit) { [self] in
                if let handback, let swarmPull { noteHandbackToPilot(swarmPull, items: pipeline.queued, why: handback) }
                startingRuns.insert(ref.description)
                let items = pipeline.queued.count
                let sessionID = session.id
                Task {
                    defer { startingRuns.remove(ref.description) }
                    guard let target = await startRun(ref, prompt: prompt, items: items, sessionID: sessionID),
                          var pipeline = feedback[ref.description],
                          var session = sessions.first(where: { $0.id == sessionID })
                    else { return }
                    markSent(ref, pipeline: &pipeline, session: &session, to: target, byYou: explicit)
                }
            }
        }
    }

    /// Autopilot on a pull request from an external contributor (`AutopilotExternal`): by default it only watches, and
    /// not even your button starts a run or helper on it; `[pilot] external = "ask"` asks first, naming what runs.
    /// `proceed` is the run or helper that was about to start.
    private func heldForExternal(_ ref: PullRef, explicit: Bool, then proceed: @escaping @MainActor () -> Void) {
        guard !(isFixture || tutor != nil) else { return proceed() }
        guard gatingPulls.insert(ref.description).inserted else { return }
        let policy = pilotSettings(for: ref).external
        Task {
            defer { gatingPulls.remove(ref.description) }
            let outcome = await gate(
                [.pull(ref, authorship: PullTrustBook.shared.authorship(ref))], entry: .autopilotAction
            )
            switch AutopilotExternal.decide(.sendFeedback, outcome: outcome, policy: policy, explicit: explicit) {
            case .go:
                proceed()
            case let .refuse(why):
                pendingDelivery.remove(ref)
                logPilot(ref, .waiting, why)
                if explicit { flash = "#\(ref.number): \(why)" }
            case let .confirm(title, lines):
                pendingDelivery.remove(ref)
                ask(Confirmation(
                    title: title, lines: lines, accept: "Send it", cancel: "Not now", destructive: false,
                    action: { proceed() }
                ))
            }
        }
    }

    /// Who an external contributor's PR is from, when Autopilot only watches it: what the Watch row and the card say.
    /// Read from what heed already knows (nothing is asked here).
    func externalWatch(_ ref: PullRef) -> ExternalWork? {
        guard let authorship = PullTrustBook.shared.authorship(ref) else { return nil }
        let outcome = ExternalGate.decide(
            [.pull(ref, authorship: authorship)], entry: .autopilotAction, context: externalGateContext
        )
        return outcome.work
    }

    /// `run_in = "helper"`: one helper per PR at a time; the next round waits for it to be closed out.
    private func deliverToHelper(_ ref: PullRef, prompt: Prompt, explicit: Bool) {
        guard let pipeline = feedback[ref.description] else { return }
        if let helper = helpers.current(on: ref) {
            pendingDelivery.insert(ref)
            if explicit {
                openHelper(helper.id)
                flash = "a helper is on #\(ref.number); this goes once you close it out"
            }
            logPilot(ref, .waiting, "\(pipeline.queued.count) queued, held: a helper is on it")
            return
        }
        guard !startingRuns.contains(ref.description) else { return }
        startingRuns.insert(ref.description)
        let queued = pipeline.queued
        let kind: HelperKind = Runs.goal(for: pilotStatus(for: ref)) == .merged ? .conflict : .green
        let sessionID = sessions.first { $0.trackedPRs.contains(ref) }?.id
        let viewer = github.viewer
        let trustedAuthors = pilotSettings(for: ref).trustedAuthors
        Task {
            defer { startingRuns.remove(ref.description) }
            let trusted = await PullTrustBook.shared.resolveOnGitHub(
                ref, viewer: viewer, trustedAuthors: trustedAuthors, caller: "pilot.author"
            )
            guard let target = await startHelper(
                kind, ref: ref, items: queued, sessionID: sessionID, trusted: trusted, prompt: {
                    HelperPrompt.green(feedback: prompt, branch: $0, prBranch: $1, folder: $2, external: !trusted)
                }
            ), var pipeline = feedback[ref.description] else { return }
            if let sessionID, var session = sessions.first(where: { $0.id == sessionID }) {
                markSent(ref, pipeline: &pipeline, session: &session, to: target, byYou: explicit)
            } else {
                pendingDelivery.remove(ref)
                pipeline.markSent(at: pullDetails[ref.description]?.headSHA)
                commit(.feedbackChanged(pipeline))
                logPilot(ref, .sent, "sent \(queued.count) item\(queued.count == 1 ? "" : "s") to \(target)")
            }
        }
    }

    /// A helper on the PR was closed out: what queued meanwhile goes now.
    func helperClosed(_ ref: PullRef) {
        if pendingDelivery.contains(ref) { deliver(ref, explicit: false) }
    }

    /// `run_in = "session"`: typed into the session's own agent, once it is idle and you have left it alone (five
    /// minutes after your last keystroke; when you asked, 20 seconds).
    private func deliverInSession(_ ref: PullRef, prompt: Prompt, explicit: Bool, session: Session) {
        guard feedback[ref.description] != nil, let layout = layouts[session.id],
              let (_, paneID) = agentPane(in: layout)
        else {
            if explicit { flash = "\(session.title) has no agent pane to send to" }
            return
        }
        // Through its channel when it has one (`sendToAgent`); one delivery at a time.
        let key = "pr:\(ref.description)", id = session.id
        guard sending.insert(key).inserted else { return }
        Task { @MainActor in
            defer { self.sending.remove(key) }
            let outcome = await self.sendToAgent(
                prompt, pane: paneID, state: session.state.state, lastTyped: self.lastTyped[id],
                typingGrace: explicit ? 20 : 300
            )
            guard var pipeline = self.feedback[ref.description] else { return }
            guard outcome.sent, var session = self.sessions.first(where: { $0.id == id }) else {
                let reason = outcome.why ?? "not sent"
                self.pendingDelivery.insert(ref)
                if explicit { self.flash = "waiting: \(reason); it goes once the agent is idle" }
                self.logPilot(ref, .waiting, "\(pipeline.queued.count) queued, held: \(reason)")
                return
            }
            self.markSent(
                ref,
                pipeline: &pipeline,
                session: &session,
                to: outcome.target(session.agent),
                byYou: explicit
            )
        }
    }

    /// Whether a PR is open, merged or closed, as last seen; nil before heed has seen it.
    /// Open, or not known yet (heed has not seen it): a PR the pilot can still act on.
    func isOpen(_ ref: PullRef) -> Bool { pullState(ref).map { $0 == .open } ?? true }

    private func pullState(_ ref: PullRef) -> PullRequest.State? {
        if let state = github.pull(ref)?.state { return state }
        return pullDetails[ref.description]?.state.flatMap(PullRequest.State.init(rawValue:))
    }

    /// The queued items went out: the pipeline counts a round, the session and the pilot log say where to, and the log
    /// says `(by you)` when you sent them (Autopilot counts those apart from what heed sent).
    func markSent(
        _ ref: PullRef, pipeline: inout PullFeedback, session: inout Session, to target: String, byYou: Bool = false
    ) {
        pendingDelivery.remove(ref)
        let count = pipeline.queued.count
        pipeline.markSent(at: pullDetails[ref.description]?.headSHA)
        session.record("sent \(count) feedback item\(count == 1 ? "" : "s") for #\(ref.number) to \(target)")
        commit([.feedbackChanged(pipeline), .sessionUpserted(session)])
        logPilot(
            ref, .sent,
            "sent \(count) item\(count == 1 ? "" : "s") to \(target) (round \(pipeline.rounds))" +
                (byYou ? " (by you)" : "")
        )
        flash = "sent \(count) item\(count == 1 ? "" : "s") to \(target)"
    }

    // MARK: Copilot resolves conflicts

    /// Whether GitHub's Copilot coding agent can work in a repo, by slug, as last asked (`suggestedActors`).
    private(set) var copilotRepos: [String: Bool] = [:]
    private var copilotAskedRepos: [String: Date] = [:]

    func copilotAvailable(_ repo: Repo) -> Bool? { isFixture ? true : copilotRepos[repo.slug] }

    /// Asks GitHub (at most every six hours per repo) whether Copilot can be assigned there.
    private func checkCopilot(_ repo: Repo) async -> Bool {
        if isFixture { return true }
        if let known = copilotRepos[repo.slug], let at = copilotAskedRepos[repo.slug],
           Clock.now.timeIntervalSince(at) < 6 * 3600
        {
            return known
        }
        copilotAskedRepos[repo.slug] = Clock.now
        let available = await (try? GitHub.copilotAvailable(repo, caller: "copilot.check")) ?? false
        copilotRepos[repo.slug] = available
        return available
    }

    /// Asks Copilot, in one comment on the PR, to resolve its merge conflicts and address its review comments. On its
    /// own (after a fetch) for what `copilot_conflicts` and `copilot_comments` hand it, when the PR is watched, not
    /// paused and get it green is not off; by hand (`C`) for both, whatever the settings say.
    private func askCopilot(_ refs: [PullRef], byHand: Bool) async {
        var asked = 0
        var problem: String?
        for ref in refs {
            guard let pipeline = feedback[ref.description], let detail = pullDetails[ref.description] else { continue }
            let effective = pilot(for: ref)
            if !byHand {
                guard effective.watching, effective.green != .off, !pipeline.isPaused(Clock.now) else { continue }
            }
            // Cheap checks first: only something to ask about costs a GitHub call.
            let settings = pilotSettings(for: ref)
            guard !CopilotAsk.items(pipeline, settings: settings, everything: byHand).isEmpty else { continue }
            guard await checkCopilot(ref.repo) else {
                problem = "Copilot coding agent is not enabled for \(ref.repo.slug)"
                continue
            }
            var current = feedback[ref.description] ?? pipeline
            let items = CopilotAsk.items(current, settings: settings, everything: byHand)
            guard !items.isEmpty else { continue }
            if !isFixture {
                do {
                    try await GitHub.comment(
                        ref,
                        body: CopilotAsk.comment(base: detail.baseBranch, items: items),
                        caller: "copilot.ask"
                    )
                } catch {
                    problem = "could not ask Copilot on #\(ref.number): \(error)"
                    continue
                }
            }
            current = feedback[ref.description] ?? current
            CopilotAsk.asked(&current, items: items.map(\.id), at: Clock.now)
            commit(.feedbackChanged(current))
            let conflict = items.contains { if case .conflict = $0.kind { true } else { false } }
            let comments = items.count - (conflict ? 1 : 0)
            let what = [
                conflict ? "merge in \(detail.baseBranch) and resolve the conflicts" : nil,
                comments > 0 ? "address \(comments) review comment\(comments == 1 ? "" : "s")" : nil,
            ].compactMap(\.self).joined(separator: " and ")
            logPilot(ref, .copilot, "asked Copilot to \(what)" + (byHand ? " (by you)" : ""))
            asked += 1
        }
        if asked > 0, byHand {
            flash = "asked Copilot on \(asked) PR\(asked == 1 ? "" : "s")"
        } else if let problem, byHand || problem.hasPrefix("could not") {
            flash = problem
        } else if byHand {
            flash = "nothing for Copilot: no merge conflict or new review comment it was not asked about"
        }
    }

    /// Asks the configured reviewers (`[pilot] reviewers`) to review a PR, once each, when it is open and ready. By
    /// hand (`:pilot.reviewers`) whatever watching and pausing say.
    private func requestReviews(_ refs: [PullRef], byHand: Bool) async {
        var asked = 0
        for ref in refs {
            guard let detail = pullDetails[ref.description] else { continue }
            let pipeline = feedback[ref.description] ?? PullFeedback(ref: ref)
            if !byHand {
                guard pilot(for: ref).watching, !pipeline.isPaused(Clock.now) else { continue }
            }
            let wanted = ReviewRequests.wanted(
                pilotSettings(for: ref), detail: detail, asked: pipeline.reviewersRequested
            )
            guard !wanted.isEmpty else { continue }
            let who = wanted.joined(separator: ", ")
            var failure: String?
            if !isFixture {
                do {
                    try await GitHub.requestReviews(ref, from: wanted, caller: "pr.requestReviews")
                } catch {
                    failure = "\(error)"
                }
            }
            // Asked once either way: a reviewer GitHub refuses is not asked again on every fetch.
            var current = feedback[ref.description] ?? pipeline
            current.reviewersRequested += wanted
            commit(.feedbackChanged(current))
            if let failure {
                logPilot(ref, .review, "could not ask \(who) to review: \(failure)")
            } else {
                logPilot(ref, .review, "asked \(who) to review" + (byHand ? " (by you)" : ""))
                asked += 1
            }
        }
        if byHand {
            flash = asked > 0 ? "asked for reviews on \(asked) PR\(asked == 1 ? "" : "s")"
                : "no one to ask: [pilot] reviewers names who, and each is asked once"
            if let repo = refs.first?.repo, let suggestion = reviewerSuggestions(for: repo).first {
                flash = (flash ?? "") + " · \(suggestion.text) (:pilot.reviewers.trust, :pilot.reviewers.dismiss)"
            }
        }
    }

    // MARK: Get it merged

    /// The repo whose merge queue the Watch view shows in its center (`gM`); nil shows the PR under the cursor.
    var mergeQueueShown: String?
    /// Queues running now, so a schedule tick or a second `:merge.run` does not start another.
    private(set) var mergeRunning: Set<String> = []

    /// The tracked PRs with get it merged on, by repo slug: the merge queues.
    var mergeQueues: [String: [PullRef]] {
        Dictionary(grouping: Set(sessions.flatMap(\.trackedPRs)).filter { pilot(for: $0).merge != .off }) {
            $0.repo.slug
        }
    }

    func nextMergeRun(_ repo: String) -> Date? {
        guard let first = mergeQueues[repo]?.first else { return nil }
        return MergeRun.nextRun(
            last: mergeRuns[repo]?.first?.at, every: pilotSettings(for: first).mergeSchedule, now: Clock.now
        )
    }

    /// What the next run would do with a PR, from what heed knows now.
    func mergePlan(_ ref: PullRef) -> MergeQueue.Action? {
        guard pilot(for: ref).merge != .off, let detail = pullDetails[ref.description] else { return nil }
        return MergeQueue.action(for: mergeEntry(ref, detail))
    }

    private func mergeEntry(_ ref: PullRef, _ detail: PullDetail) -> MergeQueue.Entry {
        MergeQueue.Entry(
            ref: ref, detail: detail, settings: pilotSettings(for: ref),
            paused: feedback[ref.description]?.isPaused(Clock.now) == true, mode: pilot(for: ref).merge,
            selfReview: feedback[ref.description]?.selfReview, now: Clock.now,
            held: swarmPulls[ref.description]?.hold, viewer: github.viewer
        )
    }

    /// `M`: get it merged, cycled from the first target's (off → auto → heed). On also turns watching on, and runs
    /// the repo's queue; off turns GitHub's auto-merge off again where it is on.
    private func togglePilotMerge() {
        let refs = pilotTargets
        guard let first = refs.first else { return flash = noOpenPR }
        let mode = pilot(for: first).merge.next
        editPilot(refs) { pipeline in
            pipeline.merge = mode
            pipeline.mergeSet = true
            if mode != .off, !pipeline.watching {
                pipeline.watching = true
                pipeline.watchSet = true
            }
        }
        for ref in refs {
            logPilot(ref, .merge, "merge: \(mode.configName) (by you)")
        }
        flash = "merge \(mode.configName) on \(refs.count) PR\(refs.count == 1 ? "" : "s")"
        if mode == .off {
            let enabled = refs.filter { pullDetails[$0.description]?.autoMergeEnabled == true }
            guard !enabled.isEmpty, !isFixture else { return }
            Task {
                for ref in enabled {
                    if await (try? GitHub.disableAutoMerge(ref, caller: "pilot.merge")) != nil {
                        logPilot(ref, .autoMerge, "auto-merge off (merge turned off)")
                    }
                    fetchDetail(ref)
                }
            }
        } else {
            for repo in Set(refs.map(\.repo.slug)) {
                runMergeQueue(repo, why: "merge turned on")
            }
        }
    }

    /// `:merge.run [repo|all]`, `R` in the Watch view.
    private func runMergeCommand(_ argument: String?) {
        let queues = mergeQueues
        let repos: [String] = switch argument {
        case "all": queues.keys.sorted()
        case let name?:
            queues.keys.filter { $0 == name || $0.hasSuffix("/\(name)") }
        case nil:
            (mergeQueueShown ?? pilotTargets.first?.repo.slug).map { [$0] } ?? []
        }
        guard !repos.isEmpty else {
            return flash = queues.isEmpty ? "no merge queues: \(keyText(for: "pilot.merge")) turns get it merged on for a PR"
                : "no merge queue for \(argument ?? "this PR's repo")"
        }
        for repo in repos {
            runMergeQueue(repo, why: "asked")
        }
        flash = "running \(repos.count == 1 ? repos[0] : "\(repos.count) merge queues")"
    }

    /// `gM` / `:merge.queue [repo]`: the Watch view with a repo's queue in the center; again to go back to the PR.
    private func showMergeQueue(_ argument: String?) {
        let queues = mergeQueues
        let repo = argument.flatMap { name in queues.keys.first { $0 == name || $0.hasSuffix("/\(name)") } }
            ?? pilotTargets.first?.repo.slug ?? queues.keys.sorted().first
        reader = nil
        overlay = nil
        if view == .watch, argument == nil, mergeQueueShown != nil {
            mergeQueueShown = nil
            return
        }
        view = .watch
        guard let repo
        else { return flash = "no merge queues: \(keyText(for: "pilot.merge")) turns get it merged on for a PR" }
        mergeQueueShown = repo
        if queues[repo] == nil { flash = "\(repo) has no PRs with merge on" }
    }

    /// Queues whose time has come, on the sync tick.
    private func runDueMergeQueues() {
        let now = Clock.now
        for repo in mergeQueues.keys where (nextMergeRun(repo).map { $0 <= now } ?? false) {
            runMergeQueue(repo, why: "schedule")
        }
    }

    /// A PR that just turned green runs its queue, unless the queue ran in the last few minutes.
    private func mergeIfTurnedGreen(_ ref: PullRef, _ detail: PullDetail) {
        guard pilot(for: ref).merge != .off, detail.autoMergeEnabled != true, GreenVerdict.of(detail).isGreen,
              mergeRuns[ref.repo.slug]?.first.map({ Clock.now.timeIntervalSince($0.at) > 300 }) ?? true
        else { return }
        runMergeQueue(ref.repo.slug, why: "#\(ref.number) turned green")
    }

    /// One run of a repo's queue: fresh details for its PRs, the plan, the `gh` calls, a run log entry, and the
    /// pilot's log for each PR something happened to.
    func runMergeQueue(_ repo: String, why: String) {
        guard let refs = mergeQueues[repo], !mergeRunning.contains(repo) else { return }
        mergeRunning.insert(repo)
        Task {
            defer { mergeRunning.remove(repo) }
            var details: [PullRef: PullDetail] = [:]
            for ref in refs {
                if !isFixture, let detail = try? await GitHub.pullDetail(ref, caller: "mergeQueue.run") {
                    commit(.pullDetailFetched(detail))
                    PullTrustBook.shared.record(PullAuthorship(detail), for: ref)
                    details[ref] = detail
                } else if isFixture, let detail = pullDetails[ref.description] {
                    // The fake world has no gh. Live, a PR whose details could not be fetched sits this run out:
                    // who may merge it is decided on fresh details, never on ones cached before the rules changed.
                    details[ref] = detail
                }
            }
            // A swarm's PRs in its merge order, in the places they hold among the rest.
            let steps = MergeQueue.plan(details.map { mergeEntry($0.key, $0.value) }, order: swarmMergeOrder)
            var lines: [MergeRun.Line] = []
            var events: [PilotEvent] = []
            func record(_ ref: PullRef, _ kind: PilotEvent.Kind?, _ action: String, _ detail: String, ok: Bool = true) {
                lines.append(MergeRun.Line(ref: ref, action: action, detail: detail, ok: ok))
                if let kind { events.append(PilotEvent(
                    at: Clock.now,
                    ref: ref,
                    kind: kind,
                    text: "\(action): \(detail)"
                )) }
            }
            for step in steps {
                let ref = step.ref
                switch step.action {
                case let .enableAutoMerge(method):
                    do {
                        if !isFixture { try await GitHub.enableAutoMerge(ref, method: method, caller: "mergeQueue.run")
                        }
                        record(
                            ref,
                            .autoMerge,
                            "auto-merge on",
                            "\(method); GitHub merges once its requirements are met"
                        )
                    } catch {
                        record(ref, .held, "could not turn auto-merge on", "\(error)", ok: false)
                    }
                case let .disableAutoMerge(reason):
                    do {
                        if !isFixture { try await GitHub.disableAutoMerge(ref, caller: "mergeQueue.run") }
                        record(ref, .autoMerge, "auto-merge off", reason)
                    } catch {
                        record(ref, .held, "could not turn auto-merge off", "\(error)", ok: false)
                    }
                case .updateBranch:
                    do {
                        if !isFixture { try await GitHub.updateBranch(ref, caller: "mergeQueue.run") }
                        record(
                            ref,
                            .updated,
                            "brought up to date",
                            "merged \(details[ref]?.baseBranch ?? "the base") in"
                        )
                    } catch {
                        record(ref, .held, "could not update the branch", "\(error)", ok: false)
                    }
                case let .merge(method, admin):
                    await heedMerge(ref, method: method, admin: admin, details: details, record: record)
                case .selfReview:
                    guard let detail = details[ref] else { break }
                    let review = await runSelfReview(ref, detail)
                    guard review.approved else {
                        let what = review.summary.hasPrefix("not run:") ? "self-review not run"
                            : "self-review asked for changes"
                        record(ref, .held, what, review.summary)
                        break
                    }
                    record(ref, nil, "self-review approved", String(detail.headSHA.prefix(7)))
                    // Approved: the rules hold now, unless something else moved meanwhile.
                    if case let .merge(method, admin) = MergeQueue.action(for: mergeEntry(ref, detail)) {
                        await heedMerge(ref, method: method, admin: admin, details: details, record: record)
                    }
                case let .waiting(text):
                    record(ref, nil, "waiting", text)
                case let .hold(reason):
                    // Held for the same reason as last run: in the run log, not again in the activity.
                    let last = pilotLog.first { $0.ref == ref && $0.kind == .held }
                    record(ref, last?.text == "held: \(reason)" ? nil : .held, "held", reason)
                }
            }
            commit(.mergeRan(MergeRun(repo: repo, at: Clock.now, why: why, lines: lines)))
            if !events.isEmpty { commit(.pilotLogged(events)) }
            // What GitHub did with it shows on the next look.
            for ref in steps.map(\.ref) where !isFixture {
                fetchDetail(ref)
            }
        }
    }

    /// Merges a PR the heed rules hold for, on the head commit they were checked on, and says why on the PR.
    private func heedMerge(
        _ ref: PullRef, method: String, admin: Bool, details: [PullRef: PullDetail],
        record: (PullRef, PilotEvent.Kind?, String, String, Bool) -> Void
    ) async {
        guard let detail = details[ref] else { return }
        let verdict = HeedMerge.verdict(
            detail, settings: pilotSettings(for: ref), selfReview: feedback[ref.description]?.selfReview,
            now: Clock.now, viewer: github.viewer
        )
        let adminRetry: Bool
        switch HeedMerge.attempt(verdict, adminMerge: admin) {
        case let .hold(reason): return record(ref, .held, "held", reason, false)
        case let .merge(retry): adminRetry = retry
        }
        if isFixture { return record(ref, .merged, "merged", "\(method) (fixture: nothing merged)", true) }
        // Audit: Autopilot merges on the PR's author and the approvals on its head commit.
        let approvals = detail.reviews.filter { $0.state == "APPROVED" && $0.commit == detail.headSHA }
        let authors = [detail.author.map { ExternalText.Author(login: $0, trust: detail.authorTrust) }]
            .compactMap(\.self) + approvals.map { ExternalText.Author(login: $0.author, trust: $0.trust) }
        let why = verdict.rules.first { $0.name == "Reviewed after push" }?.detail ?? "every merge rule held"
        await withCause(
            .autopilot, "merge = \"heed\": every merge rule held · \(why)",
            session: sessions.first { $0.trackedPRs.contains(ref) }, authors: authors
        ) {
            await heedMergeCall(
                ref,
                method: method,
                detail: detail,
                verdict: verdict,
                adminRetry: adminRetry,
                record: record
            )
        }
    }

    private func heedMergeCall(
        _ ref: PullRef, method: String, detail: PullDetail, verdict: GreenVerdict, adminRetry: Bool,
        record: (PullRef, PilotEvent.Kind?, String, String, Bool) -> Void
    ) async {
        var used = method
        do {
            try await GitHub.merge(ref, method: method, head: detail.headSHA, caller: "heedMerge")
        } catch {
            guard adminRetry else { return record(ref, .held, "merge refused", "\(error)", false) }
            do {
                try await GitHub.merge(ref, method: method, head: detail.headSHA, admin: true, caller: "heedMerge")
                used = "\(method), --admin"
            } catch {
                return record(ref, .held, "merge refused, even with --admin", "\(error)", false)
            }
        }
        record(ref, .merged, "merged", "\(used): every merge rule held", true)
        try? await GitHub.comment(ref, body: HeedMerge.comment(verdict, method: used), caller: "heedMerge")
    }

    /// The `self_review` command's verdict on the PR's diff at its head commit, kept on the pipeline.
    private func runSelfReview(_ ref: PullRef, _ detail: PullDetail) async -> SelfReview {
        guard let command = pilotSettings(for: ref).selfReview else {
            return SelfReview(sha: detail.headSHA, approved: false, summary: "no self_review command", at: Clock.now)
        }
        let review: SelfReview = if isFixture {
            SelfReview(sha: detail.headSHA, approved: true, summary: "approved", at: Clock.now)
        } else {
            // The diff of the very commit the verdict is stamped with, which the merge then names.
            await SelfReview.review(
                detail, command: command, instructions: pilotSettings(for: ref).reviewInstructions, now: Clock.now
            ) { base, head in
                try await GitHub.compareDiff(ref.repo, base: base, head: head, caller: "pilot.selfReview")
            }
        }
        if var pipeline = feedback[ref.description] {
            pipeline.selfReview = review
            commit(.feedbackChanged(pipeline))
        }
        return review
    }

    // MARK: Diff overlay

    var currentDiffFile: FileDiff? { diffFiles.indices.contains(diffFileIndex) ? diffFiles[diffFileIndex] : nil }

    var diffRows: [DiffRow] { currentDiffFile?.rows ?? [] }

    private func toggleDiff() {
        pendingThreadJump = false
        diffThreadFocus = nil
        diffNote = nil
        diffSourceMenu = false
        diffCursor.clearSelection()
        leaveDiffVisual()
        if overlay == .diff {
            overlay = nil
            return
        }
        guard let session = currentSession else {
            flash = "no session"
            return
        }
        guard !session.isChat else { return flash = "a chat has no repo to diff" }
        overlay = .diff
        diffScreen = .list
        diffSource = .worktree
        loadDiff()
    }

    /// Diffs every worktree of the current session (cross-repo sessions show each repo's files), or its pull requests
    /// (`gh pr diff`), off the main actor.
    private func loadDiff() {
        guard let session = currentSession else { return }
        if diffSource != .worktree { return loadPullDiff(of: session) }
        let targets = worktrees.filter { session.owns($0) }
            .map { worktree in (worktree, repos.first { $0.repo == worktree.repo }?.defaultBranch ?? "main") }
        guard !targets.isEmpty, !isFixture else {
            diffTask?.cancel()
            diffLoad = .loaded(isFixture ? DiffContent(files: Fixtures.diff, commits: Fixtures.diffCommits) : .empty)
            if !isFixture { flash = "no worktree for \(session.branch) yet" }
            return
        }
        let scope = diffScope
        diffTask?.cancel()
        // A load replaced by this one may still finish: its token is no longer current, so it changes nothing.
        let token = diffLoad.start()
        diffTask = Task {
            var files: [FileDiff] = []
            for (worktree, base) in targets {
                if let diff = try? await Git.diff(at: worktree.path, scope: scope, base: base, repo: worktree.repo) {
                    files += diff
                }
            }
            let commits = await (try? Git.commits(at: targets[0].0.path, base: targets[0].1)) ?? []
            guard !Task.isCancelled else {
                diffLoad.abandon(token)
                return
            }
            guard diffLoad.finish(token, with: DiffContent(files: files, commits: commits)) else { return }
            diffCursor.reset(in: files)
            leaveDiffVisual()
        }
    }

    /// The open pull requests the session tracks, as last read: the scope menu's entries.
    var diffPulls: [PullRequest] {
        guard let session = currentSession else { return [] }
        return session.trackedPRs.compactMap { github.pull($0) ?? pullDetails[$0.description]?.summary }
    }

    /// The scope menu's entries: the worktree (with what changed in it), each open PR, all of them.
    var diffSourceOptions: [DiffSourceOption] {
        let summary = statusDiff.map { "\($0.filesText) · \($0.addedText) \($0.removedText)" }
            ?? "what the session changed"
        return DiffSources.options(worktreeSummary: summary, pulls: diffPulls)
    }

    /// The pull requests the current source covers.
    private func sourcePulls() -> [PullRef] {
        switch diffSource {
        case .worktree: []
        case let .pull(ref): [ref]
        case .allPulls: diffPulls.filter { $0.state == .open }.map(\.ref)
        }
    }

    /// `gh pr diff` for each pull request of the source; a fixture shows its own diff for the first.
    private func loadPullDiff(of _: Session) {
        let refs = sourcePulls()
        guard !refs.isEmpty else {
            diffTask?.cancel()
            diffLoad = .loaded(.empty)
            flash = "no open pull request to show"
            return
        }
        guard !isFixture else {
            diffTask?.cancel()
            var files = Fixtures.diff
            for index in files.indices {
                files[index].pull = refs[0].number
                files[index].repo = refs[0].repo
            }
            diffLoad = .loaded(DiffContent(files: files, commits: []))
            diffCursor.reset(in: files)
            jumpToFirstThread()
            return
        }
        diffTask?.cancel()
        let token = diffLoad.start()
        diffTask = Task {
            var files: [FileDiff] = []
            var failure: String?
            for ref in refs {
                do {
                    let text = try await GitHub.diff(ref, caller: "diff.pull")
                    var parsed = DiffParser.parse(text, repo: ref.repo)
                    for index in parsed.indices {
                        parsed[index].pull = ref.number
                    }
                    files += parsed
                } catch {
                    failure = "\(error)"
                }
            }
            guard !Task.isCancelled else {
                diffLoad.abandon(token)
                return
            }
            if let failure, files.isEmpty { post("gh pr diff failed: \(failure)", severity: .error, source: "diff") }
            guard diffLoad.finish(token, with: DiffContent(files: files, commits: [])) else { return }
            diffCursor.reset(in: files)
            leaveDiffVisual()
            jumpToFirstThread()
        }
    }

    private func jumpHunk(by delta: Int) {
        guard !diffShowsList else { return }
        let rows = diffRows
        let headers = rows.indices.filter { if case .header = rows[$0] { true } else { false } }
        guard !headers.isEmpty else { return }
        if delta > 0 {
            if let next = headers.first(where: { $0 > diffRow }) {
                diffCursor.moveTo(row: next, in: diffFiles)
            } else {
                moveDiffFile(by: 1)
            }
        } else if let previous = headers.last(where: { $0 < diffRow }) {
            diffCursor.moveTo(row: previous, in: diffFiles)
        }
    }

    /// ⎋ or Back on a file's screen (narrow windows): the list again, with the cursor still on that file.
    private func diffBackToList() {
        guard overlay == .diff else { return }
        diffNote = nil
        diffCursor.clearSelection()
        leaveDiffVisual()
        diffScreen = .list
    }

    private func moveDiffFile(by delta: Int) {
        diffCursor.moveFile(by: delta, in: diffFiles)
        leaveDiffVisual()
    }

    /// A selection that is gone takes VISUAL with it, as ⎋ would.
    private func leaveDiffVisual() {
        guard overlay == .diff, mode == .visual, diffCursor.selection == nil else { return }
        engine.enter(.normal)
        modeChanged(from: .visual)
    }

    /// A drag or a click on a hunk's header selects lines: VISUAL, as `v` would start it.
    private func enterDiffVisual() {
        guard mode != .visual else { return }
        let before = engine.mode
        engine.enter(.visual)
        modeChanged(from: before)
    }

    private func cycleDiffScope(by delta: Int) {
        guard diffSource == .worktree
        else { return flash = "a pull request has one diff; \(sourceKeyHint) changes source" }
        let cycle = DiffScope.cycle
        let index = cycle.firstIndex(of: diffScope) ?? 0
        diffScope = cycle[((index + delta) % cycle.count + cycle.count) % cycle.count]
        loadDiff()
    }

    private func cycleDiffCommit(_ argument: String? = nil) {
        guard !diffCommits.isEmpty else {
            flash = "no commits on this branch yet"
            return
        }
        if let argument {
            // A click on a commit in the list: that one, or `all` for the whole branch.
            if argument == "all" {
                diffScope = .all
            } else if let commit = diffCommits.first(where: { $0.sha.hasPrefix(argument) }) {
                diffScope = .commit(commit.sha)
            } else {
                return flash = "no commit \(argument) on this branch"
            }
            return loadDiff()
        }
        if case let .commit(sha) = diffScope, let index = diffCommits.firstIndex(where: { $0.sha == sha }),
           index + 1 < diffCommits.count
        {
            diffScope = .commit(diffCommits[index + 1].sha)
        } else if case .commit = diffScope {
            diffScope = .all
        } else {
            diffScope = .commit(diffCommits[0].sha)
        }
        loadDiff()
    }

    /// The file line under the cursor (the new side, else the old side), or the selection's first.
    private var diffLocation: (path: String, line: Int)? {
        guard let file = currentDiffFile else { return nil }
        return (file.path, diffCursor.lines(in: file)?.lowerBound ?? file.line(at: diffRow) ?? 1)
    }

    private func copyDiffLocation() {
        guard let file = currentDiffFile else { return }
        let location = diffCursor.location(in: file)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(location, forType: .string)
        flash = "copied \(location)"
    }

    private func worktreePath(for file: FileDiff) -> String? {
        guard let session = currentSession else { return nil }
        return worktrees.first { session.owns($0) && $0.repo == (file.repo ?? session.repos.first) }?.path
    }

    private func openDiffFile() {
        guard let file = currentDiffFile, let root = worktreePath(for: file) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: root).appendingPathComponent(file.path))
    }

    /// `a`: the comment box under the hunk under the cursor (unified view: under the cursor's row), or under the
    /// selected lines, on the first of them.
    private func openDiffNote() {
        guard diffNote == nil, let file = currentDiffFile, let location = diffLocation, currentSession != nil
        else { return }
        let hunk = diffCursor.hunk(in: file) ?? 0
        guard file.hunks.indices.contains(hunk) else { return }
        let lines = diffCursor.lines(in: file)
        diffNote = HunkNoteDraft(
            fileID: file.id, hunk: hunk, row: diffCursor.noteRow, path: location.path, line: location.line,
            repo: file.repo, lineEnd: lines?.upperBound, pull: pullRef(of: file),
            rows: diffCursor.selection ?? diffCursor.row ... diffCursor.row
        )
        // The box has the keyboard now; the selection has done its job.
        diffCursor.clearSelection()
        leaveDiffVisual()
    }

    private func typeDiffNote(_ stroke: KeyStroke) {
        guard var draft = diffNote else { return }
        if stroke == KeyStroke("v", .command), let text = NSPasteboard.general.string(forType: .string) {
            draft.paste(text)
            diffNote = draft
            return
        }
        switch draft.handle(stroke) {
        case .handled: diffNote = draft
        case .cancel: diffNote = nil
        case let .queue(send):
            diffNote = nil
            queueNote(draft, send: send)
        }
    }

    /// Where a note on `repo` goes: the open PR the session tracks there, else the session's own queue.
    func noteTarget(repo: Repo?) -> PullRef? {
        guard let session = currentSession else { return nil }
        return SessionNotes.pull(for: repo ?? session.repos.first, in: session) { (pullState($0) ?? .open) == .open }
    }

    /// The queued notes and feedback the comment box counts: of the PR it joins, or the session's own.
    func queuedNotes(repo: Repo?) -> Int {
        if let ref = noteTarget(repo: repo) { return feedback[ref.description]?.count(.queued) ?? 0 }
        return currentSession?.notes.count { $0.status == .queued } ?? 0
    }

    /// Where a queued note will be sent, as the comment box says it.
    func noteDestination(repo: Repo?) -> String {
        guard let session = currentSession else { return "" }
        let name = session.worktreeName
        let owner = name.hasSuffix("s") ? "\(name)'" : "\(name)'s"
        if let ref = noteTarget(repo: repo), pilotSettings(for: ref).runIn != .session {
            return "joins #\(ref.number)'s feedback, sent to a run of its own"
        }
        return "goes to \(owner) \(session.agent)"
    }

    /// Every note on the current session not yet sent: its own and those in its PRs' pipelines.
    var sessionNotes: [FeedbackItem] {
        guard let session = currentSession else { return [] }
        let pipelines = session.trackedPRs.flatMap { feedback[$0.description]?.items ?? [] }
        return (session.notes + pipelines).filter { $0.noteLocation != nil }
    }

    private func queueNote(_ draft: HunkNoteDraft, send: Bool) {
        if draft.target == .prComment { return postReviewComment(draft) }
        guard currentSession != nil, let file = diffFiles.first(where: { $0.id == draft.fileID }),
              file.hunks.indices.contains(draft.hunk)
        else { return }
        if let old = draft.replacing { removeDiffNote(old) }
        guard var session = currentSession else { return }
        let lines = file.hunks[draft.hunk].lines
        let focus = lines.firstIndex { $0.newNumber == draft.line }
        let item = FeedbackItem.note(
            draft.text, path: draft.path, line: draft.line, lineEnd: draft.lineEnd, repo: draft.repo, lines: lines,
            focus: focus
        )
        if let ref = noteTarget(repo: draft.repo) {
            var pipeline = feedback[ref.description] ?? PullFeedback(ref: ref)
            pipeline.items.append(item)
            commit(.feedbackChanged(pipeline))
            flash = "queued with #\(ref.number)'s feedback (\(pipeline.count(.queued)) queued)"
            // Get it green on Auto sends it like any other queued item; ⌘↩ sends it now either way.
            if send || pipeline.autoFeed == .auto { deliver(ref, explicit: send) }
        } else {
            session.notes.append(item)
            commit(.sessionUpserted(session))
            let queued = session.notes.count { $0.status == .queued }
            flash = "queued for \(session.agent) (\(queued) queued; \(keyText(for: "diff.send", in: "diff")) sends them)"
            if send { deliverNotes(session.id, explicit: true) }
        }
    }

    // MARK: Notes in the modal

    /// The pull request a file of the diff is from, when the source is a PR's.
    private func pullRef(of file: FileDiff) -> PullRef? {
        guard let number = file.pull, let repo = file.repo else { return nil }
        return PullRef(repo: repo, number: number)
    }

    /// What the batch holds: the notes you wrote and the review threads you picked, not sent yet.
    var sessionBatch: [FeedbackItem] {
        guard let session = currentSession else { return [] }
        let pipelines = session.trackedPRs.flatMap { feedback[$0.description]?.items ?? [] }
        return (session.notes + pipelines).filter(\.isInBatch)
    }

    /// The header counts the batch and "Send N to the agent" delivers it.
    var batchCount: Int { sessionBatch.count }

    /// The cards of the current file: its notes (queued and sent) and the review comments posted on it.
    var diffCards: [Int: [NoteCard]] {
        currentDiffFile?.noteCards(sessionNotes, posted: postedComments) ?? [:]
    }

    /// The gutter's + on a line: the cursor goes there and the composer opens under it. A drag from it over more lines
    /// ends in `endRow`: the composer opens under the last, naming the range.
    func composeDiffNote(row: Int, to endRow: Int? = nil) {
        guard clicksReachLists, overlay == .diff, diffNote == nil else { return }
        clickedOutsideTerminal()
        if let endRow, endRow != row {
            dragDiff(from: row, to: endRow)
        } else {
            diffCursor.moveTo(file: diffFileIndex, row: row, in: diffFiles)
        }
        openDiffNote()
    }

    enum DiffNoteButton { case cancel, addToBatch, sendNow }

    /// A button of the composer, pressed as its key is: Cancel ⎋, Add to batch ↩, Send now ⌘↩.
    func pressDiffNote(_ button: DiffNoteButton) {
        guard diffNote != nil else { return }
        switch button {
        case .cancel: typeDiffNote(.escape)
        case .addToBatch: typeDiffNote(KeyStroke("CR"))
        case .sendNow: typeDiffNote(KeyStroke("CR", .command))
        }
    }

    /// The composer's To the agent / PR comment choice.
    func chooseNoteTarget(_ target: NoteTarget) {
        guard var draft = diffNote, draft.canPostToPR || target == .agent else { return }
        draft.target = target
        diffNote = draft
    }

    /// Edit on a queued note's card: its words back in the composer, replacing it once added.
    private func editDiffNote(_ id: String?) {
        guard diffNote == nil, let id, let file = currentDiffFile,
              let note = sessionNotes.first(where: { $0.id == id }), note.isQueuedNote,
              case let .note(path, line, repo) = note.kind
        else { return }
        let last = max(note.lineEnd ?? line, line)
        let row = file.row(forNewLine: last) ?? 0
        let rows = file.rows
        let hunk = rows.indices.contains(row) ? rows[row].hunk : 0
        diffNote = HunkNoteDraft(
            fileID: file.id, hunk: hunk, row: row, path: path, line: line, repo: repo, lineEnd: note.lineEnd,
            pull: pullRef(of: file), rows: row ... row, text: note.text.display, replacing: id
        )
    }

    /// Remove on a queued note's card.
    private func removeDiffNote(_ id: String?) {
        guard let id, var session = currentSession else { return }
        if session.notes.contains(where: { $0.id == id && $0.isQueuedNote }) {
            session.notes.removeAll { $0.id == id }
            commit(.sessionUpserted(session))
            return
        }
        for ref in session.trackedPRs {
            guard var pipeline = feedback[ref.description],
                  pipeline.items.contains(where: { $0.id == id && $0.isQueuedNote })
            else { continue }
            pipeline.items.removeAll { $0.id == id }
            commit(.feedbackChanged(pipeline))
            return
        }
    }

    /// "Send N to the agent": the session's own queued notes, and those queued with each PR's feedback, each as one
    /// message with file, lines and text (`SessionNotes.prompt`, `PullFeedback.prompt`).
    private func sendQueuedNotes() {
        guard let session = currentSession else { return }
        var sending = false
        if session.notes.contains(where: \.isQueuedNote) {
            deliverNotes(session.id, explicit: true)
            sending = true
        }
        for ref in session.trackedPRs
            where feedback[ref.description].map({ $0.items.contains(where: \.isInBatch) }) ?? false
        {
            deliver(ref, explicit: true)
            sending = true
        }
        if !sending { flash = "nothing in the batch yet (space picks a review thread, a adds a note)" }
    }

    /// A PR comment: a review comment on GitHub, on the lines the composer was over. Posts one comment, as you.
    private func postReviewComment(_ draft: HunkNoteDraft) {
        guard let ref = draft.pull, let file = diffFiles.first(where: { $0.id == draft.fileID }),
              let rows = draft.rows, let span = file.commentSpan(rows: rows)
        else {
            diffNote = draft
            return post("a PR comment needs a line of the diff", severity: .warn, source: "diff")
        }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        func posted(_ url: String?) {
            postedComments.append(PostedComment(
                pull: ref, path: draft.path, line: span.start, lineEnd: span.isRange ? span.end : nil, text: text,
                url: url
            ))
            post("posted to #\(ref.number)", severity: .info, source: "diff")
        }
        guard !isFixture else { return posted(nil) }
        Task { @MainActor in
            do {
                let url = try await GitHub.postReviewComment(
                    ref,
                    path: draft.path,
                    span: span,
                    body: text,
                    caller: "diff.comment"
                )
                posted(url)
            } catch {
                // What you wrote is not lost: the composer comes back with it.
                if diffNote == nil { diffNote = draft }
                post("could not post to #\(ref.number): \(error)", severity: .error, source: "diff")
            }
        }
    }

    // MARK: Review threads in the modal

    /// The pull requests the modal's source covers, as the header counts their threads.
    private var threadPulls: [PullRef] { overlay == .diff ? sourcePulls() : [] }

    /// A PR's review threads, as last fetched.
    private func threads(of ref: PullRef) -> [ReviewThread] { pullDetails[ref.description]?.threads ?? [] }

    /// The threads of the PR a file is from, placed under its rows (or under the file).
    func diffThreadLayout(for file: FileDiff) -> ThreadCards.Layout {
        guard let ref = pullRef(of: file) else { return ThreadCards.Layout() }
        return ThreadCards.layout(for: file, threads: threads(of: ref), pipeline: feedback[ref.description])
    }

    /// Open threads (unresolved on GitHub) and how many of them are picked, over the PRs the modal shows.
    var diffThreadCounts: (open: Int, picked: Int) {
        threadPulls.reduce((open: 0, picked: 0)) { total, ref in
            let counts = ThreadCards.counts(threads: threads(of: ref), pipeline: feedback[ref.description])
            return (total.open + counts.open, total.picked + counts.picked)
        }
    }

    /// The PR comment glyph and `go` land here: the modal on one PR, the cursor on its first open thread once the diff
    /// and the PR have both arrived.
    func openDiffThreads(_ ref: PullRef?) {
        guard let ref else { return }
        guard let session = sessions.first(where: { $0.trackedPRs.contains(ref) }) else {
            return flash = "no session tracks \(ref)"
        }
        guard !session.isChat else { return }
        if currentSession?.id != session.id || view != .sessions {
            view = .sessions
            select(sessionID: session.id)
        }
        reader = nil
        issueReader = nil
        diffNote = nil
        diffSourceMenu = false
        diffCursor.clearSelection()
        leaveDiffVisual()
        diffSource = .pull(ref)
        diffScope = .all
        diffThreadFocus = nil
        pendingThreadJump = true
        overlay = .diff
        // A thread is in a file: go to it, not to the list.
        diffScreen = .file
        fetchDetail(ref)
        loadDiff()
    }

    /// Once both the diff and the PR's threads are here, goes to the first open thread, once.
    func jumpToFirstThread() {
        guard pendingThreadJump, let ref = diffPull, pullDetails[ref.description] != nil, !diffFiles.isEmpty,
              !diffLoading
        else { return }
        pendingThreadJump = false
        let found = ThreadCards.locations(
            files: diffFiles, threads: threads(of: ref), pipeline: feedback[ref.description]
        )
        if let first = found.first { moveToThread(first) }
    }

    private func moveToThread(_ place: ThreadCards.Location) {
        diffCursor.moveTo(file: place.file, row: place.row ?? 0, in: diffFiles)
        diffThreadFocus = place.id
    }

    /// `]t`, `[t`: the next or previous open thread of the PR.
    private func stepDiffThread(by delta: Int) {
        guard let ref = diffPull
        else { return flash = "review threads belong to a pull request (\(sourceKeyHint) picks one)" }
        let found = ThreadCards.locations(
            files: diffFiles, threads: threads(of: ref), pipeline: feedback[ref.description]
        )
        guard let place = ThreadCards.step(from: (diffFileIndex, diffRow), by: delta, in: found) else {
            return flash = "no open review threads"
        }
        moveToThread(place)
    }

    /// The thread Space and `x` act on, or the one a card's button names.
    private func threadToChange(_ id: String?) -> (ref: PullRef, id: String)? {
        guard let file = currentDiffFile, let ref = pullRef(of: file) else {
            flash = "review threads belong to a pull request"
            return nil
        }
        if let id { return (ref, id) }
        let layout = diffThreadLayout(for: file)
        guard let card = ThreadCards.target(in: layout, row: diffRow, focus: diffThreadFocus) else {
            flash = "no review thread here (\(keyText(for: "diff.thread.next", in: "diff")) finds one)"
            return nil
        }
        return (ref, card.id)
    }

    /// Space picks the thread for the agent (again takes it back); `x` skips it. Neither sends: "Send N to the agent"
    /// does, and a bot's comment is only ever sent by that explicit action.
    private func changeDiffThread(_ id: String?, pick: Bool) {
        guard let (ref, thread) = threadToChange(id) else { return }
        var pipeline = feedback[ref.description] ?? PullFeedback(ref: ref)
        let changed = pick ? pipeline.pick(thread) : pipeline.skip(thread)
        guard changed else { return flash = "that thread is already sent or resolved" }
        diffThreadFocus = thread
        commit(.feedbackChanged(pipeline))
    }

    // MARK: Sources and scope

    private var sourceKeyHint: String { keyText(for: "diff.source.next", in: "diff") }

    /// A click on the scope bar: that worktree scope (a pull request has one diff, so it goes back to the worktree).
    private func chooseDiffScope(_ name: String?) {
        guard let name, let scope = DiffScope(argument: name) else { return }
        let fromPull = diffSource != .worktree
        if fromPull {
            diffSource = .worktree
            diffNote = nil
        }
        guard scope != diffScope || fromPull else { return }
        diffScope = scope
        loadDiff()
    }

    private func chooseDiffSource(_ argument: String?) {
        guard let argument, let source = DiffSource(argument: argument) else { return }
        setDiffSource(source)
    }

    private func stepDiffSource(by delta: Int) {
        setDiffSource(DiffSources.step(from: diffSource, by: delta, in: diffSourceOptions))
    }

    private func setDiffSource(_ source: DiffSource) {
        diffSourceMenu = false
        guard source != diffSource else { return }
        diffSource = source
        pendingThreadJump = false
        diffThreadFocus = nil
        diffNote = nil
        diffCursor.clearSelection()
        leaveDiffVisual()
        if source != .worktree { diffScope = .all }
        loadDiff()
    }

    /// The session's own queued notes, typed into its agent once it is idle and you have left it alone (as
    /// `run_in = "session"` does for a PR's feedback).
    private func deliverNotes(_ id: String, explicit: Bool) {
        guard var session = sessions.first(where: { $0.id == id }), let prompt = SessionNotes.prompt(session.notes)
        else {
            pendingNotes.remove(id)
            if explicit { flash = "nothing queued (space queues a note)" }
            return
        }
        guard !isFixture else {
            if tutor != nil {
                SessionNotes.markSent(&session.notes)
                commit(.sessionUpserted(session))
                flash = "sent (tutor: nothing was typed)"
            } else {
                flash = "fixture: no IO"
            }
            return
        }
        guard let layout = layouts[session.id], let (_, paneID) = agentPane(in: layout) else {
            pendingNotes.remove(id)
            if explicit { flash = "\(session.title) has no agent pane to send to" }
            return
        }
        // You asked for these: they wait out a short typing grace, not the five minutes auto-feed does. Through the
        // agent's channel when it has one (`sendToAgent`); one delivery at a time.
        let key = "notes:\(id)"
        guard sending.insert(key).inserted else { return }
        let count = session.notes.count { $0.status == .queued }
        Task { @MainActor in
            defer { self.sending.remove(key) }
            let outcome = await self.sendToAgent(
                prompt, pane: paneID, state: session.state.state, lastTyped: self.lastTyped[id], typingGrace: 20
            )
            guard outcome.sent else {
                self.pendingNotes.insert(id)
                if explicit { self.flash = "waiting: \(outcome.why ?? "not sent"); it goes once the agent is idle" }
                return
            }
            self.pendingNotes.remove(id)
            guard var session = self.sessions.first(where: { $0.id == id }) else { return }
            SessionNotes.markSent(&session.notes)
            let words = "sent \(count) note\(count == 1 ? "" : "s") to \(outcome.target(session.agent))"
            session.record(words)
            self.commit(.sessionUpserted(session))
            self.flash = words
        }
    }

    /// Types a question about the hunk into the agent's pane, unsent, and switches to INSERT there to finish it.
    private func askAboutHunk() {
        guard let file = currentDiffFile, let session = currentSession, let layout = layouts[session.id],
              let (tabIndex, paneID) = agentPane(in: layout)
        else { return }
        // Your question on the session's own diff.
        TerminalSurfaces.shared.typeText(.owner(diffCursor.question(in: file)), paneID: paneID)
        diffCursor.clearSelection()
        overlay = nil
        updateLayout { $0.activeTab = tabIndex }
        updateTab { $0.focused = paneID }
        engine.enter(.insert)
        terminalFocusRequest += 1
    }

    // MARK: Filter

    /// `/` in any list view: typing goes to the status bar until ↩ (keep) or ⎋ (clear).
    private func startFilter() {
        guard overlay == nil, reader == nil, issueReader == nil else { return }
        filtering = true
    }

    func clearFilter(_ view: AppView) {
        filters[view] = nil
        resetCursor(view)
    }

    /// The filter bar changed `view`'s filter (a token added or dropped): the cursor goes back to the first match.
    func setFilterText(_ view: AppView, _ text: String) {
        guard text != filter(for: view) else { return }
        filters[view] = text.isEmpty ? nil : text
        resetCursor(view)
    }

    private func typeFilter(_ stroke: KeyStroke) {
        var input = filterCaret
        switch stroke {
        case .escape:
            // ⎋ closes the list first when something is typed; a second one clears the filter. On an empty field
            // there is nothing to clear, so it closes the filter as it always did.
            if !input.isEmpty, filterSuggestions != nil {
                filterListClosed = true
                return
            }
            input.set("")
            filtering = false
        case KeyStroke("CR"):
            rememberFilterPicks(input.text)
            filtering = false
        // ⇥ accepts the line chosen in the list (a field, or a value that exists in the view); with no list it
        // completes the word being typed as it always did.
        case KeyStroke("Tab"):
            if let picked = acceptedFilter(input.text) {
                input.set(picked)
            } else {
                guard let completed = completeFilter(input.text) else { return }
                input.set(completed)
            }
        // ↑ ↓ choose in the list; with none they do nothing in the field.
        case KeyStroke("Down"), KeyStroke("n", .control):
            moveFilterChoice(1, text: input.text)
            return
        case KeyStroke("Up"), KeyStroke("p", .control):
            moveFilterChoice(-1, text: input.text)
            return
        // ⌫ in an empty word takes the token before it off, whole.
        case KeyStroke("BS") where input.cursor == input.text.count && removingLastFilterToken(input.text) != nil:
            input.set(removingLastFilterToken(input.text) ?? input.text)
        case KeyStroke("BS") where input.isEmpty:
            filtering = false
        default:
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return }
            guard input.handle(stroke) else { return }
        }
        filterInput = input
        let text = input.text
        guard text != filter(for: view) else { return }
        filters[view] = text.isEmpty ? nil : text
        filterChoice = 0
        filterListClosed = false
        resetCursor(view)
    }

    /// The `/` filter being typed, with its cursor.
    private var filterInput = EditableText()
    /// The line of the completion list `⇥` takes.
    var filterChoice = 0
    /// ⎋ closed the list; typing opens it again.
    var filterListClosed = false
    /// What was picked in a filter before, newest first, as `field:value`: it ranks the list, it never adds to it.
    var filterRecent: [String] = []

    /// The current view's filter with its cursor: where it was while the filter is what was typed, else at its end.
    var filterCaret: EditableText {
        let text = filter(for: view)
        return filterInput.text == text ? filterInput : EditableText(text)
    }

    /// ⌘V while filtering: into the filter, at its cursor, on one line.
    private func pasteFilter(_ text: String) {
        var input = filterCaret
        input.paste(text.replacingOccurrences(of: "\n", with: " "))
        filterInput = input
        guard input.text != filter(for: view) else { return }
        filters[view] = input.text.isEmpty ? nil : input.text
        resetCursor(view)
    }

    private func resetCursor(_ view: AppView) {
        switch view {
        case .sessions: cursor = 0
        case .history: historyBrowser.setCursor(0)
        case .log: callLog.setCursor(0)
        case .ledger: ledger.setCursor(0)
        case .dashboard: dashboard.setCursor(0)
        case .mindmap: mindmap.setCursor(0)
        case .standup: standup.setCursor(0)
        case .telemetry: telemetry.setCursor(0)
        case .audit: audit.setCursor(0)
        case .trace: break
        case .goals: goals.setCursor(0)
        case .recall: recallUI.cursor = 0
        case .repos: repoCursor = 0
        case .notes: howWeWork.cursor = 0
        case .browse, .prs, .watch: itemCursor[view] = 0
        case .autopilot: autopilotBrowser.setCard(0)
        case .autopilotWhere: autopilotBrowser.setRow(0, rows: autopilotRowCount)
        case .autopilotRepo: autopilotBrowser.setRepoRow(0)
        case .autopilotDone: autopilotBrowser.setDoneCursor(0, count: autopilotDoneLines.count)
        }
    }

    /// How many rows the current view's filter leaves.
    var filterMatches: Int {
        switch view {
        case .sessions: list.ordered.count
        case .history: historyRows.count
        case .log: callLog.rows.count
        case .ledger: ledger.rows.count
        case .dashboard: dashboard.board.shipped.count
        case .mindmap: mindmap.siblings.count
        case .standup: standup.rows.count
        case .telemetry: telemetry.board.rows.count
        case .audit: audit.currentCount
        case .trace: telemetry.trace?.turns.count ?? 0
        case .goals: goals.rows.count
        case .recall: recallUI.rowCount
        case .repos: worktreeRows.count
        case .notes: notesPage?.count ?? 0
        case .browse, .prs, .watch: itemIDs(view).count
        case .autopilot: Capability.allCases.count
        case .autopilotWhere: autopilotRowCount
        case .autopilotRepo: AutopilotRepoTab.capabilities.count
        case .autopilotDone: autopilotDoneLines.count
        }
    }

    // MARK: Start work

    /// The global shortcut: Start work in a panel over whatever app is in front. Pressing it again brings the panel
    /// back; a dialog already open in the main window moves to the panel.
    func openStandaloneStartWork() {
        guard confirmation == nil, importPicker == nil, agentImport == nil else { return }
        if startWork == nil {
            // Called from another app: what heed's cursor is on says nothing about this work.
            openStartWork(prompt: "", fromCursor: false)
        }
        startWorkSession?.presentation = .standalone
        StartWorkPanelController.shared.show(model: self)
    }

    /// Clicking away from the panel cancels it, like Spotlight; a start in progress keeps it open.
    func standaloneClickedAway() {
        guard startWorkStandalone, !startingWork else { return }
        startWork = nil
    }

    func openStartWork(
        prompt: String, fromCursor: Bool = true, chat: Bool = false, promotion: Promotion? = nil,
        context given: StartContext? = nil, repos chosen: [String] = [], external: ExternalWork? = nil,
        externalEntry: ExternalGate.Entry = .browseStart
    ) {
        startWorkSession?.clearFailure()
        let context = given ?? (fromCursor ? startContext : nil)
        if view == .history { view = .sessions }
        var form = StartWorkForm(
            repos: repos, lastWorked: StartWork.lastWorked(sessions: sessions, closed: history), context: context,
            settings: settings, prompt: prompt, integration: integration, hostIntegrations: hostIntegrations(),
            hosts: config.hosts.keys.sorted(), chat: chat, promotion: promotion, takenBranches: takenBranches
        )
        form.catalogs = settings.agents.reduce(into: [:]) { $0[$1.name] = modelCatalog($1.name) }
        if promotion != nil {
            form.instructions = repos.reduce(into: [:]) { result, record in
                let text = config.pilot.resolve(record.repo).startInstructions
                if !text.isEmpty { result[record.repo.slug] = text }
            }
        }
        form.knownSlugs = knownRepoSlugs
        form.cloneRoot = cloneRoot(.local)
        form.external = external
        form.externalEntry = externalEntry
        // Several repos for one session (Browse): the first is primary, the form keeps them all.
        if !chosen.isEmpty { form.choose(repos: chosen) }
        startWork = form
        prepareStartWorkSmarts()
        prepareStartWorkSize()
        adviseStartWork()
    }

    /// Branch names in use per repo slug, so Start work's guessed name never clashes: worktrees' and sessions'.
    private var takenBranches: [String: Set<String>] {
        var taken: [String: Set<String>] = [:]
        for worktree in worktrees {
            if let branch = worktree.branch { taken[worktree.repo.slug, default: []].insert(branch) }
        }
        for session in sessions {
            for repo in session.repos {
                taken[repo.slug, default: []].formUnion(session.branches)
            }
        }
        return taken
    }

    /// `chat.promote`: Start work for the chat's conversation, once its transcript and files are read (off the main
    /// actor). The chat closes when the new session starts.
    private func promoteChat() {
        guard let session = currentSession else { return flash = "no chat to promote" }
        guard session.isChat else { return flash = "\(session.title) is work already; :promote turns a chat into work" }
        if tutor != nil || isFixture {
            return openStartWork(prompt: session.prompt, fromCursor: false, promotion: Self.fixturePromotion(session))
        }
        Task {
            let promotion = await Self.promotion(for: session)
            openStartWork(prompt: session.prompt, fromCursor: false, promotion: promotion)
        }
    }

    /// What the cursor is on, as a hint for Start work's repo: the session, worktree, history entry, or the items
    /// `s` would start from (else the one under the cursor).
    private var startContext: StartContext? {
        func items(_ found: [(repo: Repo, label: String)]) -> StartContext? {
            guard let first = found.first else { return nil }
            var ids: [String] = []
            for item in found where !ids.contains(item.repo.slug) {
                ids.append(item.repo.slug)
            }
            return StartContext(repos: ids, label: found.count == 1 ? first.label : "\(found.count) items")
        }
        switch view {
        case .sessions:
            return currentSession.map { session in
                StartContext(
                    repos: session.repos.map { StartContext.id($0, session.location) }, label: session.worktreeName
                )
            }
        case .notes:
            return notesRepo.map { StartContext(repos: [StartContext.id($0, .local)], label: "how we work") }
        case .repos:
            guard worktreeRows.indices.contains(repoCursor) else { return nil }
            let row = worktreeRows[repoCursor]
            return StartContext(
                repos: [StartContext.id(row.repo, row.location)], label: row.branch ?? row.repo.name
            )
        case .history:
            return selectedHistory.map { entry in
                StartContext(
                    repos: entry.session.repos.map { StartContext.id($0, entry.session.location) },
                    label: entry.session.worktreeName
                )
            }
        case .log, .ledger, .dashboard, .mindmap, .standup, .telemetry, .audit, .trace, .goals, .autopilot,
             .autopilotDone, .recall:
            return nil
        case .autopilotWhere, .autopilotRepo:
            return (view == .autopilotRepo ? autopilotRepoShown : autopilotWhereRepo).map { repo in
                StartContext(repos: [StartContext.id(repo, .local)], label: repo.name)
            }
        case .browse:
            let ids = Set(actionIDs(.browse))
            return items(browse.rows.filter { ids.contains($0.id) }.map { ($0.repo, "\($0.repo.name)#\($0.number)") })
        case .prs:
            let ids = Set(actionIDs(.prs))
            return items(pullRows.filter { ids.contains($0.id) }.map {
                ($0.ref.repo, "\($0.ref.repo.name)#\($0.ref.number)")
            })
        case .watch:
            let ids = Set(actionIDs(.watch))
            return items(pilotRows.filter { ids.contains($0.id) }.map {
                ($0.ref.repo, "\($0.ref.repo.name)#\($0.ref.number)")
            })
        }
    }

    /// Hook file paths on each host that answers, so work started there points its agents at them.
    private func hostIntegrations() -> [String: IntegrationFiles] {
        var result: [String: IntegrationFiles] = [:]
        for host in config.hosts.keys {
            result[host] = hostAgentFiles(host)?.integration
        }
        return result
    }

    func handleStartWork(_ stroke: KeyStroke) {
        guard var form = startWork else { return }
        if stroke == KeyStroke("v", .command), let text = NSPasteboard.general.string(forType: .string) {
            form.paste(text)
            startWork = form
            lookUpStartWorkLinks()
            return
        }
        switch form.handle(stroke) {
        case .handled, .ignored:
            startWork = form
            lookUpStartWorkEntry()
            lookUpStartWorkLinks()
        case .cancel:
            startWork = nil
        case let .start(plan):
            startWork = form
            proceed(plan)
        case let .goal(goal):
            startWork = nil
            makeGoal(goal)
        }
    }

    /// Starts the dialog's plan: the typed repos cloned first, if any.
    func proceed(_ plan: StartWorkPlan) {
        // The PRs and issues the prompt links hold the setup back when someone heed does not trust wrote them, or
        // heed cannot tell (`ExternalGate.startWorkLinks`): the form said so already when it had read them; what it had
        // not is read now, for a few seconds at most.
        let links = PromptLink.links(in: plan.prompt)
        guard !links.isEmpty, plan.chat == nil, !isFixture, tutor == nil else { return begin(plan) }
        let context = externalGateContext
        let subjects = ExternalGate.subjects(for: links, known: linkFacts)
        guard subjects.contains(where: { $0.facts == nil }) else { return begin(linked(plan, subjects, context)) }
        flash = "reading who wrote the linked work…"
        Task {
            let resolved = await ExternalGate.resolve(subjects, context: context)
            for subject in resolved where subject.facts != nil {
                linkFacts[subject.id] = subject
            }
            begin(linked(plan, resolved, context))
        }
    }

    /// The plan with what its links hold back: the work they name, and heed's notes in its prompt for the agent.
    private func linked(
        _ plan: StartWorkPlan, _ subjects: [ExternalGate.Subject], _ context: ExternalGate.Context
    ) -> StartWorkPlan {
        let outcome = ExternalGate.decide(subjects, entry: .startWorkLinks, context: context)
        guard outcome.holdsBack else { return plan }
        var plan = plan
        if plan.external == nil {
            let places = subjects.filter { outcome.externals[$0.id] != nil }.map(\.place) + outcome.unresolved
            plan.prompt += "\n\n" + BrowseOrigin.notes(about: places).text
        }
        plan.external = ExternalWork.merged(plan.external, outcome.work)
        return plan
    }

    /// A repo typed into Start work's search that heed does not know: asked of GitHub (or looked at on disk) once
    /// typing pauses; the answer shows under the search.
    private func lookUpStartWorkEntry() {
        startWork?.entryLookups = repoLookups
        guard let entry = startWork?.entryToLookUp else { return }
        lookUpRepoEntry(entry, caller: "work.start") { [weak self] _, record in
            guard let self, startWork != nil else { return }
            startWork?.entryLookups = repoLookups
            if let record { startWork?.adopt(record) }
        }
    }

    private func begin(_ plan: StartWorkPlan) {
        guard !startingWork else { return }
        if tutor != nil {
            simulateStart(plan)
            return
        }
        guard !isFixture else {
            // The fake world clones nothing, but shows the session beginning with its clone step.
            if !plan.clones.isEmpty, plan.chat == nil { return startWithClones(plan) }
            flash = "fixture: no IO"
            startWork = nil
            return
        }
        let host = plan.location.hostName
        var hostFiles: [String: String] = [:]
        if let host {
            guard let onHost = hostAgentFiles(host) else {
                startWorkSession?.fail("@\(host) does not answer: gH shows why")
                return
            }
            hostFiles = onHost.files
        }
        // The standalone panel cannot show the offer: it waits for a start from the window.
        guard !startWorkStandalone else {
            startWorkSession?.launch()
            return launch(plan, hostFiles: hostFiles)
        }
        // Trust is no longer a question before the start: it is the first step of the getting-ready card, once the
        // worktree exists (`AppModel+Toolchain`). The session still marks the start as waiting, so a second ↩ does not
        // start twice.
        guard let start = startWorkSession?.awaitTrust() else { return }
        guard startWorkSession?.trustAnswered(start) == true else { return }
        launch(plan, hostFiles: hostFiles)
    }

    /// Makes the plan's worktrees and session, set up and with their panes started.
    private func launch(_ plan: StartWorkPlan, hostFiles: [String: String]) {
        let host = plan.location.hostName
        let settings = settings
        let hosts = config.hosts
        let typed = plan.prompt
        Task {
            do {
                if let host {
                    flash = "setting up @\(host)…"
                    try await HostSetup.install(on: host, files: hostFiles)
                }
                // A persona's session or chat goes on its goal first, so it launches told about the goal.
                let plan = await withRecallBrief(withAttachments(preparePersonaLaunch(plan)))
                // Repos to clone: the session starts now and clones them as its first step (`AppModel+Bootstrap`).
                if !plan.clones.isEmpty, plan.chat == nil, plan.location.isLocal { return startWithClones(plan) }
                // The getting-ready card, for a local agent session in a repo with something to do: it takes over the
                // repo's setup commands (the card runs them as its last step), and holds the agent pane back.
                let toolchain = await prepareToolchain(for: plan)
                var runSettings = self.settings
                if toolchain != nil, let record = plan.repos.first { runSettings.setup.repos[record.repo.slug] = [] }
                var changes = try await StartWork.execute(plan, settings: runSettings, hosts: hosts)
                // The PRs and issues the prompt names belong to the new session.
                adoptPromptLinks(typed, in: &changes)
                // How we work here goes into each worktree before its agent starts, so Claude reads it from turn one.
                await deliverHowWeWork(forNew: changes, plan: plan)
                if plan.promotion != nil { rememberHeedTyped(plan.prompt, forNew: changes) }
                let trusted = await trustScratchChat(for: plan, changes: changes)
                for case let .layoutChanged(_, layout) in changes {
                    for pane in layout.tabs.flatMap(\.tree.panes) where pane.command != nil {
                        if toolchain != nil, pane.role == .agent { continue }
                        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
                    }
                }
                commit(changes)
                if host != nil { startHostEvents() }
                recordStartOutcome()
                startWork = nil
                view = .sessions
                if case let .sessionUpserted(session)? = changes.first(where: {
                    if case .sessionUpserted = $0 { true } else { false }
                }) {
                    select(sessionID: session.id)
                    personaStarted(session)
                }
                // A session starts with its agent pane taking your keys.
                if let tab = currentTab, let agent = tab.tree.panes.first(where: { $0.role == .agent }) {
                    focusPane(agent.id)
                }
                if let toolchain {
                    beginToolchain(toolchain, for: plan, changes: changes)
                } else {
                    enterInsert()
                }
                flash = ["started \(plan.chat == nil ? plan.name : plan.title)", trusted].compactMap(\.self)
                    .joined(separator: " · ")
                if let promotion = plan.promotion { finishPromotion(promotion, into: plan) }
                proposeSetup(for: plan.repos)
            } catch {
                flash = "start work failed: \(error)"
                startWorkSession?.fail("start failed: \(error)")
            }
        }
    }

    // MARK: Handing off

    /// Agent panes replaced by a handoff: what their old agent still says on its way out is nobody's news.
    private var retiredPanes: Set<String> = []

    /// `agent.switch <agent> [model] [effort]`: hands the session to another agent (on that model and effort; `-` for
    /// the agent's default model), asking first while its own still runs. With no agent named, the command line opens
    /// on `agent.switch ` and offers the others.
    private func switchAgent(to name: String?, model: String? = nil, effort: String? = nil) {
        guard let session = currentSession else { return flash = "no session to hand off" }
        guard let name, !name.isEmpty else {
            guard !Handoff.candidates(agents: settings.agents.map(\.name), current: session.agent).isEmpty else {
                return flash = "no other agent to hand off to (Settings, Agents)"
            }
            return openCommandLine("agent.switch ")
        }
        guard let agent = settings.agent(name) else {
            return flash = "no agent \(name) (\(settings.agents.map(\.name).joined(separator: ", ")))"
        }
        guard agent.name != session.agent else { return flash = "\(session.agent) already has \(session.title)" }
        let choice = Handoff.Choice(model: model, effort: effort)
        guard let layout = layouts[session.id], agentPane(in: layout) != nil else {
            return flash = "\(session.title) has no pane to start \(agent.name) in"
        }
        guard session.agent != "shell", session.state.state != .exited else {
            return handOff(session.id, to: agent, choice)
        }
        ask(Confirmation(
            title: "Hand off to \(agent.name)?",
            lines: [
                "\(session.agent) is still running in \(session.title)'s pane. Stop it and hand off to \(agent.name)?",
                session.isChat ? "\(agent.name) starts in the same folder, told how the chat began"
                    : "\(agent.name) starts in the same worktree, told the task and to read git for what is done",
            ],
            accept: "Hand off"
        ) { [weak self] in self?.handOff(session.id, to: agent, choice) })
    }

    /// Opens the command line with `text` typed, its completions listed.
    func openCommandLine(_ text: String) {
        let before = mode
        engine.enter(.command)
        if before != .command { modeChanged(from: before) }
        commandText = text
        completionAnchor = nil
        completionIndex = nil
    }

    /// Replaces the session's agent pane, in the same place, with one running `agent` on a handoff prompt, launched as
    /// Start work launches it (heed's hooks, its own session id, cursor's hooks file). The old pane's terminal ends
    /// with it, its zmx session too, so the old agent is stopped rather than left running unseen.
    private func handOff(_ id: String, to agent: AgentProfile, _ choice: Handoff.Choice = Handoff.Choice()) {
        guard !isFixture, tutor == nil else { return flash = "fixture: no IO" }
        guard let session = sessions.first(where: { $0.id == id }), let layout = layouts[id],
              let (_, paneID) = agentPane(in: layout),
              let pane = layout.tabs.flatMap(\.tree.panes).first(where: { $0.id == paneID })
        else { return }
        var files: IntegrationFiles? = integration
        var hostFiles: [String: String] = [:]
        if let host = session.host {
            guard let (written, onHost) = hostAgentFiles(host) else {
                return flash = "@\(host) does not answer: gH shows why"
            }
            hostFiles = written
            files = onHost
        }
        let repo = session.repos.first
        let base = repo.flatMap { repo in
            repos.first { $0.repo == repo && $0.location == session.location }?.defaultBranch
        }
        let prompt = Handoff.prompt(
            session: session, from: session.agent,
            prs: session.trackedPRs.filter { github.pull($0).map { $0.state == .open } ?? true }, base: base,
            instructions: repo.map { config.pilot.resolve($0).startInstructions } ?? ""
        )
        howWeWork.skipNextPrompt(session: session.id)
        // A new id of its own: the old agent's may still be taken (handing back to an agent the session had before).
        let agentSession = UUID().uuidString.lowercased()
        let command = agent.launchCommand(
            prompt: .owner(prompt),
            extraArguments: files.map {
                AgentIntegration.launchArguments(
                    agent: agent, sessionID: agentSession, files: $0,
                    signOff: settings.signOffArguments(
                        agent: agent, repo: session.repos.first, session: session.id, host: session.host
                    )
                )
            } ?? [],
            environment: files.map { AgentIntegration.launchEnvironment(agent: agent, files: $0) } ?? [:],
            model: choice.model, effort: choice.effort
        )
        let fresh = PaneSpec(
            role: .agent, title: agent.name, directory: pane.directory, command: command, location: pane.location
        )
        let heed = files?.heedBinary
        flash = "handing \(session.title) to \(agent.name)…"
        Task {
            if let host = session.host {
                do {
                    try await HostSetup.install(on: host, files: hostFiles)
                } catch {
                    return flash = "could not set up @\(host): \(error)"
                }
            } else if let heed {
                // Every local worktree has it since launch; a worktree made since by hand may not.
                let directory = pane.directory
                await Task.detached(priority: .userInitiated) {
                    try? AgentIntegration.installCursorHooks(worktree: directory, heed: heed)
                }.value
            }
            replaceAgentPane(of: id, with: fresh, agent: agent, agentSession: agentSession)
        }
    }

    private func replaceAgentPane(of id: String, with fresh: PaneSpec, agent: AgentProfile, agentSession: String) {
        guard var session = sessions.first(where: { $0.id == id }), var layout = layouts[id],
              let (tabIndex, old) = agentPane(in: layout)
        else { return flash = "the session is gone" }
        let from = session.agent
        layout.tabs[tabIndex].tree = layout.tabs[tabIndex].tree.updating(old) { $0 = fresh }
        if layout.tabs[tabIndex].focused == old { layout.tabs[tabIndex].focused = fresh.id }
        retiredPanes.insert(old)
        quietTurns.forget(pane: old)
        lastHookAt[old] = nil
        TerminalSurfaces.shared.close(paneID: old)
        session.agent = agent.name
        session.agentSessionID = AgentIntegration.preassignedSessionID(agent: agent, sessionID: agentSession)
        session.usage = nil
        // The new pane has this run's token.
        session.unheard = nil
        session.state = ObservedState(.idle, source: .guessed, reason: "handed off")
        session.activity = "starting"
        session.lastActivity = Clock.now
        session.record("handed off from \(from) to \(agent.name)")
        setSubagents(nil, of: id)
        TerminalSurfaces.shared.autostartPanes.insert(fresh.id)
        commit([.layoutChanged(session: id, layout), .sessionUpserted(session)])
        TerminalSurfaces.shared.prepare(fresh, sessionID: id)
        flash = "handed to \(agent.name)"
    }

    // MARK: Panes and tabs

    func updateLayout(_ edit: (inout SessionLayout) -> Void) {
        guard let id = currentSession?.id, var layout = layouts[id] else { return }
        edit(&layout)
        commit(.layoutChanged(session: id, layout))
    }

    func updateTab(_ edit: (inout PaneTab) -> Void) {
        updateLayout { layout in
            guard layout.tabs.indices.contains(layout.activeTab) else { return }
            edit(&layout.tabs[layout.activeTab])
        }
    }

    private func split(_ axis: PaneTree.Axis) {
        guard let session = currentSession else { return }
        let directory = currentTab?.tree.panes.first?.directory ?? NSHomeDirectory()
        let title = session.isChat ? "zsh" : "zsh \(session.branch)"
        updateTab { $0.split(axis, with: PaneSpec(role: .shell, title: title, directory: directory)) }
    }

    private func closePane() {
        guard let session = currentSession, let closing = currentTab?.focused else { return }
        removePane(closing, in: session.id)
    }

    /// Takes a pane out of a session's layout (and its tab, when it was the tab's last). A session left with no
    /// terminal at all asks what to do with it.
    private func removePane(_ paneID: String, in sessionID: String) {
        if let id = liveWorkers.first(where: { $0.value.paneID == paneID })?.key { endWorker(id, .stopped) }
        guard var layout = layouts[sessionID], layout.removePane(paneID) else { return }
        commit(.layoutChanged(session: sessionID, layout))
        TerminalSurfaces.shared.close(paneID: paneID)
        agentPresence.forget(paneID)
        if layout.tabs.isEmpty { sessionEmptied(sessionID) }
    }

    /// A pane's terminal ended (its shell exited): the pane closes, as in any terminal.
    ///
    /// Only one at a time, though. Exits arrive in a short batch first: when terminals in more than one session end
    /// together, they were lost (heed quitting or being replaced, the terminal runtime failing), not closed, and no
    /// session is touched; they come back on the next launch. And none count while heed quits.
    func paneExited(_ paneID: String) {
        guard !terminating else { return }
        // A Runs card's shell exited: its tab goes.
        if runPaneExited(paneID) { return }
        // A run's agent exited: the run is over.
        if let id = liveRuns.first(where: { $0.value.paneID == paneID })?.key { return endRun(id) }
        if let id = liveReviews.first(where: { $0.value.paneID == paneID })?.key { return endReviewRun(id) }
        if let id = liveWorkers.first(where: { $0.value.paneID == paneID })?.key { return endWorker(id, .turnOver) }
        exitedPanes.insert(paneID)
        guard exitedPanes.count == 1 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            let batch = exitedPanes
            exitedPanes = []
            panesEnded(batch)
        }
    }

    /// A batch of ended terminals: closed when they are all one session's, left alone when they span sessions.
    func panesEnded(_ batch: Set<String>) {
        guard !terminating else { return }
        let owners = batch.compactMap { pane in
            layouts.first { $0.value.tabs.contains { $0.tree.panes.contains { $0.id == pane } } }
                .map { (pane: pane, session: $0.key) }
        }
        guard Set(owners.map(\.session)).count <= 1 else {
            NSLog(
                "heed: \(owners.count) terminals in \(Set(owners.map(\.session)).count) sessions ended at once; sessions left as they were"
            )
            flash = "\(owners.count) terminals ended at once; sessions kept, they reopen on the next launch"
            return
        }
        for owner in owners {
            removePane(owner.pane, in: owner.session)
        }
    }

    /// Panes whose terminal ended in the last moment, gathered so a mass exit is seen as one.
    private var exitedPanes: Set<String> = []
    /// Set when heed starts quitting: terminals ending then are the quit, not someone typing exit.
    private(set) var terminating = false
    func beginTerminating() { terminating = true }

    /// `tab.close`, or a tab's ×: every pane in it. A tab with the agent in it asks first.
    func closeTab(_ index: Int? = nil) {
        guard let session = currentSession, var layout = layouts[session.id] else { return }
        let index = index ?? layout.activeTab
        guard layout.tabs.indices.contains(index) else { return }
        let panes = layout.tabs[index].tree.panes
        let close: @MainActor () -> Void = { [weak self] in
            guard let self, var layout = layouts[session.id], layout.tabs.indices.contains(index) else { return }
            layout.removeTab(at: index)
            commit(.layoutChanged(session: session.id, layout))
            // A run's tab closed by you: the run is stopped, and cleaned up like any other.
            for pane in panes {
                if let id = liveRuns.first(where: { $0.value.paneID == pane.id })?.key { endRun(id, outcome: .stopped) }
                if let id = liveReviews.first(where: { $0.value.paneID == pane.id })?.key {
                    endReviewRun(id, failure: "you stopped it")
                }
                if let id = liveWorkers.first(where: { $0.value.paneID == pane.id })?.key { endWorker(id, .stopped) }
            }
            for pane in panes {
                TerminalSurfaces.shared.close(paneID: pane.id)
            }
            if layout.tabs.isEmpty { sessionEmptied(session.id) }
        }
        guard panes.contains(where: { $0.role == .agent }) else { return close() }
        layout.activeTab = index
        ask(Confirmation(
            title: "Close the \(layout.tabs[index].title) tab?",
            lines: ["The agent in it stops; the session and its worktree stay"],
            accept: "Close"
        ) { close() })
    }

    /// Every terminal of a session has gone. Delete it and its worktree, close it (worktree kept), or keep it with a
    /// fresh shell.
    private func sessionEmptied(_ id: String) {
        if mode == .insert, currentSession?.id == id { engine.enter(.normal) }
        guard let session = sessions.first(where: { $0.id == id }) else { return }
        let (removals, kept, lines) = deletion(of: session)
        // ↩ keeps the session: this dialog follows an exit, not a choice, so the safe answer is the default one.
        // Deleting takes its own key.
        ask(Confirmation(
            title: "Every terminal in \(session.title) has closed.",
            lines: ["Keep opens a new shell in it; Close and Delete move it to History"]
                + lines.map { "Delete would \($0.prefix(1).lowercased())\($0.dropFirst())" },
            kept: kept,
            accept: "Keep",
            cancel: "Keep",
            destructive: false,
            action: { [weak self] in self?.reopenShell(in: id) },
            alternatives: [
                .init(label: session.isChat ? "Close" : "Close, keep the worktree", key: "c") { [weak self] in
                    self?.closeSession(id)
                },
                .init(label: "Delete", key: "d", destructive: true) { [weak self] in
                    self?.deleteSession(id, removals: removals, kept: kept)
                },
            ],
            onCancel: { [weak self] in self?.reopenShell(in: id) }
        ))
    }

    /// Keep: the session gets a shell tab again, in its worktree.
    private func reopenShell(in id: String) {
        guard let session = sessions.first(where: { $0.id == id }) else { return }
        let directory = session.chat?.path ?? worktrees.first { session.owns($0) }?.path
            ?? NSHomeDirectory()
        var layout = layouts[id] ?? SessionLayout(tabs: [])
        layout.tabs.append(PaneTab(title: "shell", tree: .leaf(PaneSpec(
            role: .shell, title: session.isChat ? "zsh" : "zsh \(session.branch)", directory: directory,
            location: session.isChat ? session.location : .local
        ))))
        layout.activeTab = layout.tabs.count - 1
        commit(.layoutChanged(session: id, layout))
        flash = "kept \(session.title), with a new shell"
    }

    /// `g>`, `g<`: the open tab moves along the strip.
    private func moveActiveTab(by offset: Int) {
        guard currentTabs.count > 1 else { return flash = "only one tab" }
        updateLayout { $0.moveActiveTab(by: offset) }
    }

    /// A tab dropped at another place in the strip.
    func moveTab(from index: Int, to destination: Int) {
        updateLayout { $0.moveTab(from: index, to: destination) }
    }

    /// `⌃w >`, `⌃w <`, `⌃w +`, `⌃w -`: the focused pane grows (or shrinks) by `steps` along `axis`.
    private func resizePane(_ axis: PaneTree.Axis, by steps: Int) {
        guard let tab = currentTab else { return }
        guard let resized = tab.tree.resizing(tab.focused, along: axis, by: Double(steps) * PaneTree.resizeStep) else {
            return flash = axis == .horizontal ? "no pane beside this one" : "no pane above or below this one"
        }
        updateTab { $0.tree = resized }
    }

    /// A divider dragged and let go: the split at `path` in the open tab keeps `ratio`.
    func setSplitRatio(_ ratio: Double, at path: PaneTree.SplitPath) {
        updateTab { $0.tree = $0.tree.settingRatio(ratio, at: path) }
    }

    /// A double-click on a divider: its split back to equal.
    func resetSplit(at path: PaneTree.SplitPath) {
        updateTab { $0.tree = $0.tree.resettingRatio(at: path) }
    }

    private func cycleTab(by delta: Int) {
        updateLayout { layout in
            let count = layout.tabs.count
            guard count > 0 else { return }
            layout.activeTab = ((layout.activeTab + delta) % count + count) % count
        }
    }

    // MARK: Tasks (the picker, the Runs card and the keys of RUN: AppModel+TaskRuns)

    /// What each worktree offers to run, by path: its pinned tasks and those discovered there. Read the first time the
    /// picker opens on it, again on `task.refresh` (⌃r in the picker).
    var taskCache: [String: TaskDiscovery.Result] = [:]

    /// Each session's Runs card: a tab per task, under the agent's card. Not kept across launches: a run's output is
    /// not state, and a relaunch would only show a shell where it was.
    var taskRuns: [String: TaskRuns] = [:] {
        didSet { if taskRuns != oldValue { updateScope() } }
    }

    /// How each task fared before, by `TaskPalette.historyKey`: the picker's detail pane shows it. Kept for the launch.
    var taskHistory: [String: TaskHistory] = [:]

    /// The Runs card's `⋯` actions menu is open.
    var runsMenuOpen = false

    func newTab(in folder: String? = nil) {
        let directory = folder ?? currentTab?.tree.panes.first?.directory ?? NSHomeDirectory()
        updateLayout { layout in
            layout.tabs.append(PaneTab(title: "shell", tree: .leaf(PaneSpec(
                role: .shell, title: "zsh", directory: directory
            ))))
            layout.activeTab = layout.tabs.count - 1
        }
    }

    func selectTab(_ index: Int) {
        updateLayout { $0.activeTab = index }
    }

    /// The key bound to `command` in NORMAL (first binding), as key-cap text: what the title bar shows per view.
    func keyCap(for command: String) -> String? {
        (engine.keymaps[.normal] ?? Keymap()).keys(for: command).first.map(KeyCapText.of)
    }

    func toggleSidebar() {
        sessionRailFlyout.dismiss()
        sidebarCollapsed.toggle()
    }

    func toggleInspector() { inspectorVisible.toggle() }

    /// `⌃w h/l/j/k`: the neighbour in the tab's layout, or in the stack while the panes are drawn stacked.
    private func moveFocus(_ direction: PaneTree.Direction) {
        let stacked = stackedPanes
        updateTab { $0.focus(direction, stacked: stacked) }
    }

    func focusPane(_ paneID: String) {
        updateTab { $0.focused = paneID }
    }

    // MARK: Tutor

    /// Start work in the tutor: the session, its worktrees and panes as they would be, with no git and no agent.
    private func simulateStart(_ plan: StartWorkPlan) {
        if let chat = plan.chat {
            let changes = StartWork.chatChanges(plan, chat: chat, path: chat.path, now: Date())
            commit(changes)
            startWork = nil
            view = .sessions
            select(sessionID: plan.sessionID)
            flash = "started \(plan.title) (tutor: nothing real ran)"
            return
        }
        let made = plan.repos.map { record in
            Worktree(
                repo: record.repo,
                path: StartWork.worktreePath(for: record, name: plan.name, settings: settings, hosts: config.hosts),
                branch: plan.name, head: "0000000", isMain: false, status: WorktreeStatus(upstream: nil),
                location: record.location
            )
        }
        var session = Session(
            id: plan.sessionID, title: plan.title, prompt: plan.prompt, repos: plan.repos.map(\.repo),
            branch: plan.name, agent: plan.agent?.name ?? "shell", state: ObservedState(.working),
            activity: "starting", lastActivity: Clock.now
        )
        session.host = plan.location.hostName
        session.record("started · \(plan.agent?.name ?? "shell")")
        var changes: [DomainChange] = plan.repos.map { record in
            .worktreesListed(repo: record.repo, worktrees.filter { $0.repo == record.repo } + made.filter {
                $0.repo == record.repo
            })
        }
        changes += [
            .sessionUpserted(session),
            .layoutChanged(session: session.id, StartWork.layout(for: plan, session: session, worktrees: made)),
        ]
        commit(changes)
        startWork = nil
        view = .sessions
        select(sessionID: session.id)
        flash = "started \(plan.name) (tutor: nothing real ran)"
    }

    /// What the app is asked to do with the tutor: start a lesson in a sandbox (in a world, or the lesson's own), or
    /// leave it and put the live sessions back.
    enum TutorRequest {
        case start(lesson: String, world: TutorWorld?)
        case exit
    }

    /// `:settings.open agents`: the page the Settings window turns to.
    var settingsPage: SettingsPage?

    /// Settings' search (⌘F there, `:settings.find <words>`); empty shows the tree and its pages.
    var settingsQuery = ""
    /// `:settings.find` asked for the keyboard to go to Settings' search field; Settings takes it.
    var settingsFindAsked = false

    /// A breadcrumb in Settings' search asked to open its rows on their page.
    var settingsReveal: SettingsReveal?

    /// The rows the Settings page draws and the one the ring is on (`j` `k` `h` `l`); the page reports its rows.
    var settingsRows = SettingsRowFocus()
    /// The page the Settings window shows, for what its keys leave to the page (Personas keeps `j` `k`).
    var settingsShownPage: SettingsPage = .general
    /// Shots: the row the ring is on once the page has drawn its rows (a key press cannot reach a window nobody shows).
    var settingsShotFocus: String?
    /// F in the Settings window showed the keys.
    var settingsKeysShown = false
    /// The search field has the keyboard: the status card reads FILTER.
    var settingsTyping = false

    /// Set on the sandbox model while the tutor runs; nil everywhere else.
    private(set) var tutor: Tutor?
    /// The world the sandbox runs, for the picker's footer.
    private(set) var tutorWorld: TutorWorld?
    /// `:tutor` with no lesson: the picker, on either model.
    private(set) var tutorPicker: TutorPicker?
    /// When the current step began, for the hint that follows a while without the keys.
    private(set) var tutorStepStarted = Date()
    /// The world as each step began, for `:back`.
    private var tutorSnapshots: [Int: (domain: Domain, view: AppView)] = [:]
    var onTutorRequest: ((TutorRequest) -> Void)?

    /// Done lessons and where one was left, kept between launches (not in screenshots).
    var tutorProgress: TutorProgress {
        get {
            guard !ShotMode.active, let data = UserDefaults.standard.data(forKey: "tutorProgress"),
                  let progress = try? JSONDecoder().decode(TutorProgress.self, from: data)
            else { return TutorProgress() }
            return progress
        }
        set {
            guard !ShotMode.active, let data = try? JSONEncoder().encode(newValue) else { return }
            UserDefaults.standard.set(data, forKey: "tutorProgress")
            NotificationCenter.default.post(name: .heedTutorProgress, object: nil)
        }
    }

    /// The saved progress, observed, for the title bar's reminder.
    private(set) var tutorRecord = TutorProgress()
    /// Screenshots show the reminder only where a shot asks for it.
    var tutorReminderInShots = false

    /// The title bar's reminder: not while a lesson runs, not in the tutor's own sandbox, not in screenshots unless
    /// asked.
    var tutorReminder: TutorReminder? {
        guard tutor == nil, tutorPicker == nil, !ShotMode.active || tutorReminderInShots else { return nil }
        return tutorRecord.reminder(view: tutorViewName)
    }

    /// Clicking the reminder starts its lesson (where it was left, for one left halfway).
    func startRemindedLesson() {
        guard let reminder = tutorReminder else { return }
        onTutorRequest?(.start(lesson: reminder.lesson, world: nil))
    }

    /// `tutor.hide [all]`, or the reminder's ×.
    func hideTutorReminder(all: Bool = false) {
        guard all || tutorReminder != nil else { return flash = "no tutor reminder here" }
        var progress = tutorProgress
        progress.hidden.insert(all ? "all" : tutorReminder!.lesson)
        tutorProgress = progress
        tutorRecord = progress
        flash = all ? "tutor reminders hidden; :tutor still opens the tutor"
            : "reminder hidden; :tutor still has the lesson"
    }

    /// Makes this (fixture) model the tutor's sandbox, on `lesson` at the step it was left on.
    func beginTutor(lesson id: String, world: TutorWorld? = nil, step: Int? = nil, startedAt: Date = Clock.now) {
        guard let lesson = Tutor.lesson(id) else { return }
        tutorWorld = world ?? lesson.world
        if !lesson.config.isEmpty, isFixture { applyConfig(source: lesson.config) }
        // A view's lesson opens in that view.
        view = AppView(rawValue: id) ?? .sessions
        let resume = step ?? tutorProgress.resumeStep(id)
        tutor = Tutor(lesson: lesson, step: resume, state: tutorState, now: startedAt)
        tutorSnapshots = [resume: (currentDomain, view)]
        tutorStepStarted = Date()
        saveTutorProgress()
    }

    /// The view the tutor's "this view" means: the overlay or dialog on top, else the view.
    var tutorViewName: String {
        if startWork != nil { return "start-work" }
        if overlay == .diff { return "diff" }
        return view.rawValue
    }

    private func openTutor(_ arguments: [String]) {
        if let name = arguments.first {
            guard let id = Tutor.lessonID(named: name) else {
                flash = "no tutor lesson \(name) (tour, \(Tutor.viewLessons.map(\.id).joined(separator: ", ")))"
                return
            }
            onTutorRequest?(.start(lesson: id, world: nil))
            return
        }
        tutorPicker = TutorPicker(view: tutorViewName, progress: tutorProgress)
    }

    private func answerTutorPicker(_ stroke: KeyStroke) {
        guard var picker = tutorPicker else { return }
        switch picker.handle(stroke) {
        case .handled: tutorPicker = picker
        case .cancel: tutorPicker = nil
        case let .start(lesson, world):
            tutorPicker = nil
            onTutorRequest?(.start(lesson: lesson, world: world))
        }
    }

    func pickTutorRow(_ index: Int) {
        guard var picker = tutorPicker else { return }
        picker.select(index)
        tutorPicker = picker
        answerTutorPicker(KeyStroke("CR"))
    }

    func cancelTutorPicker() { tutorPicker = nil }

    /// After every key while the tutor runs: did that do the step? `stroke` is nil for clicks.
    private func observeTutor(_ stroke: KeyStroke?) {
        guard var current = tutor else { return }
        let before = current.step
        let event = current.observe(
            tutorState, key: stroke.map { KeyCapText.of([$0]) }, pending: !engine.pendingDisplay.isEmpty
        )
        if event == .nudged, let step = current.current {
            // Name the key the step wants, as you have it bound.
            let wanted = step.keys.first.map(renderTutorText) ?? ""
            current = current.withNudge(wanted.isEmpty ? nil : "\(wanted) is the one here.")
        }
        tutor = current
        if current.step != before { tutorStepChanged() }
    }

    private func tutorStepChanged() {
        guard let current = tutor else { return }
        tutorStepStarted = Date()
        if tutorSnapshots[current.step] == nil { tutorSnapshots[current.step] = (currentDomain, view) }
        saveTutorProgress()
    }

    private func saveTutorProgress() {
        guard let current = tutor else { return }
        var progress = tutorProgress
        progress.lastLesson = current.lesson.id
        if current.finished {
            progress.done.insert(current.lesson.id)
            progress.lastStep = 0
        } else {
            progress.lastStep = current.step
        }
        tutorProgress = progress
    }

    /// `:back`: the world put back as it was when this step began; on a step not yet touched, the previous step.
    private func tutorBack() {
        guard var current = tutor else { return }
        let untouched = tutorSnapshots[current.step].map { $0.domain == currentDomain && $0.view == view } ?? true
        let target = untouched ? max(current.step - 1, 0) : current.step
        if let snapshot = tutorSnapshots[target] {
            closeEverythingForTutor()
            replace(with: snapshot.domain)
            view = snapshot.view
        }
        if target == current.step { current.restart(at: tutorState) } else { current.back(to: tutorState) }
        tutor = current
        tutorStepChanged()
    }

    private func tutorSkip() {
        guard var current = tutor else { return }
        current.skip(from: tutorState)
        tutor = current
        tutorStepChanged()
    }

    /// The card's keys went unpressed a while: counted for the finish card.
    func noteTutorHint() {
        guard var current = tutor else { return }
        current.noteHint()
        tutor = current
    }

    private func closeEverythingForTutor() {
        startWork = nil
        confirmation = nil
        importPicker = nil
        agentImport = nil
        overlay = nil
        reader = nil
        issueReader = nil
        filtering = false
        if mode != .normal { engine.enter(.normal) }
    }

    /// The lesson after this one: the next not yet done, in the picker's order.
    var nextTutorLesson: TutorLesson? {
        guard let current = tutor else { return nil }
        let order = [Tutor.tour] + Tutor.viewLessons
        let done = tutorProgress.done
        let index = order.firstIndex { $0.id == current.lesson.id } ?? 0
        return (order[(index + 1)...] + order[..<index]).first { !done.contains($0.id) }
    }

    /// The finish card's keys: ↩ the next lesson, r the same again. Anything else goes on as usual.
    private func answerFinishedTutor(_ stroke: KeyStroke) -> Bool {
        guard let current = tutor, current.finished else { return false }
        if stroke == KeyStroke("CR"), let next = nextTutorLesson {
            onTutorRequest?(.start(lesson: next.id, world: nil))
            return true
        }
        if stroke == KeyStroke("r") {
            onTutorRequest?(.start(lesson: current.lesson.id, world: tutorWorld))
            return true
        }
        return false
    }

    /// `{command}` placeholders as the keys you have them on.
    func renderTutorText(_ text: String) -> String {
        var result = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            result += rest[..<open]
            let command = String(rest[rest.index(after: open) ..< close])
            result += keyLabel(for: command) ?? ":\(command)"
            rest = rest[rest.index(after: close)...]
        }
        return result + rest
    }

    /// What the tutor's steps check.
    var tutorState: TutorState {
        var state = TutorState()
        state.mode = mode
        state.view = view.rawValue
        switch view {
        case .sessions:
            state.cursor = cursor
            state.rows = list.ordered.count
        case .notes:
            state.cursor = howWeWork.cursor
            state.rows = notesPage?.count ?? 0
        case .repos:
            state.cursor = repoCursor
            state.rows = worktreeRows.count
        case .history:
            state.cursor = historyCursor
            state.rows = historyRows.count
        case .log:
            state.cursor = callLog.cursor
            state.rows = callLog.rows.count
        case .ledger:
            state.cursor = ledger.cursor
            state.rows = ledger.rows.count
        case .dashboard:
            state.cursor = dashboard.cursor
            state.rows = dashboard.board.shipped.count
        case .standup:
            state.cursor = standup.cursor
            state.rows = standup.rows.count
        case .telemetry:
            state.cursor = telemetry.cursor
            state.rows = telemetry.board.rows.count
        case .audit:
            state.cursor = audit.currentCursor
            state.rows = audit.currentCount
        case .trace:
            state.cursor = telemetry.traceTurn
            state.rows = telemetry.trace?.turns.count ?? 0
        case .mindmap:
            state.cursor = mindmap.cursor
            state.rows = mindmap.siblings.count
        case .goals:
            state.cursor = goals.rowCursor
            state.rows = goals.rowCount
        case .recall:
            state.cursor = recallUI.cursor
            state.rows = recallUI.rowCount
        case .browse, .prs, .watch:
            state.cursor = cursor(in: view)
            state.rows = itemIDs(view).count
        case .autopilot:
            state.cursor = autopilotBrowser.card
            state.rows = Capability.allCases.count
        case .autopilotWhere:
            state.cursor = autopilotBrowser.row * AutopilotBrowser.whereColumns.count + autopilotBrowser.column
            state.rows = autopilotRowCount
        case .autopilotRepo:
            state.cursor = autopilotBrowser.repoRow
            state.rows = AutopilotRepoTab.capabilities.count
        case .autopilotDone:
            state.cursor = autopilotBrowser.doneCursor
            state.rows = autopilotDoneLines.count
        }
        state.overlay = issueReader != nil ? "issue" : reader != nil ? "reader" : overlay.map(\.name)
        state.helpOpen = overlay == .help
        state.filtering = filtering
        state.filter = filter(for: view)
        let panes = currentTab?.tree.panes ?? []
        state.panes = panes.count
        state.focusedPane = panes.firstIndex { $0.id == currentTab?.focused } ?? 0
        state.tab = currentTabIndex
        state.tabs = currentTabs.count
        state.startWorkOpen = startWork != nil
        state.startWorkPrompt = startWork?.prompt ?? ""
        state.startWorkRepo = startWork?.selectedRepos.first
        state.confirmationOpen = confirmation != nil
        state.repoSetupOpen = repoSetup != nil
        state.repoSetupStep = repoSetup?.step.rawValue ?? 0
        state.importOpen = importPicker != nil || pathImport != nil || agentImport != nil
        state.addRepoOpen = addRepoDialog != nil
        state.addRepoPicked = addRepoDialog?.picked.count ?? 0
        state.pickedRepo = pickedRepo?.slug ?? pickedOrg
        state.browseScope = browse.scope?.title ?? ""
        state.hostsOpen = hostsPicker != nil
        state.hostSessions = sessions.count { $0.host != nil }
        state.commandLine = mode == .command
        state.sessions = sessions.count
        state.chats = sessions.count(where: \.isChat)
        let pins = list.ordered.filter(\.pinned)
        state.pins = pins.count
        if view == .sessions, let session = currentSession {
            state.pinned = pins.firstIndex { $0.id == session.id }.map { $0 + 1 }
            state.onParked = sessionGroup(session) == .parked
            state.needsYou = [.blocked, .asking].contains(session.state.state)
        }
        state.parked = sessions.count { sessionGroup($0) == .parked }
        state.picked = picked[view]?.count ?? 0
        if let ref = openPull, let pipeline = feedback[ref.description] {
            state.queued = pipeline.count(.queued)
            state.sent = pipeline.count(.sent)
        }
        state.waiting = pendingDelivery.count
        state.diffFile = diffFileIndex
        state.diffOnPull = diffPull != nil
        state.diffRow = diffRow
        state.diffNoteOpen = diffNote != nil
        state.historyOutcome = historyOutcome.map(\.rawValue) ?? ""
        state.historyEvents = historyBrowser.everyEvent
        let tracked = Set(sessions.flatMap(\.trackedPRs))
        state.paused = tracked.count { feedback[$0.description]?.isPaused(Clock.now) == true }
        state.merging = tracked.count { pilot(for: $0).merge != .off }
        state.mergeQueue = view == .watch && mergeQueueShown != nil
        state.explainOpen = pilotExplain != nil
        state.watching = tracked.count { pilot(for: $0).watching }
        state.logKind = callLog.query.kind?.rawValue ?? ""
        state.logFailed = callLog.query.failedOnly
        state.goals = goals.snapshot.goals.count
        state.goalPane = goals.pane.rawValue
        state.goalSub = goals.sub.rawValue
        state.goalFocus = goals.focus.rawValue
        state.goalProposals = goals.proposals.count
        state.goalNextStep = goals.selected.flatMap { goals.shownGuide(of: $0)?.next?.step.rawValue } ?? ""
        state.goalSelected = goals.selected?.id ?? ""
        state.goalAsks = goals.attach.asks.count
        state.goalSources = goals.snapshot.sources.values.reduce(0) { $0 + $1.sources.count }
        state.goalAccepted = goals.reviewers.reduce(0) { $0 + $1.objections.count { $0.state == .acceptedRisk } }
        let wizard = goals.wizard.current
        state.wizardStep = wizard.map { $0.stage == .plan ? "plan" : $0.stage == .doneWhen ? "done" : "go" } ?? ""
        state.wizardTurns = wizard?.plan.turns.count { $0.role == .heed } ?? 0
        state.wizardAnswers = wizard?.plan.answers ?? 0
        state.wizardRounds = wizard?.invited?.count ?? 0
        state.wizardCriteria = wizard?.criteria.criteria.count ?? 0
        state.wizardParts = wizard?.split?.active.count ?? 0
        state.wizardCare = wizard.map { $0.settings.care.rawValue } ?? ""
        state.goalsStarted = goals.wizard.startedCount
        state.tldrOpen = goals.wizard.tldr != nil
        return state
    }

    /// Something changed without a key (an operation that finished off the main actor): did that do the tutor's step?
    func observeTutorNow() {
        if tutor != nil { observeTutor(nil) }
    }

    /// A command's key as text for hints: as bound, else `:command` (what still runs it).
    func keyText(for command: String) -> String { keyLabel(for: command) ?? ":\(command)" }

    /// The same, for a view's own panel: that view's bindings first, as they shadow NORMAL's
    /// there.
    func keyText(for command: String, in scope: String) -> String {
        engine.scopedKeymaps[scope]?.keys(for: command).first.map(KeyCapText.of) ?? keyText(for: command)
    }

    /// Whether `command` has a key of `scope`'s own: a hint for it shows only where its key works (Goals' `a` archives
    /// on the list, adds on the board).
    func binds(_ command: String, in scope: String) -> Bool {
        engine.scopedKeymaps[scope]?.keys(for: command).isEmpty == false
    }

    /// The key for a command as you have it bound, the one that works here first (see `KeyLabels`): `Iw` lives in
    /// Sessions', `m` pins the selection in VISUAL, `pin.jump` reads `'1…'9`.
    func keyLabel(for command: String) -> String? { keyBinding(for: command)?.text }

    /// `keyLabel`, with where the key works when that is not here (a view, VISUAL).
    func keyBinding(for command: String) -> KeyLabels.Label? {
        KeyLabels.label(
            for: command, keymaps: engine.keymaps, scoped: engine.scopedKeymaps, scope: engine.scope, mode: mode
        )
    }

    // MARK: Outside the window

    /// Reopens the main window after it was closed (set by the window from SwiftUI's openWindow).
    var reopenWindow: (() -> Void)?

    /// The Dock badge and the menu bar item, from the sessions that need you.
    private func updateOutsideWindow() {
        // Fixtures stay out of the Dock and menu bar, unless HEED_OUTSIDE asks (to check them against fixture states).
        guard !isFixture || ProcessInfo.processInfo.environment["HEED_OUTSIDE"] != nil else { return }
        let attention = Attention(blocked: blockedCount, asking: askingCount)
        DockState.update(attention, enabled: config.showDockState)
        MenuBarItem.shared.update(model: self, attention: attention, enabled: config.showMenuBarItem)
    }

    /// Each session whose state changed, to the notifier (which keeps those that started needing you). Sessions that
    /// were not there before (the cache loading, a new session) are not changes.
    private func noteStateChanges(from old: [Session]) {
        guard !isFixture else { return }
        let before = Dictionary(old.map { ($0.id, $0.state.state) }, uniquingKeysWith: { first, _ in first })
        for session in sessions {
            guard let previous = before[session.id], previous != session.state.state else { continue }
            Notifier.shared.note(session, from: previous, settings: config.notifications)
        }
    }

    /// Whether you are looking at this session: Heed in front, its window up, on Sessions with this one selected.
    func isOnScreen(sessionID: String) -> Bool {
        guard NSApp.isActive, NSApp.windows.contains(where: { $0.identifier == Self.mainWindowID && $0.isVisible })
        else { return false }
        if sessionID.hasPrefix(Notices.askPrefix) {
            return view == .sessions && askSelected.map { Notices.askPrefix + $0.id } == sessionID
        }
        return view == .sessions && currentSession?.id == sessionID
    }

    /// A notification's Allow: the asks it was posted for (`shown`), answered through their hook while they still wait,
    /// and no other (`NotificationAllow`); posted for none, Return on the agent's prompt only where its screen shows
    /// that
    /// means yes (`ScreenGuess.allowsWithReturn`). Otherwise Heed comes forward on the session, so you answer it
    /// yourself.
    func allowPermission(sessionID: String, shown: [String]) {
        switch NotificationAllow.action(shown: shown, waiting: waitingAskIDs(session: sessionID)) {
        case let .answer(ids):
            let asks = approvals.queue.asks.filter { ids.contains($0.id) }
            answer(ApprovalGroup(asks: asks, tags: []), PermissionAnswer(.allow), by: .notification)
        case .screen:
            if !allowOnScreen(sessionID: sessionID) { show(sessionID: sessionID) }
        case .show:
            show(sessionID: sessionID)
        }
    }

    /// `[keys] global_activate` and Open Heed: the main window to the front, reopened if it was closed.
    func activateHeed() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.identifier == Self.mainWindowID }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            reopenWindow?()
        }
    }

    /// A session chosen outside the window (the menu bar): Heed in front, on that session.
    func show(sessionID: String) {
        if sessionID.hasPrefix(Notices.askPrefix) {
            return showAsk(String(sessionID.dropFirst(Notices.askPrefix.count)))
        }
        view = .sessions
        select(sessionID: sessionID)
        activateHeed()
    }

    // MARK: Mouse

    /// Clicking into a terminal means typing there: focus that pane and enter INSERT. Without this a click left
    /// NORMAL on, and the next letters ran as commands (x closes the session).
    func clickedPane(_ paneID: String) {
        guard !dialogOpen, !filtering else { return }
        if isRunPane(paneID) { return clickedRun(paneID) }
        leaveRuns()
        // The plan takes no typing: focus it and stay in NORMAL.
        if currentTab?.planPane?.id == paneID {
            focusPane(paneID)
            if mode == .insert { engine.enter(.normal) }
            return
        }
        if currentTab?.focused != paneID { focusPane(paneID) }
        enterInsert()
    }

    /// Whether a click on a list may act: not while a dialog or form has the keyboard.
    var clicksReachLists: Bool {
        !dialogOpen
    }

    /// A click on a session in the sidebar or the rail selects it; a double-click also types into its agent pane.
    func clickSession(_ id: String, insert: Bool = false) {
        guard clicksReachLists else { return }
        // A double-click's second half would undo the pick its first half made.
        if insert, sessionSelectActive { return }
        clickedOutsideTerminal()
        let before = currentSession?.id
        select(sessionID: id)
        // In select mode a click picks or drops the row, and nothing else (no typing into its agent).
        if sessionSelectActive {
            toggleSessionPick(id, cursorBefore: before)
            return
        }
        if insert { typeIntoAgent() }
    }

    /// `session.agent` (↩ in Sessions, a double-click on a session): INSERT in the current session's agent pane, on
    /// its tab; a session with no agent pane takes the keys in its focused pane.
    func typeIntoAgent() {
        guard let session = currentSession, let layout = layouts[session.id] else { return }
        view = .sessions
        let hasAgent = layout.tabs.contains { tab in
            tab.tree.panes.contains { $0.role == .agent && !runPanes.contains($0.id) }
        }
        if hasAgent, let (tabIndex, paneID) = agentPane(in: layout) {
            selectTab(tabIndex)
            clickedPane(paneID)
        } else if let tab = currentTab {
            clickedPane(tab.focused)
        }
    }

    // MARK: Start work by mouse

    /// A click in Start work: the form changes as the keys there would change it (`StartWorkForm`'s mouse entries).
    func clickStartWork(_ change: (inout StartWorkForm) -> Void) {
        guard var form = startWork else { return }
        change(&form)
        startWork = form
        lookUpStartWorkLinks()
    }

    /// The Start button: exactly ⌘↩.
    func startWorkClicked() {
        guard !startingWork else { return }
        handleStartWork(KeyStroke("CR", .command))
    }

    /// The Cancel button, or a click on the backdrop: what ⎋ does in NORMAL. Not while the work is being started.
    func cancelStartWork() {
        guard startWork != nil, !startingWork else { return }
        startWork = nil
    }

    /// A click on a key hint: what its key runs. Not while a dialog or form has the keyboard, and the keyboard comes
    /// back to Heed first, as for any click outside a terminal.
    func clickHint(_ invocation: CommandInvocation) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        flash = nil
        perform(invocation)
    }

    /// A command row of the `?` overlay, clicked: the overlay closes and the command runs as its key would, or `:`
    /// opens with it typed when it needs an argument.
    func clickHelpRow(_ name: String) {
        guard let spec = Commands.spec(name) else { return }
        overlay = nil
        switch Clicks.helpAction(for: spec) {
        case let .run(invocation): clickHint(invocation)
        case let .prompt(text): openCommandLine(text)
        }
    }

    /// A row of `:`'s completions, clicked: the line becomes it, as ⇥ to it would; a double-click also runs it, as ↩.
    func clickCompletion(_ completion: CommandCompletion, run: Bool = false) {
        guard mode == .command else { return }
        commandText = completion.line
        completionAnchor = nil
        completionIndex = nil
        if run { perform(CommandInvocation(name: "command.submit")) }
    }

    /// Keys pressed by a click (a leader hint's rest, a dialog's ⎋): exactly as if typed.
    func press(_ strokes: [KeyStroke]) {
        for stroke in strokes {
            _ = handle(stroke)
        }
    }

    /// A click on a list row (PRs, Watch, Repos, History) moves the cursor there; a double-click runs
    /// what ↩ runs in that view, as you have it bound: the worktree's session in Repos, the reader for an item, issue
    /// or PR, reopen in History and its timeline, ledger and dashboard.
    func clickRow(_ list: AppView, _ index: Int, open: Bool = false) {
        guard clicksReachLists, view == list else { return }
        clickedOutsideTerminal()
        setRow(index)
        guard open, list != .log else { return }
        perform(engine.normalCommand(for: [KeyStroke("CR")], scope: engine.scope)
            ?? CommandInvocation(name: "open.reader"))
    }

    /// A right-click in the diff overlay: its cursor onto that file and line, unless the line is selected (the menu
    /// then acts on the selection).
    func pointDiff(file: Int, row: Int) {
        diffCursor.point(file: file, row: row, in: diffFiles)
        leaveDiffVisual()
    }

    /// A click in the diff overlay's file list: the cursor to that file's top.
    func clickDiffFile(_ index: Int) {
        guard clicksReachLists, overlay == .diff, diffNote == nil else { return }
        clickedOutsideTerminal()
        diffCursor.moveTo(file: index, row: 0, in: diffFiles)
        if diffShowsList { diffScreen = .file }
        leaveDiffVisual()
    }

    /// A click on a line of the diff moves the cursor there; with ⇧, the selection runs from where the cursor was. A
    /// double-click runs what ↩ runs there, as you have it bound (a note on the line).
    func clickDiffLine(_ row: Int, extend: Bool = false, open: Bool = false) {
        guard clicksReachLists, overlay == .diff, diffNote == nil else { return }
        clickedOutsideTerminal()
        if extend {
            enterDiffVisual()
            diffCursor.extend(to: row, in: diffFiles)
            return
        }
        diffCursor.moveTo(file: diffFileIndex, row: row, in: diffFiles)
        leaveDiffVisual()
        guard open else { return }
        perform(engine.normalCommand(for: [KeyStroke("CR")], scope: "diff") ?? CommandInvocation(name: "diff.ask"))
    }

    /// A drag over the diff's lines selects them, from the row it started on.
    func dragDiff(from start: Int, to end: Int) {
        guard clicksReachLists, overlay == .diff, diffNote == nil else { return }
        clickedOutsideTerminal()
        diffCursor.moveTo(file: diffFileIndex, row: start, in: diffFiles)
        enterDiffVisual()
        diffCursor.extend(to: end, in: diffFiles)
    }

    /// A click on a hunk's header selects the hunk.
    func clickDiffHunk(_ hunk: Int) {
        guard clicksReachLists, overlay == .diff, diffNote == nil else { return }
        clickedOutsideTerminal()
        enterDiffVisual()
        diffCursor.selectHunk(hunk, in: diffFiles)
    }

    /// A click outside any terminal (a list, the sidebar, the title bar) hands the keyboard back to Heed.
    func clickedOutsideTerminal() {
        guard mode == .insert else { return }
        let before = engine.mode
        engine.enter(.normal)
        modeChanged(from: before)
    }

    /// Back to NORMAL, as the escape chord does: what the app does when the terminal that had the keys goes.
    func enterNormal() {
        guard mode != .normal else { return }
        let before = engine.mode
        engine.enter(.normal)
        modeChanged(from: before)
    }

    func enterInsert() {
        leavePlanForTerminal()
        guard mode != .insert else {
            terminalFocusRequest += 1
            return
        }
        let before = engine.mode
        engine.enter(.insert)
        modeChanged(from: before)
    }
}

enum HintTarget: Hashable {
    case session(String)
    case pane(String)
    /// A helper under a session's row in the rail.
    case helper(String)
    /// A row in a view's list, by position.
    case row(AppView, Int)
}

extension String {
    /// Nil for "", so an optional detail stays out.
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// What one rebuild of the sidebar already worked out: each PR's pilot state, each session's.
private struct PilotMemo {
    var pulls: [PullRef: PilotStatus] = [:]
    var sessions: [String: SessionPilot] = [:]
}
