import Foundation
import HeedCore
import Observation

/// What the narrow right rail has open: the strip's keyboard cursor and its flyout, and where the drawer rests. The
/// rules (which form, the snap points, the handle's chips) are `HeedCore/Chrome/NarrowRail`.
@MainActor
@Observable
final class NarrowRailModel {
    /// The glyph the keyboard is on (j k), nil while the strip is not being driven from the keyboard or a flyout.
    var cursor: RailStripItem.Kind?
    /// The card whose flyout is open: opened by the pointer resting on its glyph (`hover`), a click, or the keyboard.
    var flyout: RailStripItem.Kind? {
        didSet { if hover.open != flyout?.rawValue { hover.adopt(flyout?.rawValue) } }
    }

    /// The pointer's part: when the flyout opens and closes under it (`HoverFlyout`). What it opens lands in `flyout`.
    let hover = HoverFlyoutModel()

    init() {
        hover.onChange = { [weak self] id in self?.flyout = id.flatMap(RailStripItem.Kind.init(rawValue:)) }
    }

    var snap = DrawerSnap.rest
    /// The next-up item `‹ ›` stopped on (`NextUp.current` falls back to the first when it is gone).
    var nextUpSelected: String?
    /// The drawer's height while the grip is dragged (the terminal is not resized until it is let go).
    var dragHeight: Double?
    /// The room the drawer and the terminal share, as last drawn: what a toggle and a release measure against.
    var area = 540.0
}

extension AppModel {
    /// The form the right rail is in now (`NarrowRail.form`): the same value `MainWindow` draws from the measured size.
    var railForm: RailForm {
        let session = currentSession
        return NarrowRail.form(
            contentWidth: zen.size.width - 2 * Double(Gutters.gap), band: zen.railBand, railOn: inspectorVisible,
            quiet: zen.quiet, size: zen.shape.size, hasSession: view == .sessions && session != nil,
            isChat: session?.isChat ?? false
        )
    }

    /// What the rail has to say about the session in view: the strip's dots, the handle's chips and the bar's glyphs.
    var railFacts: RailFacts {
        var facts = RailFacts(asking: blockedCount + askingCount)
        guard view == .sessions, let session = currentSession, !session.isChat else { return facts }
        facts.sessionAsks = session.state.state == .asking || session.state.state == .blocked
        let refs = links(of: session).compactMap { link -> PullRef? in
            if case let .pull(ref) = link { ref } else { nil }
        }
        var states: [RailPRState] = []
        var entries: [PullMark.Entry] = []
        for ref in refs {
            let status = pilotStatus(for: ref)
            guard let state = RailPRState.of(status) else { continue }
            states.append(state)
            var detail: String?
            if case .failing = status {
                detail = github.pull(ref)?.checks.failedNames.first ?? pullDetails[ref.description]?.failingChecks
                    .first?.name
            }
            entries.append(PullMark.Entry(ref: ref, status: status, detail: detail))
        }
        facts.pull = RailPRState.worst(states)
        facts.pullCount = states.count
        facts.pullsNeedingYou = states.count { $0 == .failing || $0 == .changes }
        facts.changesRequested = states.contains(.changes)
        facts.pullWords = PullMark.summary(entries)
        let issues = links(of: session).compactMap { link -> IssueRef? in
            if case let .issue(ref) = link { ref } else { nil }
        }
        facts.issues = RailLists.issueFold(issues) { issueInfo[$0] }.open.count
        facts.ports = railPorts.count
        facts.looseEnds = (sideHelper.looseEnds[session.id] ?? []).count
        return facts
    }

    // MARK: The next-up card

    /// What the drawer's card is built from: the asks (the session in view first), this session's open PRs and its
    /// loose
    /// ends. Pure values; `NextUp.queue` decides the rest.
    var nextUpInput: NextUpInput {
        guard let session = currentSession, !session.isChat else { return NextUpInput() }
        func ask(_ other: Session) -> NextUpAsk {
            let reason = SessionRowText.phrase(.init(
                state: other.state.state, activity: other.activity, reason: other.state.reason
            ))?.text ?? other.state.state.rawValue
            return NextUpAsk(
                sessionID: other.id, key: other.shortID, title: other.title, reason: reason,
                isCurrent: other.id == session.id
            )
        }
        let waiting = sessions.filter { $0.state.state == .asking || $0.state.state == .blocked }
        let asks = (waiting.filter { $0.id == session.id } + waiting.filter { $0.id != session.id }
            .sorted { ($0.state.state == .asking ? 0 : 1) < ($1.state.state == .asking ? 0 : 1) }).map(ask)
        var pulls: [NextUpPull] = []
        for case let .pull(ref) in links(of: session) {
            guard let state = RailPRState.of(pilotStatus(for: ref)) else { continue }
            let known = github.pull(ref)
            let checks = known?.checks ?? CheckSummary()
            let review: NextUpReview = switch known?.review {
            case .approved?: .approved
            case .changesRequested?: .changes
            case .reviewRequired?: .required
            case nil: .none
            }
            pulls.append(NextUpPull(
                ref: ref, title: known?.title ?? "Pull request", state: state, passed: checks.passed,
                total: checks.passed + checks.failed + checks.pending,
                failedCheck: checks.failedNames.first ?? pullDetails[ref.description]?.failingChecks.first?.name,
                review: review, working: session.state.state == .working
            ))
        }
        let ends = (sideHelper.looseEnds[session.id] ?? []).map {
            NextUpLooseEnd(id: $0.id, text: $0.text, kind: $0.kind.rawValue)
        }
        var offline: String?
        if case let .offline(reason) = github.status { offline = reason }
        return NextUpInput(asks: asks, pulls: pulls, looseEnds: ends, parked: session.parked, githubOffline: offline)
    }

    var nextUpQueue: [NextUpItem] { NextUp.queue(nextUpInput) }

    /// `‹` and `›` on the card: the item before or after, wrapping.
    func stepNextUp(by steps: Int) {
        let queue = nextUpQueue
        let current = NextUp.current(queue, selected: narrowRail.nextUpSelected)?.id
        if let next = NextUp.step(queue, from: current, by: steps) { narrowRail.nextUpSelected = next }
    }

    // MARK: The fake world

    /// `HEED_FIXTURE_RAIL=<variant>`: the anchors session on screen with what the narrow rail shows. `base` is the
    /// failing PR
    /// with changes requested, two ports, two loose ends and another session asking; `many` has fourteen PRs, `asks`
    /// three
    /// sessions that ask you, `error` GitHub rate limited, `empty` nothing to say;
    /// `next-ask|failing|loose|three|ready|idle` are the real-data
    /// cases of the next-up card.
    func seedNarrowRailFixture(_ variant: String) {
        guard isFixture else { return }
        switch variant {
        case "many": replaceFixture(with: Fixtures.withFourteenPulls(currentDomain))
        case "asks": replaceFixture(with: Fixtures.withThreeAsking(currentDomain))
        case "error": replaceFixture(with: Fixtures.withGitHubError(currentDomain))
        case "empty": replaceFixture(with: Fixtures.withNothingToSay(currentDomain))
        case "thirteen": replaceFixture(with: Fixtures.withThirteenSessions(currentDomain))
        case "next-ask":
            replaceFixture(with: Fixtures.withNextUp(currentDomain, pulls: [.failing], state: .asking))
        case "next-failing":
            replaceFixture(with: Fixtures.withNextUp(currentDomain, pulls: [.failing], state: .working))
        case "next-loose":
            replaceFixture(with: Fixtures.withNextUp(currentDomain, pulls: [.green], state: .working))
        case "next-three":
            replaceFixture(with: Fixtures.withNextUp(
                currentDomain, pulls: [.failing, .green, .changes], state: .idle
            ))
        case "next-ready":
            replaceFixture(with: Fixtures.withNextUp(currentDomain, pulls: [.green], state: .idle))
        case "next-idle":
            replaceFixture(with: Fixtures.withNextUp(currentDomain, pulls: [], state: .idle))
        default: break
        }
        select(sessionID: "s1")
        guard variant != "empty" else { return }
        switch variant {
        case "next-ask", "next-failing", "next-loose": sideHelper.looseEnds["s1"] = Fixtures.manyLooseEnds(82)
        case "next-three": sideHelper.looseEnds["s1"] = Fixtures.manyLooseEnds(3)
        case "next-ready", "next-idle": sideHelper.looseEnds["s1"] = []
        default: sideHelper.looseEnds["s1"] = Fixtures.sideLooseEnds()
        }
        ports.showFixture(Fixtures.railPorts(session: "s1"))
    }

    // MARK: Commands

    func performNarrowRail(_ command: CommandInvocation) {
        switch command.name {
        case "rail.flyout": toggleNarrowRail(command.arguments.first)
        case "rail.flyout.down": stepStrip(by: 1)
        case "rail.flyout.up": stepStrip(by: -1)
        case "rail.flyout.open": openStripCursor()
        case "rail.drawer.next": stepNextUp(by: 1)
        case "rail.drawer.prev": stepNextUp(by: -1)
        case "rail.drawer.act":
            guard railForm == .drawer, narrowRail.snap != .rest,
                  let item = NextUp.current(nextUpQueue, selected: narrowRail.nextUpSelected)
            else { return }
            perform(CommandInvocation(
                name: item.primary.command, arguments: item.primary.arguments, target: item.primary.target
            ))
        case "rail.drawer.full":
            guard railForm == .drawer else { return }
            narrowRail.snap = RailDrawer.fullToggled(narrowRail.snap)
            updateScope()
        default: break
        }
    }

    /// `zA`: with the strip, move onto its glyphs (a named card opens at once; naming the one that is open closes it);
    /// with the drawer, open at the card or close.
    private func toggleNarrowRail(_ argument: String?) {
        switch railForm {
        case .strip:
            let kind = argument.flatMap(RailStripItem.Kind.init(rawValue:))
            if let kind {
                if narrowRail.flyout == kind, !narrowRail.hover.pinned {
                    // Open under the pointer only: the click pins it.
                    narrowRail.cursor = kind
                    narrowRail.hover.click(kind.rawValue)
                } else if narrowRail.flyout == kind {
                    narrowRail.flyout = nil
                    narrowRail.cursor = nil
                } else {
                    narrowRail.cursor = kind
                    narrowRail.flyout = kind.opensFlyout ? kind : nil
                }
            } else if narrowRail.cursor != nil || narrowRail.flyout != nil {
                narrowRail.flyout = nil
                narrowRail.cursor = nil
            } else {
                narrowRail.cursor = stripKinds.first
            }
        case .drawer:
            narrowRail.dragHeight = nil
            narrowRail.snap = RailDrawer.toggled(narrowRail.snap)
        case .full:
            say("the full right rail is open: zi hides it")
        case .none:
            say(inspectorVisible ? "no right rail for this window or session" : "the right rail is hidden: zi shows it")
        }
        updateScope()
    }

    /// The glyphs of the strip in order, for the keyboard.
    private var stripKinds: [RailStripItem.Kind] {
        RailStrip.items(railFacts, parked: currentSession?.parked ?? false).map(\.kind)
    }

    private func stepStrip(by steps: Int) {
        let kinds = stripKinds
        guard let next = RailStrip.step(from: narrowRail.cursor, by: steps, in: kinds) else { return }
        narrowRail.cursor = next
        // A flyout that is open follows the cursor; an action closes it.
        if narrowRail.flyout != nil { narrowRail.flyout = next.opensFlyout ? next : nil }
        updateScope()
    }

    private func openStripCursor() {
        guard let kind = narrowRail.cursor else { return }
        if kind.opensFlyout {
            narrowRail.flyout = narrowRail.flyout == kind ? nil : kind
        } else if let item = RailStrip.items(railFacts, parked: currentSession?.parked ?? false)
            .first(where: { $0.kind == kind }), item.locked == nil
        {
            narrowRail.flyout = nil
            narrowRail.cursor = nil
            perform(CommandInvocation(name: item.command))
        }
        updateScope()
    }

    /// A click outside the flyout.
    func dismissFlyout() {
        narrowRail.flyout = nil
        narrowRail.cursor = nil
        updateScope()
    }

    /// ⎋ and a click outside: the flyout first, then the strip's cursor, then the drawer. False when none was open.
    func closeNarrowRail() -> Bool {
        if sessionRailFlyout.open != nil {
            sessionRailFlyout.dismiss()
            return true
        }
        if sessionPill.isOpen {
            closeSessionPill()
            return true
        }
        if narrowRail.flyout != nil {
            narrowRail.flyout = nil
            updateScope()
            return true
        }
        if narrowRail.cursor != nil {
            narrowRail.cursor = nil
            updateScope()
            return true
        }
        if railForm == .drawer, narrowRail.snap != .rest {
            narrowRail.snap = .rest
            updateScope()
            return true
        }
        return false
    }

    /// The keys' scope while the strip is driven from the keyboard or the drawer is open.
    var narrowRailScope: String? {
        switch railForm {
        // A flyout the pointer opened leaves the keys alone until a click or the keyboard pins it.
        case .strip: narrowRail.cursor != nil || narrowRail.flyout != nil && narrowRail.hover.pinned ? "railstrip" : nil
        case .drawer: narrowRail.snap != .rest ? "raildrawer" : nil
        case .full, .none: nil
        }
    }

    /// A drag of the grip let go: the drawer settles on the nearest snap point, and only now does the terminal resize.
    func drawerReleased(at height: Double) {
        narrowRail.snap = RailDrawer.snap(releasedAt: height, area: narrowRail.area)
        narrowRail.dragHeight = nil
        updateScope()
    }

    /// The window changed form (a drag across 720, `zi`, a different session): what belonged to the old form goes.
    func railFormChanged() {
        narrowRail.flyout = nil
        narrowRail.cursor = nil
        narrowRail.dragHeight = nil
        if railForm != .drawer { narrowRail.snap = .rest }
        updateScope()
    }
}
