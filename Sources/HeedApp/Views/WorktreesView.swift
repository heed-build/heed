import HeedCore
import SwiftUI

/// Browse's Worktrees tab (the old Repos view): the worktrees of the repo Browse is on (an org's, or every one on All
/// checkouts), with their session, changes, PR and age. The rail and the repo's header are Browse's; cleanup sits
/// pinned at the foot so a long list scrolls under it. Cleanup's settings live in Settings › Worktrees › Cleanup.
struct ReposView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if model.toolchainPageRepo == nil, let (record, proposal) = setupUnderCursor {
                SetupBanner(record: record, proposal: proposal).shotRegion(.setupBanner)
            }
            if let repo = model.toolchainPageRepo {
                ToolchainPageView(repo: repo)
            } else {
                table.shotRegion(.worktreeTable)
                WorktreeDock()
                CleanupBar(plan: model.sweepPlan).shotRegion(.cleanupBar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: The worktree table

    private var table: some View {
        let rows = model.worktreeRows
        let selected = model.selectedRows
        let groupStarts = model.pickedRepo == nil
            ? Dictionary(uniqueKeysWithValues: RepoFilter.groups(rows).map { ($0.index, $0.repo) }) : [:]
        return VStack(spacing: Theme.gap) {
            FacetFilterBar(view: .repos).padding(.horizontal, 6)
            VStack(spacing: 0) {
                if !rows.isEmpty {
                    ScrollViewReader { proxy in
                        ListScroll {
                            ListStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { index, worktree in
                                    VStack(spacing: 0) {
                                        if let repo = groupStarts[index] { GroupHeader(repo: repo) }
                                        row(worktree, index: index, selected: selected)
                                    }
                                    .id(worktree.id)
                                }
                            }
                        }
                        .onChange(of: model.repoCursor) {
                            if rows.indices.contains(model.repoCursor) { proxy.scrollTo(rows[model.repoCursor].id) }
                        }
                    }
                }
                if rows.isEmpty { empty }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .well()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ worktree: Worktree, index: Int, selected: Set<String>) -> some View {
        let session = model.session(for: worktree)
        let isCursor = index == model.repoCursor
        return WorktreeRow(
            worktree: worktree,
            session: session,
            isCursor: isCursor,
            isSelected: selected.contains(worktree.id),
            roots: model.settings.pathRoots,
            query: model.filter(for: .repos),
            pilot: session.flatMap { model.pilotStatus(of: $0) },
            registration: model.registration(of: worktree),
            hostColor: worktree.location.hostName.flatMap { model.config.hosts[$0]?.color },
            age: model.worktreeAge(worktree),
            openKey: model.keyText(for: "select.open", in: "repos")
        )
        .hint(model.hintLabel(for: .row(.repos, index)))
        .contentShape(Rectangle())
        .tap {
            model.clickRow(.repos, index)
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            model.clickRow(.repos, index, open: true)
        })
        .rightClickMenu { model.rightClickRow(.repos, index) } _: {
            model.rowMenu(.repos, index)
        }
    }

    @ViewBuilder private var empty: some View {
        if model.repos.isEmpty {
            EmptyState(
                title: "No repos found yet",
                detail: "Heed looks two levels deep in \(model.settings.repoRoots.joined(separator: ", ")) for git "
                    + "repositories. Add or clone one, add the folder yours live in, or import a worktree from "
                    + "anywhere: its repo comes with it.",
                actions: [
                    .init("add or clone a repo", "repo.add"),
                    .init("add the folder your repos are in", "settings.open", arguments: ["worktrees"]),
                    .init("import a worktree by its path", "session.import.path"),
                    .init("scan again", "repo.scan"),
                ]
            )
        } else if model.worktreeCount == 0 || (model.pickedRepo != nil && model.filter(for: .repos).isEmpty) {
            EmptyState(
                title: model.pickedRepo.map { "No worktrees in \($0.name) yet" } ?? "No worktrees yet",
                detail: "Start work makes one per task under \(model.settings.worktreeRoot), with its branch and "
                    + "agent; worktrees you made yourself can be imported.",
                actions: [
                    .init("start work in a repo", "worktree.new"), .init("import a worktree", "session.import"),
                ]
            )
        } else {
            Text("No worktrees match /\(model.filter(for: .repos)).")
                .foregroundStyle(Theme.fg2)
                .font(Theme.ui(12.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The repo under the cursor, when heed has a setup to propose for it.
    private var setupUnderCursor: (RepoRecord, SetupProposal)? {
        guard let repo = model.reposUnderCursor.first,
              let record = model.repos.first(where: { $0.repo == repo && $0.location.isLocal }),
              let proposal = model.setupProposal(for: record)
        else { return nil }
        return (record, proposal)
    }
}

/// The worktree under the cursor, as the shared actions dock at the table's foot: Open session, Open shell and Reveal
/// in
/// one row, and Remove in red under a hairline (boards review3, section 4). Nothing while the cursor is on no row.
private struct WorktreeDock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rows = model.worktreeRows
        if rows.indices.contains(model.repoCursor) {
            let worktree = rows[model.repoCursor]
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                ActionsDock(
                    tab: nil,
                    actions: BrowseDock.worktreeActions(
                        isMain: worktree.isMain, local: worktree.location.isLocal,
                        hasSession: model.session(for: worktree) != nil
                    ),
                    under: { _ in EmptyView() }
                )
                .frame(maxWidth: 560)
            }
            .padding(.top, Theme.gap)
        }
    }
}

/// A button for one of the view's commands: its label, and the key as a cap that shows in HINT mode.
private struct RepoButton: View {
    @Environment(AppModel.self) private var model
    let label: String
    let command: String
    var arguments: [String] = []
    var target: CommandTarget?
    var primary = false
    var scope = "repos"
    /// The cap, when it is another command's key (`⌘,` for the cleanup settings).
    var key: String?

    var body: some View {
        HStack(spacing: 7) {
            Text(label).font(Theme.ui(12.5, weight: primary ? .semibold : .medium))
                .foregroundStyle(primary ? Theme.ink : Theme.fg)
            KeyCap(text: key ?? model.keyText(for: command, in: scope))
        }
        .fixedSize()
        .padding(.horizontal, 13)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .fill(primary ? Theme.inverse : Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .strokeBorder(primary ? .clear : Theme.hairline2))
        .clickRuns(CommandInvocation(name: command, arguments: arguments, target: target))
    }
}

/// Cleanup, pinned at the foot: what it does under your settings (and, when on, what it would do now), and the two
/// buttons. A long list of worktrees scrolls under it.
private struct CleanupBar: View {
    @Environment(AppModel.self) private var model
    let plan: SweepPlan

    var body: some View {
        let rule = model.config.cleanup
        VStack(alignment: .leading, spacing: 8) {
            if rule.enabled {
                VStack(alignment: .leading, spacing: 3) {
                    Text(plan.summary).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                    ForEach(plan.skips.prefix(3), id: \.worktree.id) { skip in
                        Text("kept \(skip.worktree.repo.name)/\(skip.worktree.branch ?? ""): \(skip.reason)")
                            .foregroundStyle(Theme.block)
                    }
                    ForEach(plan.removals.prefix(3), id: \.worktree.id) { removal in
                        Text(
                            "would remove \(removal.worktree.repo.name)/\(removal.worktree.branch ?? "") "
                                + "(\(removal.idleText))"
                        )
                        .foregroundStyle(Theme.fg2)
                    }
                    ForEach(plan.chatRemovals.prefix(3), id: \.id) { removal in
                        Text("would remove chat scratch folder \(removal.name) (closed \(removal.closedDays)d)")
                            .foregroundStyle(Theme.fg2)
                    }
                    ForEach(plan.expired.prefix(3)) { archive in
                        Text(
                            "would drop \(archive.repo.name) \(archive.name) "
                                + "(saved \(archive.archivedAt.formatted(.relative(presentation: .named))))"
                        )
                        .foregroundStyle(Theme.fg2)
                    }
                }
                .font(Theme.mono(11.5))
            }
            HStack(spacing: 10) {
                Group {
                    if rule.enabled {
                        Text("Cleanup removes worktrees idle for \(rule.idleDays) days")
                            + Text(rule.askBeforeSweep ? ", when you say so" : ", hourly").foregroundColor(Theme.fg3)
                    } else {
                        Text("Cleanup removes worktrees idle for \(rule.idleDays) days · ")
                            + Text("off").foregroundColor(Theme.block)
                    }
                }
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg2)
                .lineLimit(1)
                Text("dirty or unpushed work is never removed").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .lineLimit(1)
                Spacer(minLength: 8)
                RepoButton(label: "Clean up", command: "cleanup.run")
                RepoButton(
                    label: "Settings",
                    command: "cleanup.rules",
                    key: model.keyText(for: "settings.open")
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// For All: where a repo's worktrees start.
private struct GroupHeader: View {
    let repo: Repo

    var body: some View {
        HStack(spacing: 7) {
            OrgTile(org: repo.org, color: repo.color, size: 14)
            Text(repo.name).font(Theme.ui(12.5, weight: .medium)).foregroundStyle(Theme.fg2)
            Spacer()
        }
        .padding(.leading, 22)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}

private struct WorktreeRow: View {
    let worktree: Worktree
    let session: Session?
    let isCursor: Bool
    let isSelected: Bool
    let roots: [String]
    /// The view's filter, marked where it matches.
    let query: String
    /// The state of the session's PR, by the PR number.
    let pilot: PilotStatus?
    var registration: WorktreeRegistration = .registered
    var hostColor: String?
    var age: String?
    /// ↩'s key: it imports a worktree with no session.
    var openKey = "↩"

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let session {
                    StateGlyph(state: session.state.state, guessed: session.state.source == .guessed)
                } else {
                    StateGlyph(state: .idle)
                }
            }
            .frame(width: 34)
            // The branch (with its host, when it is on one), and the worktree's path small below it.
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Highlighted(text: worktree.branch ?? "detached \(worktree.head)", query: query)
                        .font(Theme.mono(12))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !worktree.location.isLocal { HostChip(location: worktree.location, color: hostColor) }
                }
                WorktreePath(path: worktree.path, roots: roots, query: query)
            }
            .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
            sessionCell.frame(width: 200, alignment: .leading)
            Group {
                if registration == .stale || registration == .missing {
                    RegistrationChip(registration: registration)
                } else if let status = worktree.status {
                    WorktreeStatusLine(status: status, showUpstream: false)
                } else {
                    Text("…").foregroundStyle(Theme.fg3)
                }
            }
            .frame(width: 120, alignment: .leading)
            HStack(spacing: 6) {
                Text(session?.trackedPRs.first { $0.repo == worktree.repo }.map { "#\(String($0.number))" } ?? "no PR")
                    .font(Theme.mono(12))
                    .foregroundStyle(session?.trackedPRs.isEmpty == false ? Theme.fg : Theme.fg3)
                if let pilot, pilot != .unwatched { PilotMark(status: pilot, compact: true) }
            }
            .frame(width: 110, alignment: .leading)
            Text(age ?? "—").font(Theme.ui(12)).foregroundStyle(Theme.fg4).frame(width: 52, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(
            isSelected ? Theme.block.opacity(0.18) : .clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .calmRow(selected: isCursor && !isSelected)
    }

    /// `claude · blocked`, or what ↩ does for one with no session: import it.
    @ViewBuilder private var sessionCell: some View {
        if let session {
            Text("\(session.agent) · \(session.state.state.rawValue)").font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg2).lineLimit(1)
        } else {
            HStack(spacing: 6) {
                Text(registration == .discovered ? "found on the host" : "no session").font(Theme.ui(12.5))
                    .foregroundStyle(Theme.fg3)
                KeyCap(text: openKey)
                Text("import").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
            }
        }
    }
}

/// One readiness line on a repo: not set up in the dim colour, off plain, ok in green, a problem in amber.
struct ReadinessText: View {
    let line: RepoSetupStatus.Line

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(line.text).font(Theme.ui(12)).foregroundStyle(line.state == .notSetUp ? Theme.fg3 : color)
                .lineLimit(1)
        }
    }

    private var color: Color {
        switch line.state {
        case .notSetUp: Theme.fg3
        case .off: Theme.fg2
        case .ok: Theme.done
        case .warning: Theme.block
        }
    }
}

/// A repo's detected setup, waiting for approval: what it would run in each new worktree, and the keys.
private struct SetupBanner: View {
    @Environment(AppModel.self) private var model
    let record: RepoRecord
    let proposal: SetupProposal

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StateGlyph(state: .asking)
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up new \(record.repo.name) worktrees?").font(Theme.ui(12.5))
                Text("detected: " + proposal.lines.joined(separator: " · "))
                    .font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
            }
            Spacer()
            KeyCap(text: model.keyText(for: "setup.review", in: "repos"))
            Text("approve, edit or never").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}
