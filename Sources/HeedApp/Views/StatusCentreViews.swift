import HeedCore
import SwiftUI

// The status bar's centre cluster, `[history][Run | ⌄][›_ :]`, and the diff well that hangs off its right edge.

/// The history glyph: opens the message log (`gm`). The dot on it is the worst severity among the messages not yet
/// seen in the log; opening the log reads them.
struct StatusHistoryButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let unread = model.notices.unreadSeverity
        HStack(spacing: 0) {
            IconButton(
                "clock.arrow.circlepath", Self.title(unread: model.notices.unreadCount, severity: unread),
                command: "notices.log", size: .inline, active: model.statusPopover == .log, ax: "status-history"
            )
            .overlay(alignment: .topTrailing) {
                if let unread {
                    Circle().fill(NoticeStyle.dot(unread)).frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(Theme.canvas, lineWidth: 1.5))
                        .offset(x: -1, y: 2)
                }
            }
            KeyCap(text: model.keyText(for: "notices.log"))
        }
    }

    static func title(unread: Int, severity: NoticeSeverity?) -> String {
        guard let severity, unread > 0 else { return "Messages" }
        return "Messages: \(unread) new, the worst \(severity.title.lowercased())"
    }
}

extension NoticeStyle {
    /// The history glyph's dot: grey for info, amber for a warning, red for an error.
    static func dot(_ severity: NoticeSeverity) -> Color {
        switch severity {
        case .info: Theme.fg3
        case .warn: Theme.block
        case .error: Theme.err
        }
    }
}

/// `[▶ Run | ⌄]`: a raised split button at rest (static: it moves on hover and while a run goes). The left half runs
/// the last task; ⌄ opens the picker. A run in progress is one sunken capsule with the elapsed time. After a run the
/// shell stays, holds the verdict and the time, and says Run again on hover. `RunSplit` decides each face.
struct StatusRunSplit: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let dropWord: Bool
    @State private var hoverLeft = false
    @State private var hoverMenu = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: ShotMode.active ? 3600 : 1)) { _ in
            if let control = model.runControl { content(control) }
        }
        .task(id: model.currentSession?.id) { model.readTasksForControl() }
    }

    @ViewBuilder private func content(_ control: (state: RunControl.State, worktree: String, held: String?))
        -> some View
    {
        let duration = RunSplit.lastDuration(of: model.currentRuns?.tabs ?? [])
        let face = RunSplit.face(control.state, duration: duration, hovering: hoverLeft)
        let running = face.menuCommand == nil
        let shape = Capsule()
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                glyph(face)
                if let word = face.word, !dropWord || face.time == nil && face.word == "Run again" {
                    Text(word).foregroundStyle(Theme.fg)
                }
                if let time = face.time { Text(time).font(Theme.ui(12.5).monospacedDigit()).foregroundStyle(Theme.fg2) }
            }
            .padding(.leading, 10).padding(.trailing, running ? 12 : 8)
            .frame(height: 24)
            .contentShape(Rectangle())
            .tap(radius: 12, hover: false, enabled: face.enabled) {
                model.clickHint(CommandInvocation(name: face.command))
            }
            .onHover { hoverLeft = $0 }
            .help(tooltip(face.title, face.command, held: control.held))
            .axID("status-run")
            if face.menuCommand != nil {
                Rectangle().fill(Theme.fg.opacity(0.2)).frame(width: 1, height: 24)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.fg2)
                    .frame(width: 22, height: 24)
                    .contentShape(Rectangle())
                    .tap(radius: 12, hover: false, enabled: face.enabled) {
                        model.clickHint(CommandInvocation(name: "task.run"))
                    }
                    .onHover { hoverMenu = $0 }
                    .help(tooltip("Pick a task to run", "task.run", held: control.held))
                    .axID("status-run-menu")
            }
        }
        .font(Theme.ui(12.5, weight: .medium))
        .lineLimit(1).fixedSize()
        .background {
            if face.shell == .sunken {
                Sunken(radius: 12)
            } else {
                shape.fill(Theme.raised)
                    .overlay { if hoverLeft || hoverMenu { shape.fill(Theme.fg.opacity(0.06)) } }
            }
        }
        .overlay { if face.shell == .raised { shape.strokeBorder(Theme.hairline2, lineWidth: 1) } }
        .clipShape(shape)
        .opacity(face.enabled ? 1 : 0.55)
    }

    @ViewBuilder private func glyph(_ face: RunSplit.Face) -> some View {
        let verdict: Color = face.glyph == .cross ? Theme.err : Theme.done
        switch face.glyph {
        case .playBusy: WorkingGlyphView(size: 11)
        case .play:
            Image(systemName: "play.fill").font(.system(size: 10))
                .foregroundStyle(face
                    .verdict ? (model.runControl?.state.isFailure == true ? Theme.err : Theme.done) : Theme.fg2)
                .symbolEffect(.pulse, isActive: hoverLeft && !reduceMotion && !ShotMode.active)
        case .stop: Image(systemName: "stop.fill").font(.system(size: 10)).foregroundStyle(Theme.busy)
        case .tick: Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(verdict)
        case .cross: Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(verdict)
        case .stopped: Image(systemName: "stop.fill").font(.system(size: 9)).foregroundStyle(Theme.fg3)
        }
    }

    private func tooltip(_ title: String, _ command: String, held: String?) -> String {
        if let held { return held }
        let key = model.keyText(for: command)
        return key.hasPrefix(":") ? title : "\(title) (\(key))"
    }
}

private extension RunControl.State {
    var isFailure: Bool { if case .failed = self { true } else { false } }
}

/// `›_ :`: the command line's button, with its key always showing.
struct StatusCommandsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            IconButton("terminal", "Commands", command: "mode.command", size: .inline, ax: "status-commands")
            StatusKeycap(text: model.keyText(for: "mode.command"))
        }
    }
}

/// The whole centre cluster. A session without a worktree has no Run.
struct StatusCentreCluster: View {
    @Environment(AppModel.self) private var model
    let dropped: Set<StatusBarLadder.Step>
    let showsRun: Bool

    var body: some View {
        HStack(spacing: 14) {
            StatusHistoryButton()
            if showsRun { StatusRunSplit(dropWord: dropped.contains(.runWord)) }
            if !dropped.contains(.commands) { StatusCommandsButton() }
        }
    }
}

/// The diff in its sunken well: a git-diff glyph, the proportion bar, `+12.4k −980`, a file glyph and its count; no
/// words. With nothing changed the well and its colours go and only the glyph stays. A click opens the diff (`gd`).
struct StatusDiffWell: View {
    @Environment(AppModel.self) private var model
    let diff: StatusElements.Diff
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        let well = DiffWell(diff)
        Group {
            if well.isZero {
                Image(systemName: "plus.forwardslash.minus").font(.system(size: 11)).foregroundStyle(Theme.fg4)
                    .frame(height: 24)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "plus.forwardslash.minus").font(.system(size: 11)).foregroundStyle(Theme.fg2)
                    if !dropped.contains(.diffBar) { bar(well) }
                    HStack(spacing: 6) {
                        Text(well.addedText).foregroundStyle(Theme.done)
                        Text(well.removedText).foregroundStyle(Theme.err)
                    }
                    .font(Theme.ui(12, weight: .medium).monospacedDigit())
                    if !dropped.contains(.diffFiles) {
                        HStack(spacing: 3) {
                            Image(systemName: "doc").font(.system(size: 10))
                            Text(well.filesText).font(Theme.ui(11.5).monospacedDigit())
                        }
                        .foregroundStyle(Theme.fg2)
                    }
                }
                .padding(.horizontal, 9).frame(height: 24)
                .background { Sunken(radius: 7) }
            }
        }
        .fixedSize()
        .clickRuns(CommandInvocation(name: "overlay.diff"))
        .help("\(well.spoken) (\(model.keyText(for: "overlay.diff")))")
        .accessibilityLabel(well.spoken)
        .axID("status-diff")
    }

    private func bar(_ well: DiffWell) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                Capsule().fill(Theme.done).frame(width: max(2, geometry.size.width * well.addedShare - 0.5))
                Capsule().fill(Theme.err)
            }
        }
        .frame(width: 44, height: 4)
    }
}
