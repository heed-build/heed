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
        HStack(spacing: 14) {
            title(scope)
            HStack(spacing: 2) {
                tab(.issues, selected: !onWorktrees && !onAutopilot && !onNotes, count: model.browse.scopeCount(scope))
                tab(.worktrees, selected: onWorktrees, count: worktreeCount(scope))
                tab(.autopilot, selected: onAutopilot, count: nil, running: model.autopilotRailCounts.running)
                if case .repo? = scope { tab(.notes, selected: onNotes, count: nil) }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            Spacer(minLength: 8)
            if !compact, let record { facts(record) }
            actions(record, onWorktrees: onWorktrees)
        }
        .padding(.horizontal, 20)
        .frame(height: 56)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .shotRegion(.repoHeader)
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

    private func tab(_ tab: BrowseTab, selected: Bool, count: Int?, running: Int = 0) -> some View {
        HStack(spacing: 5) {
            Text(tab.title).font(Theme.ui(12.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.fg : Theme.fg3)
            if let count { Text(verbatim: BrowseNumber.compact(count)).font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
            // Autopilot's tab says when heed is working: `1 running`, in the colour of work in progress.
            if running > 0 {
                Text(verbatim: "\(running) running").font(Theme.ui(12, weight: .semibold)).foregroundStyle(Theme.busy)
            }
        }
        .fixedSize()
        .padding(.horizontal, 13).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Theme.raised2 : .clear))
        .contentShape(Rectangle())
        .tap { model.openBrowseTab(tab.rawValue) }
        .help(selected ? tab.title : "\(tab.title)  \(model.keyText(for: "browse.tab", in: "browse"))")
    }

    /// main against origin, merging, green, and the hosts that also have the repo: facts, not buttons.
    private func facts(_ record: RepoRecord) -> some View {
        let summary = model.repoSummary(of: record)
        let onGitHub = record.repo.org != "local"
        return HStack(spacing: 14) {
            if let main = summary.main { Text(main.text).foregroundStyle(ReposTone.color(main.tone)) }
            if onGitHub {
                let readiness = model.setupStatus(for: record.repo)
                ReadinessText(line: readiness.merging)
                ReadinessText(line: readiness.green)
            }
            if !summary.hosts.isEmpty {
                Text("also " + summary.hosts.map { "@\($0)" }.joined(separator: " ")).foregroundStyle(Theme.fg3)
            }
        }
        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
        .help(summary.mainLong ?? "main: not read yet")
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
