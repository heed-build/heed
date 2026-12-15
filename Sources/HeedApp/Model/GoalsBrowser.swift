import Foundation
import HeedCore
import Observation

/// Goals (`view.goals`): the goals and what belongs to each, from `goals.sqlite` through `GoalOps`, the cursor on the
/// list and on the goal's sessions and chats, and which pane shows. Every change is a `GoalOps` operation run off the
/// main actor; the snapshot is read again after it. Fixtures (shots, the tutor) start from `GoalFixtures` and run the
/// same operations on an in-memory store that writes no files.
@MainActor
@Observable
final class GoalsBrowser {
    /// What the right of the view shows. `overview` is the goal's page: for a goal with a swarm its Lead, Board and
    /// Plan
    /// (`sub`), else a pointer to the wizard. GOAL.md, the personas, the evaluations and Unassigned are panes of their
    /// own, opened by a command and not by a tab.
    enum Pane: String {
        case overview, doc
        /// Goals › Unassigned: heed's attach decisions, asks and suggested goals (`AttachBrowser`).
        case unassigned
        /// Who the goal needs (`PersonaBrowser`).
        case personas
        /// Stranger walks: an evaluator's walk, its friction log, and the lens picker.
        case evaluations
    }

    /// Where j and k move: the goals list, what belongs to the goal under the cursor, or the personas.
    enum Focus: String {
        case goals, links, personas
        /// The friction log of the evaluation under the lens picker.
        case friction
        /// The swarm plan's tasks, its versions, and its steering log (the Plan page's).
        case tasks, versions, steering
    }

    /// The spawn-a-reviewer panel: what the next reviewer is.
    struct Spawn: Equatable {
        var kind = ReviewerKind.implementation
        var instructions = ""
        var policy = ReviewPolicy.onChange
        /// nil: `[goals] reviewer_agent`, else the goal's sessions' agent.
        var agent: String?
        /// nil: `[goals.reviewers]` for the kind.
        var tier: ModelTier?
    }

    /// The new goal dialog: a title and what the goal is; a session it is made from goes on it.
    struct Form: Equatable {
        var title = ""
        var statement = ""
        var session: String?
        /// The tracker repo it mirrors to on GitHub (`org/name`), from `[goals] tracker` and the org's or repo's.
        var tracker = ""
        /// It mirrors from the start (the org's or repo's `goals_mirror`, else `[goals] mirror`).
        var mirror = false
        /// Made with `n` in Goals: once made, it goes through the new-goal wizard.
        var wizard = false
        /// ⌘↩ was pressed: what is missing shows under its field from now on.
        var tried = false

        /// What is wrong with it, by field (`FormChecks.goal`).
        var notes: [FieldNote] { FormChecks.goal(title: title, tracker: tracker) }
    }

    /// The source dialog: a query (checked as it is typed) and its done rule, for a new source or one being changed.
    struct SourceForm: Equatable {
        var goal: String
        /// The source being changed; nil for a new one.
        var editing: String?
        var query = ""
        /// nil: the rule the query suggests.
        var rule: ItemSource.Rule?
        /// The goal's sessions' repo, for words that name none.
        var repo: String?
        var tried = false

        var notes: [FieldNote] { FormChecks.source(query: query, repo: repo, rule: rule) }
    }

    /// The running goal's page (`goal.lead`, `goal.board`, `goal.swarm`) and its right rail's local state: the filter
    /// text (`rail.filter`), the agents toggled off, the sections folded, and the part the board highlights (a click on
    /// its row).
    var sub = GoalSubPage.lead
    var railFilter = EditableText()
    var railTyping = false
    /// The Plan card's outline stays open (hover opens it; a shot sets this).
    var outlineShown = false
    /// The part whose worker popover is open beside the rail (`worker.open`).
    var workerOpen: String?
    /// How the lead's status updates read on the Lead page, kept per Mac (`lead.updates`).
    var leadUpdates = LeadUpdateStyle.card {
        didSet {
            if !isFixture, leadUpdates != oldValue { UserDefaults.standard.set(
                leadUpdates.rawValue,
                forKey: "goalsLeadUpdates"
            ) }
        }
    }

    var railOff: Set<String> = []
    var railFolded: Set<String> = []
    /// A done goal's summary shows in place of its done message.
    var showSummary = false
    /// The new swarm form, and the plan pane's typing and cursors (`GoalsBrowser+Swarm`).
    var swarmForm: SwarmForm?
    var planDraft: PlanDraft?
    /// The selected goal's swarm with its plan versions and steering: the active one, else its last.
    var board: SwarmBoard?
    var taskCursor = 0
    /// The agents pane's cursor, and the map's card (a task id, or `lead`).
    var agentCursor = 0
    var mapCursor: String?
    /// The plan's outline in merge order instead of by phase (`swarm.order`).
    var byMergeOrder = false
    var versionCursor = 0
    /// The steering log's cursor (newest first), and whose rows it shows (`swarm.log.who`; nil: everyone's).
    var steeringCursor = 0
    var logActor: SwarmSteer.Actor?
    /// The version under the cursor shows its whole diff.
    var fullDiff = false
    /// Each run's board, by swarm id, as last read (fixtures start from it, shots read it at once).
    @ObservationIgnored var boards: [String: SwarmBoard] = [:]
    /// The fake world's PRs a running swarm opened (`loadRunningFixture`); empty for real.
    var fixturePulls: [PullRequest] = []
    /// The fake world laid into the in-memory store; what is laid over it waits for this.
    @ObservationIgnored var fixtureLoad: Task<Void, Never>?
    /// The shots' extra goals being laid into the store (`loadGoalDeleteFixture`).
    @ObservationIgnored var adopting: Task<Void, Never>?

    private(set) var snapshot = GoalSnapshot.empty {
        didSet {
            onSnapshot?()
            if snapshot.links != oldValue.links || snapshot.goals != oldValue.goals { onGoalsChanged?() }
        }
    }

    /// Told when a goal's title or what belongs to it changes (the sessions list, grouped by goal, follows it).
    @ObservationIgnored var onGoalsChanged: (() -> Void)?

    /// Told when the snapshot changes (Browse's goal marks follow it).
    @ObservationIgnored var onSnapshot: (() -> Void)?
    /// The goals the list shows, in the order the rail draws them (grouped, sorted, narrowed by the filter field and
    /// the Filter cell): what `j` and `k` walk.
    private(set) var rows: [HeedGoal] = []
    /// How the list groups, sorts and shows them (the controls bar), kept per Mac.
    var listView = GoalsListView() {
        didSet {
            guard listView != oldValue else { return }
            if !isFixture, let data = try? JSONEncoder().encode(listView) {
                UserDefaults.standard.set(data, forKey: "goalsListView")
            }
            refilter()
        }
    }

    /// Each goal in the list with its glance (phase, state line, parts done, confidence) and its repo, and the rail's
    /// groups of them. Rebuilt with the list, never in a view.
    private(set) var entries: [GoalsListView.Entry] = []
    private(set) var sections: [GoalsListView.Section] = []
    /// What a goal looks like in the list: the app knows its swarm, its wizard and its sessions (set by `AppModel`).
    @ObservationIgnored var describe: (HeedGoal) -> GoalsListView.Entry = { goal in
        let facts = GoalPhaseFacts.build(goal: goal, board: nil, now: Clock.now)
        return GoalsListView.Entry(goal: goal, glance: GoalGlance(goal: goal, facts: facts))
    }

    /// Told when the cursor lands on a goal, so a folded group it is in opens (set by `AppModel`).
    @ObservationIgnored var reveal: (GoalsListView.Entry) -> Void = { _ in }
    private(set) var cursor = 0
    private(set) var pane = Pane.overview {
        didSet { if pane != oldValue { paneChanged() } }
    }

    /// Attachment: decisions, asks, suggestions and rules (Unassigned).
    let attach = AttachBrowser()
    /// Personas: who the goal needs, their files and spawns.
    let personas = PersonaBrowser()
    /// The new-goal wizard: each goal's place in it, and the one open (`WizardBrowser`).
    let wizard = WizardBrowser()
    /// The open sessions' and chats' ids and the running reviewers', for personas' coverage (set by the app).
    @ObservationIgnored var liveTargets: () -> Set<String> = { [] }
    /// Set here and in `GoalsBrowser+Swarm`.
    var focus = Focus.goals
    private(set) var linkCursor = 0
    /// The selected goal's versions, newest first.
    private(set) var versions: [GoalVersion] = []
    /// Each session's or chat's goal, by session id.
    private(set) var bySession: [String: HeedGoal] = [:]
    /// GOAL.md changes answered (yes or no) whose answer has not come back from the store yet.
    @ObservationIgnored var answering: Set<Int64> = []
    /// GOAL.md as it is being edited, while it is.
    var draft: String?
    var form: Form?
    /// The board's cursor: a column, and a card in it.
    private(set) var boardColumn = Board.Column.toExplore
    private(set) var boardRow = 0
    /// Cards moved by hand since launch (the tutor watches it).
    private(set) var moves = 0
    /// Start work opened from an item: the session it starts goes on the goal, on that item.
    @ObservationIgnored var startingItem: GoalItem?
    /// Each goal's model calls today (planner, proposer, sharpener), for `GoalBudget`.
    @ObservationIgnored var modelRuns: [String: [Date]] = [:]
    /// Each goal's quality (profile, bars, reviewers, confidence), by goal id.
    var qualities: [String: GoalQuality] = [:]
    private(set) var reviewerCursor = 0
    private(set) var objectionCursor = 0
    var spawn = Spawn()
    /// Evaluations: the lens picked, and the cursor on its friction log.
    private(set) var evalLens = EvaluationLens.dxFirstRun
    private(set) var frictionCursor = 0
    /// What the goals' work touched at the last look, to tell when an evaluator's area changed.
    @ObservationIgnored var seenPaths: [String: Set<String>] = [:]
    /// The custom reviewer's instructions are being typed.
    var spawnTyping = false
    /// Reviewers due but held back by the day's budget, by goal: a Needs you ask.
    private(set) var waiting: [String: [String]] = [:]
    /// Spawns asked for past a goal's cap (`heed goal item spawn`), by goal: a Needs you ask until y or n.
    private(set) var heldSpawns: [String: [GoalHeldSpawn]] = [:]
    /// Spawned background runs still working (`run:<id>`), for the cap.
    @ObservationIgnored var spawnRuns: Set<String> = []
    /// What the goals' PRs and versions were at the last look, to tell what changed (`ReviewTrigger.from`).
    @ObservationIgnored var seenPulls: [String: [String: (head: String?, state: String)]] = [:]
    @ObservationIgnored var seenVersions: [String: Int] = [:]
    @ObservationIgnored var lastNightly: Date?
    /// Goals whose profile a model is deciding now.
    @ObservationIgnored var deciding: Set<String> = []
    /// `[goals.bars]`, from config.
    @ObservationIgnored var table = GoalBarTable.defaults
    /// The store did not open: Goals keeps nothing.
    private(set) var unavailable = false
    @ObservationIgnored private(set) var ops: GoalOps?
    @ObservationIgnored private var search = ""
    @ObservationIgnored private var fixtureVersions: [String: [GoalVersion]] = [:]
    /// Called after the goals changed (the agents' goal pointers follow).
    @ObservationIgnored var changed: () -> Void = {}
    /// Called when another pane shows (the key scope follows).
    @ObservationIgnored var paneChanged: () -> Void = {}
    /// Goals whose next-steps card was hidden (`goal.guide`), with the steps done then: it shows again when one of them
    /// is no longer done. Kept in UserDefaults, except in the fake world.
    var hiddenGuides: [String: Set<GoalStep>] = [:] {
        didSet { if !isFixture, hiddenGuides != oldValue { Self.saveHiddenGuides(hiddenGuides) } }
    }

    @ObservationIgnored private(set) var isFixture = false
    /// Each goal's GitHub mirror, by goal id (`goal_mirrors`).
    private(set) var mirrors: [String: GoalMirrorState] = [:]
    /// The last read-only check of each tracker repo, by repo.
    private(set) var checks: [String: TrackerCheck] = [:]
    /// The mirror's sync, made on first use (never in fixtures).
    @ObservationIgnored var mirrorSync: GoalMirrorSync?
    /// When each mirrored goal was last read back.
    @ObservationIgnored var lastMirrorPoll: [String: Date] = [:]
    /// The source dialog (`goal.source.add`, `goal.source.edit` with no query), while open.
    var sourceForm: SourceForm?
    /// Goals whose item sources are syncing now, and goals heed is reading for a source to propose.
    @ObservationIgnored var syncingSources: Set<String> = []
    @ObservationIgnored var detectingSources: Set<String> = []

    init(fixture: Bool) {
        isFixture = fixture
        guard fixture else {
            hiddenGuides = Self.loadHiddenGuides()
            leadUpdates = LeadUpdateStyle(word: UserDefaults.standard.string(forKey: "goalsLeadUpdates"))
            if let data = UserDefaults.standard.data(forKey: "goalsListView"),
               let saved = try? JSONDecoder().decode(GoalsListView.self, from: data) { listView = saved }
            return
        }
        let fixtures = GoalMirrorFixtures.apply(to: GoalFixtures.all())
        let mirrors = GoalMirrorFixtures.states(fixtures)
        self.mirrors = mirrors
        let records = GoalQualityFixtures.all()
        let qualities = GoalQualityFixtures.qualities(records, goals: fixtures)
        self.qualities = qualities
        let swarms = SwarmFixtures.all()
        var snapshot = GoalFixtures.snapshot(fixtures)
        snapshot.swarms = swarms.map(\.swarm).sorted { ($0.startedAt, $0.id) < ($1.startedAt, $1.id) }
        for index in snapshot.goals.indices {
            snapshot.goals[index].score = qualities[snapshot.goals[index].id]?.confidence?.value
        }
        GoalQualityFixtures.share(qualities, into: &snapshot)
        apply(snapshot)
        fixtureVersions = GoalFixtures.versions(fixtures)
        loadVersions()
        let decisions = GoalFixtures.attachDecisions()
        loadFixtureAttach(decisions)
        let personaRecords = PersonaFixtures.records()
        let personaFiles = PersonaFixtures.files()
        personas.loadFixture(records: personaRecords, files: personaFiles)
        boards = SwarmFixtures.boards(swarms)
        selectBoard()
        if let ops = try? GoalOps.inMemory() {
            self.ops = ops
            fixtureLoad = Task {
                try? await ops.adopt(fixtures)
                try? await ops.adopt(decisions: decisions)
                try? await ops.setRules(GoalFixtures.attachRules)
                try? await ops.adopt(quality: records)
                try? await ops.adopt(personas: personaFiles, records: personaRecords)
                for (goal, state) in mirrors {
                    try? await ops.save(mirror: state, goal: goal)
                }
                try? await ops.adopt(swarms: swarms)
            }
        }
    }

    /// The app's store, once open; nil leaves Goals empty and says so.
    func attach(_ ops: GoalOps?) async {
        self.ops = ops
        unavailable = ops == nil
        guard let ops, let snapshot = try? await ops.snapshot() else { return }
        if let fresh = try? await ops.qualities(table: table) { qualities = fresh }
        apply(snapshot)
        loadVersions()
        if let fresh = try? await ops.mirrors() { mirrors = fresh }
        if let fresh = try? await ops.wizards() { wizard.replace(all: fresh) }
        await reloadAttach()
        await personas.reload(ops)
        await reloadBoard()
    }

    // MARK: Mirror

    func mirror(of goal: String) -> GoalMirrorState { mirrors[goal] ?? .off }

    /// The selected goal's colleague changes on GitHub waiting for an answer.
    var asks: [MirrorAsk] { selected.map { mirror(of: $0.id).asks } ?? [] }

    func setCheck(_ check: TrackerCheck) {
        if checks[check.repo] != check { checks[check.repo] = check }
    }

    /// Reads the mirrors (and the goals, whose issue numbers a sync fills in) again.
    func reloadMirrors() {
        guard let ops else { return }
        Task {
            if let fresh = try? await ops.mirrors(), fresh != mirrors {
                mirrors = fresh
                changed()
            }
            if let snapshot = try? await ops.snapshot() { apply(snapshot) }
        }
    }

    // MARK: Quality

    var selectedQuality: GoalQuality? { selected.flatMap { qualities[$0.id] } }

    /// The selected goal's live reviewers, in the order they were spawned.
    var reviewers: [ReviewerState] { selectedQuality?.live ?? [] }

    var selectedReviewer: ReviewerState? {
        let reviewers = reviewers
        return reviewers.indices.contains(reviewerCursor) ? reviewers[reviewerCursor] : reviewers.first
    }

    /// The objections of the reviewer under the cursor, open first.
    var objections: [Objection] { selectedReviewer?.ordered ?? [] }

    var selectedObjection: Objection? {
        let objections = objections
        guard !objections.isEmpty else { return nil }
        return objections[min(objectionCursor, objections.count - 1)]
    }

    // MARK: Evaluations

    /// The selected goal's evaluations, one per lens.
    var evaluations: [Evaluation] { selectedQuality.map(Evaluation.all) ?? [] }

    var selectedEvaluation: Evaluation? { evaluations.first { $0.lens == evalLens } }

    /// The friction log of the picked lens: open first, then accepted, then fixed.
    var friction: [Evaluation.Row] { selectedEvaluation?.rows ?? [] }

    var selectedFriction: Evaluation.Row? {
        let rows = friction
        guard !rows.isEmpty else { return nil }
        return rows[min(frictionCursor, rows.count - 1)]
    }

    /// Picks a lens: `delta` steps through them, or a lens by name.
    func pickLens(_ lens: EvaluationLens) {
        guard lens != evalLens else { return }
        evalLens = lens
        frictionCursor = 0
        if focus == .friction, friction.isEmpty { focus = .goals }
    }

    func stepLens(_ delta: Int) {
        let all = EvaluationLens.allCases
        let index = all.firstIndex(of: evalLens) ?? 0
        pickLens(all[(index + delta + all.count) % all.count])
    }

    /// The lens a goal's evaluations open on: its first required one with a walk, else its first required one.
    private func defaultLens() {
        let evaluations = evaluations
        let lens = evaluations.first { $0.required && $0.walk != nil }?.lens
            ?? evaluations.first(where: \.required)?.lens ?? evalLens
        if lens != evalLens {
            evalLens = lens
            frictionCursor = 0
        }
    }

    /// `goal.evaluations`: the Evaluations pane, or back to the overview.
    func toggleEvaluations() {
        pane = pane == .evaluations ? .overview : .evaluations
        draft = nil
        if pane == .evaluations { defaultLens() }
        leftPane()
    }

    /// Goals whose reviewers have nowhere to run, and why: a Needs you note.
    private(set) var blocked: [String: String] = [:]

    func setBlocked(_ goal: String, _ why: String?) {
        if blocked[goal] != why { blocked[goal] = why }
    }

    /// A spawn waits for you; the same item asked twice waits once.
    func hold(_ spawn: GoalHeldSpawn) {
        var held = heldSpawns[spawn.spawn.goal] ?? []
        held.removeAll { $0.spawn.item == spawn.spawn.item }
        held.append(spawn)
        heldSpawns[spawn.spawn.goal] = held
    }

    /// The spawns waiting on a goal, no longer waiting.
    func release(_ goal: String) -> [GoalHeldSpawn] {
        heldSpawns.removeValue(forKey: goal) ?? []
    }

    func setWaiting(_ goal: String, _ reviewers: [String]) {
        let fresh = reviewers.isEmpty ? nil : reviewers
        if waiting[goal] != fresh { waiting[goal] = fresh }
    }

    /// Puts the cursor on a reviewer of the selected goal.
    func point(reviewer id: String) {
        guard let index = reviewers.firstIndex(where: { $0.id == id }) else { return }
        reviewerCursor = index
        objectionCursor = 0
    }

    /// Reads every goal's quality again (after an operation, or a reviewer run ended).
    func reloadQualities() {
        guard let ops else { return }
        let table = table
        Task {
            guard let fresh = try? await ops.qualities(table: table), fresh != qualities else { return }
            qualities = fresh
            clampQualityCursors()
        }
    }

    private func clampQualityCursors() {
        frictionCursor = min(frictionCursor, max(friction.count - 1, 0))
        if focus == .friction, friction.isEmpty { focus = .goals }
    }

    var files: GoalFiles { ops?.files ?? .fixture }

    var selected: HeedGoal? { rows.indices.contains(cursor) ? rows[cursor] : nil }
    var selectedDoc: GoalDoc? { selected.flatMap { snapshot.docs[$0.id] } }

    /// The sessions and chats on the selected goal, newest link first.
    var links: [GoalLink] {
        guard let goal = selected else { return [] }
        return snapshot.links(of: goal.id).filter { $0.kind == .session || $0.kind == .chat }
            .sorted { $0.at != $1.at ? $0.at > $1.at : $0.target < $1.target }
    }

    var selectedLink: GoalLink? {
        let links = links
        return focus == .links && links.indices.contains(linkCursor) ? links[linkCursor] : nil
    }

    // MARK: Moving

    func setCursor(_ index: Int) {
        if pane == .unassigned { return attach.setCursor(index) }
        if focus == .tasks { return setTaskCursor(index) }
        if focus == .versions { return setVersionCursor(index) }
        if focus == .steering { return setSteeringCursor(index) }
        if focus == .personas { return personas.setCursor(index, count: personaRows.count) }
        if focus == .friction {
            let count = friction.count
            guard count > 0 else { return }
            frictionCursor = min(max(index, 0), count - 1)
            return
        }
        if focus == .links {
            let count = links.count
            guard count > 0 else { return }
            linkCursor = min(max(index, 0), count - 1)
            return
        }
        guard !rows.isEmpty else { return }
        let clamped = min(max(index, 0), rows.count - 1)
        guard clamped != cursor else { return }
        cursor = clamped
        if let entry = entries.first(where: { $0.id == rows[clamped].id }) { reveal(entry) }
        linkCursor = 0
        personas.setCursor(0, count: 1)
        personas.draft = nil
        frictionCursor = 0
        draft = nil
        loadVersions()
        selectBoard()
        if pane == .evaluations { defaultLens() }
    }

    // MARK: Items

    /// The selected goal's items, oldest first.
    var items: [GoalItem] { selected.map { snapshot.items(of: $0.id) } ?? [] }
    var evidence: [GoalEvidence] { selected.map { snapshot.evidence(of: $0.id) } ?? [] }
    /// The selected goal's changes to GOAL.md waiting for you, oldest first.
    var proposals: [GoalEdit] { selected.map { snapshot.proposals(of: $0.id) } ?? [] }

    /// The matrix's lens columns the goal needs, from its quality profile (every one until a profile is decided).
    var requiredLenses: Set<Stage> { ReviewEvidence.requiredStages(selectedQuality) }

    var columns: [Board.Column: [GoalItem]] { Board.columns(items, evidence: evidence) }

    /// The cards in the column under the cursor.
    var cards: [GoalItem] { columns[boardColumn] ?? [] }

    /// The card under the board's cursor.
    var selectedCard: GoalItem? {
        let cards = cards
        return cards.indices.contains(boardRow) ? cards[boardRow] : nil
    }

    /// The board's cursor on another column (`h`/`l`), on its nearest card.
    func moveColumn(_ delta: Int) {
        guard let next = boardColumn.step(delta) else { return }
        boardColumn = next
        boardRow = min(boardRow, max(cards.count - 1, 0))
    }

    /// The board's cursor on a card (a click).
    func pointBoard(column: Board.Column, row: Int) {
        boardColumn = column
        boardRow = min(max(row, 0), max(cards.count - 1, 0))
    }

    /// After a card moved: the cursor follows it.
    func follow(_ item: String, to column: Board.Column) {
        boardColumn = column
        boardRow = cards.firstIndex { $0.id == item } ?? 0
        moves += 1
    }

    /// The key scope: the board and GOAL.md have keys of their own; the wizard and the TL;DR theirs, over any pane.
    var scope: String {
        if let scope = wizard.scope { return scope }
        return switch pane {
        case .doc: "goaldoc"
        case .overview: board == nil ? "goals" : sub == .plan ? "goalplan" : sub == .lead ? "goallead" : "goals"
        case .unassigned: "unassigned"
        case .personas: "goalpersonas"
        case .evaluations: "goalevals"
        }
    }

    var rowCount: Int {
        if pane == .unassigned { return attach.rows.count }
        return switch focus {
        case .goals: rows.count
        case .links: links.count
        case .personas: personaRows.count
        case .friction: friction.count
        case .tasks: planTasks.count
        case .versions: board?.versions.count ?? 0
        case .steering: shownSteering.count
        }
    }

    var rowCursor: Int {
        if pane == .unassigned { return attach.cursor }
        return switch focus {
        case .goals: cursor
        case .links: linkCursor
        case .personas: min(personas.cursor, max(personaRows.count - 1, 0))
        case .friction: min(frictionCursor, max(friction.count - 1, 0))
        case .tasks: taskCursor
        case .versions: versionCursor
        case .steering: steeringCursor
        }
    }

    /// `goal.focus`: between the list and what is on the goal; in Reviewers, the list, the reviewers and the
    /// objections of the one under the cursor, in turn.
    func toggleFocus() {
        if pane == .overview, board != nil, sub == .plan { return togglePlanFocus() }
        if pane == .personas {
            focus = focus == .personas || personaRows.isEmpty ? .goals : .personas
            return
        }
        if pane == .evaluations {
            focus = focus == .goals && !friction.isEmpty ? .friction : .goals
            return
        }
        focus = focus == .goals && !links.isEmpty ? .links : .goals
    }

    func setFocus(_ next: Focus) {
        switch next {
        case .links: focus = links.isEmpty ? .goals : .links
        case .personas: focus = personaRows.isEmpty ? .goals : .personas
        case .friction: focus = friction.isEmpty ? .goals : .friction
        case .tasks: focus = planTasks.isEmpty ? .goals : .tasks
        case .versions: focus = (board?.versions ?? []).isEmpty ? .goals : .versions
        case .steering: focus = shownSteering.isEmpty ? .goals : .steering
        case .goals: focus = .goals
        }
    }

    /// Puts the cursor on a goal (`id`) or on a session or chat on it (`kind:target`).
    func point(to id: String) {
        if pointPlan(to: id) { return }
        if let item = snapshot.item(id) {
            point(to: item.goal)
            return
        }
        if id.hasPrefix("edit:") {
            if let edit = snapshot.edits.first(where: { id == "edit:\($0.id ?? -1)" }) { point(to: edit.goal) }
            return
        }
        if let index = rows.firstIndex(where: { $0.id == id }) {
            focus = .goals
            setCursor(index)
            return
        }
        guard let link = snapshot.links.first(where: { $0.key == id }) else { return }
        point(to: link.goal)
        if let index = links.firstIndex(where: { $0.key == id }) {
            focus = .links
            linkCursor = index
        }
    }

    func togglePane() {
        pane = pane == .overview ? .doc : .overview
        if pane == .overview { draft = nil }
        leftPane()
    }

    func show(_ next: Pane) {
        pane = next
        if next != .doc { draft = nil }
        leftPane()
    }

    /// `goal.personas`: the Personas pane, or back to the overview.
    func togglePersonas() {
        pane = pane == .personas ? .overview : .personas
        draft = nil
        personas.draft = nil
        if pane == .personas, !personaRows.isEmpty, focus != .goals { focus = .personas }
        leftPane()
    }

    /// The goal's page changed sub-page (Lead, Board, Plan): what only one of them has the keyboard for lets go.
    func setSub() {
        leftPane()
        if pane == .overview, board != nil, sub == .plan, focus == .goals, !planTasks.isEmpty { focus = .tasks }
    }

    /// Focus on personas only holds while Personas shows, on the plan's rows while the Plan page does.
    private func leftPane() {
        if pane != .personas, focus == .personas { focus = .goals }
        if pane != .evaluations, focus == .friction { focus = .goals }
        let onPlan = pane == .overview && board != nil && sub == .plan
        if !onPlan, focus == .tasks || focus == .versions || focus == .steering { focus = .goals }
        if !onPlan { planDraft = nil }
        if pane == .personas || pane == .evaluations || onPlan, focus == .links { focus = .goals }
        if pane != .personas { personas.draft = nil }
    }

    // MARK: Personas

    /// The selected goal's personas, gaps first, with their coverage.
    var personaRows: [PersonaRow] {
        guard let goal = selected, let board = personas.boards[goal.id] else { return [] }
        return board.rows(
            files: personas.files[goal.id] ?? [:], items: items, evidence: evidence, links: snapshot.links(of: goal.id),
            reviewers: selectedQuality?.reviewers ?? [], live: liveTargets()
        )
    }

    var selectedPersona: PersonaRow? {
        let rows = personaRows
        return rows.isEmpty ? nil : rows[min(personas.cursor, rows.count - 1)]
    }

    /// Puts the cursor on a persona of the selected goal.
    func point(persona id: String) {
        guard let index = personaRows.firstIndex(where: { $0.id == id }) else { return }
        personas.setCursor(index, count: personaRows.count)
    }

    func setSearch(_ text: String) {
        guard text != search else { return }
        search = text
        refilter()
    }

    // MARK: Operations

    /// Runs one `GoalOps` operation off the main actor, then reads the goals again. `done` gets what it returned, or
    /// the error in words.
    func run<T: Sendable>(
        _ operation: @escaping @Sendable (GoalOps) async throws -> T,
        done: @escaping @MainActor (Result<T, Error>) -> Void = { _ in }
    ) {
        guard let ops else { return done(.failure(GoalOpError.unknownGoal("goals.sqlite did not open"))) }
        let load = fixtureLoad
        Task {
            // In the fake world, the fixtures are laid in first: an operation sees them all, every time.
            await load?.value
            let result: Result<T, Error>
            do { result = try await .success(operation(ops)) } catch { result = .failure(error) }
            if let snapshot = try? await ops.snapshot() { apply(snapshot) }
            await reloadAttach()
            await personas.reload(ops)
            if let fresh = try? await ops.qualities(table: table), fresh != qualities {
                qualities = fresh
                clampQualityCursors()
                // The tutor and Needs you follow the scores too.
                changed()
            }
            if let goal = selected?.id, let versions = try? await ops.versions(of: goal) {
                fixtureVersions[goal] = versions
                if selected?.id == goal { self.versions = versions }
            }
            await reloadBoard()
            done(result)
        }
    }

    private func loadVersions() {
        guard let goal = selected?.id else {
            versions = []
            return
        }
        versions = fixtureVersions[goal] ?? []
        guard let ops else { return }
        Task {
            guard let fresh = try? await ops.versions(of: goal), !fresh.isEmpty else { return }
            fixtureVersions[goal] = fresh
            if selected?.id == goal, fresh != versions { versions = fresh }
        }
    }

    func apply(_ fresh: GoalSnapshot) {
        guard fresh != snapshot else { return }
        snapshot = fresh
        var map: [String: HeedGoal] = [:]
        for link in fresh.links where link.kind == .session || link.kind == .chat {
            map[link.target] = fresh.goal(link.goal)
        }
        if map != bySession { bySession = map }
        refilter()
        changed()
    }

    /// Only what changed is written; the cursor stays on its goal.
    func refilter() {
        let current = selected?.id
        let narrowed = snapshot.ordered.filter { goal in
            FilterQuery.matches(search, [goal.title, goal.id, snapshot.docs[goal.id]?.goal ?? "", goal.status.rawValue])
        }
        let described = narrowed.map(describe)
        let groups = listView.sections(described)
        if groups != sections { sections = groups }
        if described != entries { entries = described }
        let fresh = groups.flatMap(\.entries).map(\.goal)
        if fresh != rows { rows = fresh }
        if let current, let index = rows.firstIndex(where: { $0.id == current }) {
            cursor = index
        } else {
            cursor = min(cursor, max(rows.count - 1, 0))
            loadVersions()
        }
        linkCursor = min(linkCursor, max(links.count - 1, 0))
        boardRow = min(boardRow, max(cards.count - 1, 0))
        if focus == .links, links.isEmpty { focus = .goals }
        selectBoard()
    }
}
