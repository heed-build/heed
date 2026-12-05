import HeedCore
import SwiftUI

/// The one slim row over a repo's lists: its tile and name, the tabs (Issues & PRs, Worktrees), then how it stands as
/// quiet facts (main against origin, merging, green, the hosts that also have it) and its actions as glyphs, each with
/// its key in the tooltip. The list under it gets the height.
struct BrowseRepoHeader: View {
    @Environment(AppModel.self) private var model
    /// Half and third widths: the facts go, the tabs and the actions stay.
    var compact = false

    var body: some View {
        let scope = model.browse.scope
        let onWorktrees = model.view == .repos
        let onAutopilot = model.view.isAutopilotTab
        let onNotes = model.view == .notes
        let record = repoRecord(scope)
        let selected = onWorktrees ? BrowseTab.worktrees : onAutopilot ? .autopilot : onNotes ? .notes : .issues
        HStack(spacing: 14) {
            title(scope)
            ButtonGroup(items: items(scope), selection: selected.rawValue) { model.openBrowseTab($0) }
            Spacer(minLength: 8)
            if !compact, let record { facts(record) }
            actions(record, onWorktrees: onWorktrees)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: CalmType.headerRowHeight)
        .shotRegion(.repoHeader)
    }

    /// The tabs of a repo as the button group's items: Issues & PRs, Worktrees, Autopilot (with `N running` when heed
    /// is
    /// working), and How we work on a repo.
    private func items(_ scope: BrowseScope?) -> [ButtonGroupItem] {
        var tabs: [(BrowseTab, String)] = [
            (.issues, "list.bullet"), (.worktrees, "arrow.triangle.branch"), (.autopilot, "bolt"),
        ]
        if case .repo? = scope { tabs.append((.notes, "note.text")) }
        let running = model.autopilotRailCounts.running
        return tabs.map { tab, glyph in
            let on = (tab == .worktrees && model.view == .repos) || (tab == .autopilot && model.view.isAutopilotTab)
                || (tab == .notes && model.view == .notes)
            return ButtonGroupItem(
                id: tab.rawValue, title: tab.title, glyph: glyph,
                count: tab == .issues ? model.browse.scopeCount(scope) : tab == .worktrees ? worktreeCount(scope) : nil,
                note: tab == .autopilot && running > 0 ? "\(running) running" : nil,
                help: on ? tab.title : "\(tab.title)  \(model.keyText(for: "browse.tab", in: "browse"))"
            )
        }
    }

    /// The repo's record, when Browse is on a repo heed has a checkout of.
    private func repoRecord(_ scope: BrowseScope?) -> RepoRecord? {
        guard case let .repo(repo)? = scope else { return nil }
        return model.sortedRepos.first { $0.repo == repo }
    }

    private func worktreeCount(_ scope: BrowseScope?) -> Int {
        let pick = RepoFilter.pick(for: scope)
        if let repo = pick.repo { return model.worktreeRowCounts[repo.slug] ?? 0 }
        if let org = pick.org {
            return model.worktreeRowCounts.filter { $0.key.lowercased().hasPrefix(org.lowercased() + "/") }
                .values.reduce(0, +)
        }
        return model.allWorktreeRowCount
    }

    private func title(_ scope: BrowseScope?) -> some View {
        HStack(spacing: 10) {
            switch scope {
            case let .repo(repo)?:
                OrgTile(org: repo.org, color: repo.color, size: 24)
                Text(repo.name).font(Theme.ui(16, weight: .semibold)).lineLimit(1)
            case let scope?:
                OrgTile(org: scope.owner, color: Repo(org: scope.owner, name: "").color, size: 24)
                Text(scope.title).font(Theme.ui(16, weight: .semibold)).lineLimit(1)
            case nil:
                Image(systemName: "square.stack.3d.up").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 24, height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                        Theme.fg2, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2])
                    ))
                Text("All checkouts").font(Theme.ui(16, weight: .semibold)).lineLimit(1)
            }
        }
        .fixedSize()
    }

    /// main against origin, merging, green, and the hosts that also have the repo: facts, not buttons. Each one is
    /// whole
    /// or gone: when the row is tight the hosts go first, then main, then the readiness, then everything, never a
    /// clipped `mai…`.
    private func facts(_ record: RepoRecord) -> some View {
        let summary = model.repoSummary(of: record)
        return ViewThatFits(in: .horizontal) {
            factsRow(record, summary, readiness: true, hosts: true)
            factsRow(record, summary, readiness: true, hosts: false)
            factsRow(record, summary, readiness: true, hosts: false, main: false)
            factsRow(record, summary, readiness: false, hosts: false)
            Color.clear.frame(width: 0, height: 0)
        }
        .help(summary.mainLong ?? "main: not read yet")
    }

    private func factsRow(
        _ record: RepoRecord,
        _ summary: RepoSummary,
        readiness: Bool,
        hosts: Bool,
        main: Bool = true
    ) -> some View {
        let onGitHub = record.repo.org != "local"
        return HStack(spacing: 14) {
            if main, let main = summary.main { Text(main.text).foregroundStyle(ReposTone.color(main.tone)) }
            if onGitHub, readiness {
                let status = model.setupStatus(for: record.repo)
                ReadinessText(line: status.merging)
                ReadinessText(line: status.green)
            }
            if hosts, !summary.hosts.isEmpty {
                Text("also " + summary.hosts.map { "@\($0)" }.joined(separator: " ")).foregroundStyle(Theme.fg3)
            }
        }
        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }

    private func actions(_ record: RepoRecord?, onWorktrees: Bool) -> some View {
        HStack(spacing: 8) {
            GlyphButton(symbol: "arrow.clockwise", command: onWorktrees ? "repo.scan" : "browse.refresh")
            if let record {
                if record.repo.org != "local" {
                    GlyphButton(symbol: "arrow.up.right", command: "open.repo", target: .repo(record.repo))
                }
                if record.location.isLocal {
                    GlyphButton(symbol: "folder", command: "repo.reveal", target: .repo(record.repo))
                    GlyphButton(symbol: "wrench.and.screwdriver", command: "repo.toolchain", target: .repo(record.repo))
                }
                if record.repo.org != "local" {
                    GlyphButton(symbol: "gearshape", command: "repo.setup", target: .repo(record.repo))
                }
            }
        }
    }
}

/// An action as a glyph in a quiet square: the tooltip names the command and carries its key.
struct GlyphButton: View {
    let symbol: String
    let command: String
    var target: CommandTarget?

    var body: some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.fg2)
            .frame(width: 34, height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: command, target: target))
    }
}

/// The glyph-only `+` on the rail's Repos header: Add or clone.
struct AddRepoGlyph: View {
    var body: some View {
        Image(systemName: "plus").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.fg)
            .frame(width: 32, height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "repo.add"))
    }
}

/// A summary part's tone as a colour.
enum ReposTone {
    static func color(_ tone: RepoSummary.Tone) -> Color {
        switch tone {
        case .plain: Theme.fg2
        case .good: Theme.done
        case .warning: Theme.block
        case .dim: Theme.fg3
        }
    }
}
