import HeedCore
import SwiftUI

/// The head of Browse's one content island: the title with how many (the scope's tile and name at 20 pt, the count
/// quiet beside it), at the right how the repo stands and its actions as glyphs (boards review3); under it the
/// sub-views as the tab capsule (Issues & PRs, Worktrees, Autopilot, How we work) and, on the issues list, the query's
/// field. Half and third widths drop the facts and put the field under the tabs.
struct BrowseRepoHeader: View {
    @Environment(AppModel.self) private var model
    let layout: BrowseLayout
    /// The issues and PRs list is under it: it has the filter field.
    let issues: Bool

    private var compact: Bool { layout != .wide }

    var body: some View {
        let scope = model.browse.scope
        let onWorktrees = model.view == .repos
        let onAutopilot = model.view.isAutopilotTab || model.view == .watch || model.view == .autopilotDone
        let onNotes = model.view == .notes
        let record = repoRecord(scope)
        let selected = onWorktrees ? BrowseTab.worktrees : onAutopilot ? .autopilot : onNotes ? .notes : .issues
        let tabs = SegmentedTabs(items: items(scope), selection: selected.rawValue) { model.openBrowseTab($0) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                title(scope)
                if issues { BrowseCount(part: .figures) }
                Spacer(minLength: 8)
                if !compact, let record { facts(record) }
                actions(record, onWorktrees: onWorktrees, issues: issues)
            }
            if compact || !issues {
                HStack(spacing: 0) {
                    tabs
                    Spacer(minLength: 8)
                }
                if issues { BrowseFilterField() }
            } else {
                // The tabs keep their width; the field takes the rest of the row.
                HStack(alignment: .top, spacing: 14) {
                    tabs.fixedSize()
                    BrowseFilterField()
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 14)
        .shotRegion(.repoHeader)
    }

    /// The tabs of a repo as the button group's items: Issues & PRs, Worktrees, Autopilot (a live dot when heed is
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
                live: tab == .autopilot && running > 0,
                help: (on ? tab.title : "\(tab.title)  \(model.keyText(for: "browse.tab", in: "browse"))")
                    + (tab == .autopilot && running > 0 ? ": \(running) running" : "")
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
                Text(repo.name).font(Theme.ui(20, weight: .semibold)).lineLimit(1)
            case let scope?:
                OrgTile(org: scope.owner, color: Repo(org: scope.owner, name: "").color, size: 24)
                Text(scope.title).font(Theme.ui(20, weight: .semibold)).lineLimit(1)
            case nil:
                Image(systemName: "square.stack.3d.up").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.fg2)
                    .frame(width: 24, height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                        Theme.fg2, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2])
                    ))
                Text("All checkouts").font(Theme.ui(20, weight: .semibold)).lineLimit(1)
            }
        }
        .fixedSize()
    }

    /// main against origin, merging, green, and the hosts that also have the repo: one group of quiet items, each led
    /// by a glyph. Facts, not buttons. Each item is whole or gone: when the row is tight the hosts go first, then
    /// main, then the readiness, then everything, never a clipped `mai…`.
    private func facts(_ record: RepoRecord) -> some View {
        let summary = model.repoSummary(of: record)
        return ViewThatFits(in: .horizontal) {
            cluster(record, summary, readiness: true, hosts: true)
            cluster(record, summary, readiness: true, hosts: false)
            cluster(record, summary, readiness: true, hosts: false, main: false)
            cluster(record, summary, readiness: false, hosts: false)
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private func cluster(
        _ record: RepoRecord, _ summary: RepoSummary, readiness: Bool, hosts: Bool, main: Bool = true
    ) -> some View {
        var items: [StatusItem] = []
        if main, let main = summary.main {
            items.append(StatusItem(
                glyph: "arrow.triangle.branch", text: main.text, tint: ReposTone.color(main.tone),
                help: summary.mainLong ?? "main: not read yet"
            ))
        }
        if readiness, record.repo.org != "local" {
            let status = model.setupStatus(for: record.repo)
            for line in [status.merging, status.green] {
                items.append(StatusItem(
                    glyph: RepoStatusCluster.glyph(line.state), text: RepoStatusCluster.short(line.text),
                    tint: Self.tint(line.state), help: line.text
                ))
            }
        }
        if hosts, !summary.hosts.isEmpty {
            items.append(StatusItem(
                glyph: "desktopcomputer", text: "also " + summary.hosts.map { "@\($0)" }.joined(separator: " "),
                tint: Theme.fg3, help: "Also on these hosts"
            ))
        }
        return StatusCluster(items: items)
    }

    private static func tint(_ state: RepoSetupStatus.State) -> Color {
        switch state {
        case .notSetUp: Theme.fg3
        case .off: Theme.fg2
        case .ok: Theme.done
        case .warning: Theme.block
        }
    }

    private func actions(_ record: RepoRecord?, onWorktrees: Bool, issues: Bool) -> some View {
        HStack(spacing: 2) {
            if issues { IconButton("arrow.up.arrow.down", "Sort", command: "browse.sort", size: .prominent) }
            IconButton(
                "arrow.clockwise",
                "Refresh",
                command: onWorktrees ? "repo.scan" : "browse.refresh",
                size: .prominent
            )
            if let record {
                if record.repo.org != "local" {
                    IconButton(
                        "arrow.up.right",
                        "Open on GitHub",
                        command: "open.repo",
                        target: .repo(record.repo),
                        size: .prominent
                    )
                }
                if record.location.isLocal {
                    IconButton(
                        "folder",
                        "Reveal in Finder",
                        command: "repo.reveal",
                        target: .repo(record.repo),
                        size: .prominent
                    )
                    IconButton(
                        "wrench.and.screwdriver", "Toolchain", command: "repo.toolchain", target: .repo(record.repo),
                        size: .prominent
                    )
                }
                if record.repo.org != "local" {
                    IconButton(
                        "gearshape",
                        "Repo setup",
                        command: "repo.setup",
                        target: .repo(record.repo),
                        size: .prominent
                    )
                }
            }
        }
    }
}

/// One item of the status cluster: a glyph and a few words, its tooltip the whole line.
struct StatusItem: Identifiable {
    var id: String { glyph + text }
    let glyph: String
    let text: String
    let tint: Color
    let help: String
}

/// The repo header's status: one group, its items led by a glyph and set apart by hairlines.
struct StatusCluster: View {
    let items: [StatusItem]

    var body: some View {
        if !items.isEmpty {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Theme.hairline2.frame(width: 1, height: 14) }
                    HStack(spacing: 6) {
                        Image(systemName: item.glyph).font(.system(size: 11.5)).foregroundStyle(item.tint)
                        Text(item.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .help(item.help)
                }
            }
            .frame(height: 32)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2, lineWidth: 1))
            .fixedSize()
        }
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
