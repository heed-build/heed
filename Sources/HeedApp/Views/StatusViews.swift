import HeedCore
import SwiftUI

/// What the status card says beside the crumb: the newest message as a pill (grey info, amber warning, red error), its
/// source as a small word. Design board status-notices.
struct NoticePill: View {
    @Environment(AppModel.self) private var model
    let notice: StatusNotice

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: NoticeStyle.glyph(notice.severity)).font(.system(size: 10.5, weight: .semibold))
            Text(notice.text).lineLimit(1).truncationMode(.middle)
            Text(notice.source).font(Theme.ui(10.5)).opacity(0.7).fixedSize()
        }
        .font(Theme.ui(12))
        .foregroundStyle(NoticeStyle.color(notice.severity))
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Capsule().fill(NoticeStyle.wash(notice.severity)))
        .clickRuns(CommandInvocation(name: "notices.log"))
        .help(
            "\(notice.severity.title) from \(notice.source). Click or \(model.keyText(for: "notices.log")) opens the message log."
        )
        .axID("status-notice")
    }
}

enum NoticeStyle {
    static func glyph(_ severity: NoticeSeverity) -> String {
        switch severity {
        case .info: "info.circle"
        case .warn: "exclamationmark.triangle"
        case .error: "xmark.circle"
        }
    }

    static func color(_ severity: NoticeSeverity) -> Color {
        switch severity {
        case .info: Theme.fg2
        case .warn: Theme.block
        case .error: Theme.err
        }
    }

    static func wash(_ severity: NoticeSeverity) -> Color {
        switch severity {
        case .info: Theme.raised2
        case .warn: Theme.block.opacity(0.14)
        case .error: Theme.err.opacity(0.14)
        }
    }
}

/// The errors and warnings the card keeps as counts on the right; a click opens the log.
struct NoticeCounts: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let errors = model.notices.errorCount
        let warnings = model.notices.warningCount
        if errors + warnings > 0 {
            HStack(spacing: 6) {
                if errors > 0 { count(.error, errors) }
                if warnings > 0 { count(.warn, warnings) }
            }
            .clickRuns(CommandInvocation(name: "notices.log"))
            .help("The message log (\(model.keyText(for: "notices.log")))")
            .axID("status-counts")
        }
    }

    private func count(_ severity: NoticeSeverity, _ number: Int) -> some View {
        HStack(spacing: 5) {
            Image(systemName: NoticeStyle.glyph(severity)).font(.system(size: 10, weight: .semibold))
            Text("\(number)").font(Theme.ui(11.5, weight: .medium))
        }
        .foregroundStyle(NoticeStyle.color(severity))
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Capsule().fill(NoticeStyle.wash(severity)))
    }
}

/// The worktree element: a folder glyph, the path cut from the left, and how far it is from its upstream. A click
/// opens its menu.
struct StatusWorktreeButton: View {
    @Environment(AppModel.self) private var model
    let worktree: Worktree

    var body: some View {
        let element = StatusElements.Worktree(
            path: worktree.path, ahead: worktree.status?.ahead ?? 0, behind: worktree.status?.behind ?? 0
        )
        HStack(spacing: 7) {
            Image(systemName: "folder").font(.system(size: 10.5))
            Text(element.shown(columns: 34)).lineLimit(1).truncationMode(.head)
            if worktree.status != nil { Text(element.counts).foregroundStyle(Theme.fg3) }
        }
        .font(Theme.mono(11.5))
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(model.statusPopover == .worktree ? Theme.raised2 : Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .fixedSize()
        .clickRuns(CommandInvocation(name: "worktree.menu"))
        .help("\(worktree.path)\nWhere the session works (\(model.keyText(for: "worktree.menu")))")
        .axID("status-worktree")
    }
}

/// The diff element: files, additions, deletions. A click opens the diff (`gd`).
struct StatusDiffButton: View {
    @Environment(AppModel.self) private var model
    let diff: StatusElements.Diff

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "plus.forwardslash.minus").font(.system(size: 10.5))
            Text(diff.filesText)
            Text(diff.addedText).foregroundStyle(Theme.done)
            Text(diff.removedText).foregroundStyle(Theme.err)
        }
        .font(Theme.ui(12))
        .foregroundStyle(Theme.fg2)
        .fixedSize()
        .clickRuns(CommandInvocation(name: "overlay.diff"))
        .help("What the session changed against its base (\(model.keyText(for: "overlay.diff")))")
        .axID("status-diff")
    }
}

/// The message log over the status card's right end: every message of this session with its source and age.
struct NoticeLogPopover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let listed = model.notices.listed(model.noticeFilter)
        let now = ShotMode.active ? ShotRunner.instant : Date()
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Messages").font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("this session").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 12)
                HStack(spacing: 2) {
                    ForEach(NoticeFilter.allCases, id: \.self) { filter in tab(filter) }
                }
            }
            .padding(.bottom, 12)
            if listed.isEmpty {
                Text(model.notices.notices.isEmpty ? "Nothing has been said this session." : "Nothing under this tab.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).padding(.vertical, 18)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(listed.prefix(12)) { notice in row(notice, now: now) }
                }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.top, 8)
            HStack(spacing: 18) {
                action("Copy all", "notices.copy")
                action("Clear", "notices.clear")
                Spacer()
                HStack(spacing: 6) {
                    KeyCap(text: model.keyText(for: "notices.log", in: "statuslog"))
                    Text("close").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .clickRuns(CommandInvocation(name: "notices.log"))
            }
            .padding(.top, 10)
        }
        .padding(16)
        .frame(width: 600, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.shadow(0.45), radius: 18)
        .shotRegion(.noticeLog)
        .axID("notice-log")
    }

    private func tab(_ filter: NoticeFilter) -> some View {
        let on = model.noticeFilter == filter
        return HStack(spacing: 5) {
            Text(filter.title)
            Text("\(model.notices.tabCount(filter))").foregroundStyle(on ? Theme.fg2 : Theme.fg3)
        }
        .font(Theme.ui(12, weight: on ? .semibold : .regular))
        .foregroundStyle(on ? Theme.fg : Theme.fg3)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Capsule().fill(on ? Theme.raised2 : .clear))
        .tap { model.setNoticeFilter(filter) }
    }

    private func row(_ notice: StatusNotice, now: Date) -> some View {
        HStack(spacing: 10) {
            Image(systemName: NoticeStyle.glyph(notice.severity)).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NoticeStyle.color(notice.severity)).frame(width: 16)
            Text(notice.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(notice.source).font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                .padding(.horizontal, 8).frame(height: 20)
                .background(Capsule().fill(Theme.raised))
            Text(NoticeAge.text(from: notice.at, to: now)).font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
                .frame(width: 34, alignment: .trailing)
        }
        .frame(height: 34)
    }

    private func action(_ title: String, _ command: String) -> some View {
        HStack(spacing: 6) {
            Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            KeyCap(text: model.keyText(for: command, in: "statuslog"))
        }
        .clickRuns(CommandInvocation(name: command))
    }
}

/// The worktree's menu over the status card: where it is, then what to do with it. Update and Push only fast-forward
/// and push the session's own branch, each behind a confirmation.
struct WorktreeMenuPopover: View {
    @Environment(AppModel.self) private var model
    let worktree: Worktree

    var body: some View {
        let status = worktree.status
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Paths.abbreviate(worktree.path)).font(Theme.mono(12.5, weight: .medium)).foregroundStyle(Theme.fg)
                    .lineLimit(1).truncationMode(.head)
                Text(summary(status)).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 10)
            ForEach(Array(model.worktreeMenuEntries.enumerated()), id: \.offset) { index, entry in
                if entry.separated { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 5) }
                row(entry, selected: index == model.worktreeMenuCursor)
            }
        }
        .padding(16)
        .frame(width: 400, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.shadow(0.45), radius: 18)
        .shotRegion(.worktreeMenu)
        .axID("worktree-menu")
    }

    private func summary(_ status: WorktreeStatus?) -> String {
        let branch = worktree.branch ?? "detached HEAD"
        guard let status else { return branch }
        var parts = [branch]
        if let upstream = status.upstream {
            parts
                .append(status
                    .behind == 0 ? "up to date with \(upstream)" : "\(status.behind) commits behind \(upstream)")
            parts.append(status.ahead == 0 ? "nothing to push" : "\(status.ahead) to push")
        } else {
            parts.append("not pushed yet")
        }
        return parts.joined(separator: " · ")
    }

    private func row(_ entry: WorktreeMenu.Entry, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: Self.glyph(entry.command)).font(.system(size: 11.5)).frame(width: 18)
            Text(entry.title)
            if let detail = entry.detail { Text(detail).foregroundStyle(Theme.fg3) }
            Spacer(minLength: 8)
            KeyCap(text: model.keyText(for: entry.command, in: "statusworktree"))
        }
        .font(Theme.ui(13))
        .foregroundStyle(entry.enabled ? Theme.fg : Theme.fg3)
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Theme.raised2 : .clear))
        .contentShape(Rectangle())
        .tap { if entry.enabled { model.clickHint(CommandInvocation(name: entry.command)) } }
    }

    private static func glyph(_ command: String) -> String {
        switch command {
        case "worktree.reveal": "folder"
        case "worktree.copy": "doc.on.doc"
        case "worktree.shell": "terminal"
        case "worktree.editor": "pencil"
        case "worktree.update": "arrow.down"
        default: "arrow.up"
        }
    }
}
