import HeedCore
import SwiftUI

// The status bar's left section: [mode, session key, stepper] | [crumb] | [sync], the groups split by short hairlines
// and the names set above the rest (design-r2/statusbar4, C3: "hairlines and type").

/// A keycap the status bar always shows (the hints, the stepper's j and k): quiet at rest, HINT's teal in HINT.
struct StatusKeycap: View {
    @Environment(AppModel.self) private var model
    let text: String

    var body: some View {
        let hint = model.mode == .hint
        Text(text)
            .font(Theme.mono(10.5))
            .foregroundStyle(hint ? Theme.hint : Theme.fg2)
            .padding(.horizontal, 5)
            .background(RoundedRectangle(cornerRadius: 4).fill(hint ? Theme.hint.opacity(0.09) : Theme.keyCap))
            .overlay(RoundedRectangle(cornerRadius: 4)
                .strokeBorder(hint ? Theme.hint.opacity(0.4) : Theme.keyCapBorder))
            .fixedSize()
    }
}

/// The short vertical hairline between two groups of the left section.
struct StatusSeparator: View {
    var body: some View {
        Rectangle().fill(Theme.fg.opacity(0.2)).frame(width: 1, height: 14)
    }
}

/// `3 of 14` between the keys that move it: j and k keycaps in NORMAL; larger chevron buttons in every other mode.
struct StatusStepperView: View {
    @Environment(AppModel.self) private var model
    let stepper: StatusStepper
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        let keycaps = StatusStepper.usesKeycaps(model.mode) && !model.filtering
        HStack(spacing: 7) {
            if keycaps {
                if !dropped.contains(.stepperKeys) { StatusKeycap(text: model.keyText(for: "row.prev")).stepperHit(
                    "row.prev",
                    model
                ) }
            } else {
                IconButton(
                    "chevron.left", "The one before", command: "row.prev", size: .inline, ax: "status-stepper-prev"
                )
            }
            Text(stepper.text(short: dropped.contains(.stepperWords)))
                .font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.fg).lineLimit(1).fixedSize()
            if keycaps {
                if !dropped.contains(.stepperKeys) { StatusKeycap(text: model.keyText(for: "row.next")).stepperHit(
                    "row.next",
                    model
                ) }
            } else {
                IconButton(
                    "chevron.right", "The one after", command: "row.next", size: .inline, ax: "status-stepper-next"
                )
            }
        }
        .axID("status-stepper")
    }
}

private extension View {
    func stepperHit(_ command: String, _ model: AppModel) -> some View {
        clickRuns(CommandInvocation(name: command))
            .help("\(command == "row.next" ? "The next one" : "The one before") (\(model.keyText(for: command)))")
    }
}

/// Where the session works: `@mac [tile] curb › [folder] fix-redirect-loop › [branch] other  [PR] #44`. The names are
/// primary (13 pt, the worktree semibold) and everything else is secondary. One click target: it opens the worktree
/// menu
/// (`gp`). The branch is here only when it is not the one the worktree was made for.
struct StatusCrumbView: View {
    @Environment(AppModel.self) private var model
    let crumb: StatusCrumb
    let repo: Repo?
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        HStack(spacing: 6) {
            if let host = crumb.host {
                let palette = HostPalette.color(for: host, configured: model.config.hosts[host]?.color)
                Text("@\(host)").font(Theme.ui(11)).foregroundStyle(palette.foreground)
                    .padding(.trailing, 2)
            }
            if let repo { OrgTile(org: repo.org, color: repo.color, size: 15) }
            if !dropped.contains(.repoName) {
                Text(crumb.repo).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg)
            }
            if let folder = crumb.folder {
                chevron
                Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                Text(folder).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                    .truncationMode(.tail)
                    .frame(
                        maxWidth: dropped.contains(.folderTo70) ? 70 : dropped.contains(.folderTo128) ? 128 : 220,
                        alignment: .leading
                    )
                    .fixedSize(
                        horizontal: !(dropped.contains(.folderTo70) || dropped.contains(.folderTo128)),
                        vertical: true
                    )
            }
            if let branch = crumb.branch {
                chevron
                Image(systemName: crumb.detached ? "smallcircle.filled.circle" : "arrow.triangle.branch")
                    .font(.system(size: 11)).foregroundStyle(Theme.fg3)
                Text(branch).font(Theme.ui(11)).foregroundStyle(Theme.fg2).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 150, alignment: .leading)
            }
            if let pr = crumb.pr, !dropped.contains(.prSegment) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.pull").font(.system(size: 10))
                    if !dropped.contains(.prNumber) { Text("#\(pr)").font(Theme.ui(11).monospacedDigit()) }
                }
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 7).frame(height: 18)
                .background(Capsule().fill(Theme.fg.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Theme.fg.opacity(0.09)))
                .padding(.leading, 4)
            }
            KeyCap(text: model.keyText(for: "worktree.menu"))
        }
        .lineLimit(1)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .heedSelected(model.statusPopover == .worktree, radius: 7)
        .fixedSize()
        .clickRuns(CommandInvocation(name: "worktree.menu"))
        .help(
            "\(model.statusWorktree?.path ?? crumb.repo)\nWhere the session works (\(model.keyText(for: "worktree.menu")))"
        )
        .axID("status-crumb")
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.fg3)
    }
}

/// The sync as its own quiet button: a glyph tinted by how far the worktree is from its upstream, a dot for changes not
/// committed. Its tooltip says the numbers (`ahead 2, behind 0, 3 files changed`). A click opens the worktree menu on
/// update or push (`gz`).
struct StatusSyncButton: View {
    @Environment(AppModel.self) private var model
    let sync: StatusSync
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        HStack(spacing: 0) {
            IconButton(
                sync.hasUpstream ? "arrow.triangle.2.circlepath" : "icloud.and.arrow.up",
                "Sync: \(sync.card)", command: "worktree.sync", size: .inline, tint: tint, ax: "status-sync"
            )
            .overlay(alignment: .topTrailing) {
                if sync.showsDot, !dropped.contains(.dirtyDot) {
                    Circle().fill(Theme.block).frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(Theme.canvas, lineWidth: 1.5))
                        .offset(x: -2, y: 2)
                }
            }
            KeyCap(text: model.keyText(for: "worktree.sync"))
        }
    }

    private var tint: Color? {
        switch sync.tone {
        case .behind: Theme.block
        case .ahead: Theme.busy
        case .quiet, .noUpstream, .dirty: nil
        }
    }
}
