import AppKit
import Foundation
import HeedCore

/// What the row's PR glyph draws and says.
struct RowPullMark {
    var mark: PullMark
    var tip: String
    /// An open PR exists, so a click has a popover to open.
    var open: Bool
}

/// What a row's PR and repos popovers have picked: the state chips, the repos' filter and the row under the cursor.
struct GlanceState {
    var pullChip = PullGlance.Filter.all
    var repoChip = RepoGlance.Filter.all
    var filter = EditableText()
    var typing = false
    var cursor = 0
}

/// A session row's second line and the two popovers it opens (boards row-pr-states, row-pr-popovers, repos-pop-states).
/// What is decided is HeedCore's (`PullGlance`, `RepoGlance`, `PromptExcerpt`); this reads the facts and runs the keys.
extension AppModel {
    // MARK: What the row shows

    /// The open PRs of `session`, most urgent first, as the row draws them.
    func glancePips(of session: Session) -> [PullGlance.Pip] {
        guard !session.trackedPRs.isEmpty else { return [] }
        return PullGlance.pips(
            session.trackedPRs, pull: { github.pull($0) },
            ready: { ref in
                guard let candidate = mergeCandidate(for: ref) else { return nil }
                return swarmPulls[ref.description]?.hold == nil && candidate.isCandidate
            },
            working: { isWorking(on: $0) }
        )
    }

    /// The one PR mark of a calm row: the state of the most pressing PR (`PilotStatus`, memoized per pass, so no new
    /// GitHub call), and its tooltip: the summary line over everything the old pips' hover said.
    func rowPullMark(of session: Session, readyToMerge: Bool) -> RowPullMark {
        guard session.chat == nil, !session.trackedPRs.isEmpty else { return RowPullMark(
            mark: .none,
            tip: "",
            open: false
        ) }
        let entries = session.trackedPRs.map { ref -> PullMark.Entry in
            let status = pilotStatus(for: ref)
            var detail: String?
            if case .failing = status {
                detail = github.pull(ref)?.checks.failedNames.first ?? pullDetails[ref.description]?.failingChecks
                    .first?.name
            }
            return PullMark.Entry(ref: ref, status: status, detail: detail)
        }
        let strip = PullGlance.strip(glancePips(of: session))
        return RowPullMark(
            mark: PullMark.of(
                PullMark.mostPressing(entries)?.status, readyToMerge: readyToMerge,
                agentDone: session.state.state == .done
            ),
            tip: PullMark.tooltip(summary: PullMark.summary(entries), strip: strip),
            open: strip != .empty
        )
    }

    /// The repos of `session` beyond its first, each with its state, most active first.
    func glanceRepoRows(of session: Session) -> [RepoGlance.Row] {
        guard session.chat == nil, session.involvedRepos.count > 1 else { return [] }
        return RepoGlance.rows(
            extra: Array(session.involvedRepos.dropFirst()), pips: glancePips(of: session),
            worktrees: worktrees.filter { session.owns($0) }
        )
    }

    /// The title of a PR or issue a prompt's link names, when heed knows it.
    func glanceTitle(for token: PromptExcerpt.Token) -> String? {
        switch token {
        case let .pull(ref, _): github.pull(ref)?.title
        case let .issue(ref, _): issueInfo[ref]?.title
        case .text, .link, .more: nil
        }
    }

    // MARK: Open and close

    /// The session a popover opens for: the one under the cursor in Sessions, never a chat.
    private var glanceSession: Session? {
        guard view == .sessions, let session = currentSession, !session.isChat else { return nil }
        return session
    }

    /// A click on a row's strip or pill: that session, then its popover.
    func openGlance(_ session: Session, pulls: Bool) {
        if currentSession?.id != session.id { select(sessionID: session.id) }
        performGlance(CommandInvocation(name: pulls ? "glance.pulls" : "glance.repos"))
    }

    private func toggleGlance(pulls: Bool) {
        guard let session = glanceSession else { return say("no session here") }
        let open: RailPopover = pulls ? .glancePulls(session.id) : .glanceRepos(session.id)
        if railPopover == open {
            railPopover = nil
            return
        }
        if pulls, glancePips(of: session).isEmpty { return say("no open PRs on this session") }
        if !pulls, glanceRepoRows(of: session).isEmpty { return say("this session works in one repo") }
        glance = GlanceState()
        railModal = nil
        railPopover = open
    }

    // MARK: Rows under the popover

    /// The rows the PR popover shows under the chip.
    func glancePullRows(of session: Session) -> [PullGlance.Pip] {
        PullGlance.rows(glancePips(of: session), filter: glance.pullChip)
    }

    /// The rows the repos popover shows under the chip and the filter.
    func glanceShownRepos(of session: Session) -> [RepoGlance.Row] {
        RepoGlance.shown(glanceRepoRows(of: session), filter: glance.repoChip, query: glance.filter.text)
    }

    private var glanceRowCount: Int {
        guard let session = glanceSession else { return 0 }
        switch railPopover {
        case .glancePulls?: return glancePullRows(of: session).count
        case .glanceRepos?: return glanceShownRepos(of: session).count
        default: return 0
        }
    }

    // MARK: Keys

    func performGlance(_ command: CommandInvocation) {
        switch command.name {
        case "glance.pulls": toggleGlance(pulls: true)
        case "glance.repos": toggleGlance(pulls: false)
        case "glance.down": glance.cursor = RailLists.move(glance.cursor, by: 1, count: glanceRowCount)
        case "glance.up": glance.cursor = RailLists.move(glance.cursor, by: -1, count: glanceRowCount)
        case "glance.chip": cycleGlanceChip()
        case "glance.filter": if case .glanceRepos? = railPopover { glance.typing = true }
        case "glance.open": openGlanceRow()
        case "glance.browse": browseGlanceRow()
        case "glance.act": actOnGlancePull()
        default: break
        }
    }

    private func cycleGlanceChip() {
        guard let session = glanceSession else { return }
        switch railPopover {
        case .glancePulls?:
            glance.pullChip = PullGlance.next(glance.pullChip, in: PullGlance.chips(glancePips(of: session)))
        case .glanceRepos?:
            let all = RepoGlance.Filter.allCases
            glance.repoChip = all[((all.firstIndex(of: glance.repoChip) ?? 0) + 1) % all.count]
        default: break
        }
        glance.cursor = 0
    }

    /// The PR under the cursor: its reader opens over the window.
    private func openGlanceRow() {
        guard let session = glanceSession else { return }
        switch railPopover {
        case .glancePulls?:
            let rows = glancePullRows(of: session)
            guard rows.indices.contains(glance.cursor) else { return }
            railPopover = nil
            open(.pull(rows[glance.cursor].ref))
        case .glanceRepos?: browseGlanceRow()
        default: break
        }
    }

    /// The repo of the row under the cursor, in Browse.
    private func browseGlanceRow() {
        guard let session = glanceSession else { return }
        let repo: Repo?
        switch railPopover {
        case .glancePulls?:
            let rows = glancePullRows(of: session)
            repo = rows.indices.contains(glance.cursor) ? rows[glance.cursor].ref.repo : nil
        case .glanceRepos?:
            let rows = glanceShownRepos(of: session)
            repo = rows.indices.contains(glance.cursor) ? rows[glance.cursor].repo : nil
        default: repo = nil
        }
        showInBrowse(repo)
    }

    /// Browse on `repo`, or on everything.
    func showInBrowse(_ repo: Repo?) {
        railPopover = nil
        browse.go(to: repo.map(BrowseScope.repo))
        view = .browse
    }

    /// The autopilot glyph's click on the PR under the cursor: what its card's button would do.
    func actOnGlancePull() {
        guard let session = glanceSession, case .glancePulls? = railPopover else { return }
        let rows = glancePullRows(of: session)
        guard rows.indices.contains(glance.cursor), let command = glanceAction(on: rows[glance.cursor].ref) else {
            return say("nothing to do on this PR")
        }
        perform(command)
    }

    /// What the glyph on a PR's row runs: Make it green or Get it merged as its card's button would; nil for none.
    func glanceAction(on ref: PullRef) -> CommandInvocation? {
        guard let pull = github.pull(ref) else { return nil }
        let button = pullButton(pull)
        return PullActions.command(for: button, ref: ref)
    }

    /// The glyph a row's action button wears: a bolt where heed does it on its own, a pointer where it waits for you.
    func glanceActionGlyph(on ref: PullRef) -> String? {
        guard let pull = github.pull(ref) else { return nil }
        let effective = pilot(for: ref)
        switch pullButton(pull) {
        case .none, .requestReview: return nil
        case .working: return "stop.fill"
        case .green: return PullActions.glyph(green: effective.green).symbol
        case .merge: return PullActions.glyph(merge: effective.merge).symbol
        }
    }

    /// Keys typed into the repos popover's filter: ↩ keeps it, ⎋ clears it.
    func typeGlanceFilter(_ stroke: KeyStroke) {
        var input = glance.filter
        switch stroke {
        case .escape:
            input.set("")
            glance.typing = false
        case KeyStroke("CR"):
            glance.typing = false
        case KeyStroke("BS") where input.isEmpty:
            glance.typing = false
        default:
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return }
            guard input.handle(stroke) else { return }
        }
        glance.filter = input
        glance.cursor = 0
    }
}

extension AppModel {
    /// A chip in a quoted prompt: its page in the browser. Only http and https reach here (`PromptExcerpt`); a docs
    /// shot opens nothing.
    func openLink(_ address: String) {
        guard let url = URL(string: address), url.scheme == "https" || url.scheme == "http" else { return }
        guard !isFixture, tutor == nil else { return say("fixture: would open \(address)") }
        NSWorkspace.shared.open(url)
    }
}
