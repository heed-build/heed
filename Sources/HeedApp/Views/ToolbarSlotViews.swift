import HeedCore
import SwiftUI

// The title bar's centred slot (`ToolbarSlot`): the view's main action in one glass capsule, 28 pt controls in a 5 pt
// padding. Sessions: the Run split; Browse: refresh and how long ago it synced; Goals: New goal; Recall: New ask.

/// The slot's capsule and what it holds for `content`. `form` is `.labels` (the words) or `.glyph`.
struct ToolbarSlotView: View {
    @Environment(AppModel.self) private var model
    let content: ToolbarSlot.Content
    let tab: ToolbarSlot.Tab
    let form: ToolbarSlot.Form

    var body: some View {
        HStack(spacing: 0) {
            switch content {
            case .run: ToolbarRunSplit(dropWord: form != .labels)
            case .refresh: refresh
            case .newGoal, .newAsk:
                if let command = ToolbarSlot.command(content, tab: tab), let label = ToolbarSlot.label(content) {
                    IconButton(
                        "plus", label, command: command, label: form == .labels ? label : nil,
                        ax: content == .newGoal ? "toolbar-new-goal" : "toolbar-new-ask"
                    )
                }
            case .empty: EmptyView()
            }
        }
        .padding(5)
        .frame(minWidth: CGFloat(SegmentedMetrics.trackHeight), minHeight: CGFloat(SegmentedMetrics.trackHeight))
        .chromeGlass(in: Capsule(style: .continuous)) { SegmentedTrack() }
        .fixedSize()
        .shotRegion(.toolbarSlot)
    }

    @ViewBuilder private var refresh: some View {
        let sync = model.toolbarSync(tab)
        let text = ToolbarSlot.syncText(sync)
        let command = ToolbarSlot.command(.refresh, tab: tab) ?? "browse.refresh"
        IconButton(
            "arrow.clockwise", text.map { "Refresh (\($0))" } ?? "Refresh", command: command,
            tint: ToolbarSlot.syncIsWarning(sync) ? Theme.block : nil, busy: sync == .syncing,
            label: form == .labels ? text : nil, ax: "toolbar-refresh"
        )
    }
}

extension AppModel {
    /// What the refresh says: Browse's last fetch, or the tracked PRs' last poll.
    func toolbarSync(_ tab: ToolbarSlot.Tab) -> ToolbarSlot.Sync {
        if tab == .pulls {
            if syncing { return .syncing }
            if github.status.isOffline { return .offline }
            guard let synced = githubNow.syncedAt else { return .unknown }
            if case let .partial(hidden, _) = github.status {
                return .synced(age: Clock.relative(synced), hidden: hidden, partial: hidden == 0)
            }
            return .synced(age: Clock.relative(synced))
        }
        switch browse.load {
        case .loading: return .syncing
        case .failed: return .failed
        case .idle:
            guard let fetched = browse.meta?.fetchedAt else { return .unknown }
            return .synced(age: Clock.relative(fetched))
        }
    }

    /// The tab the slot belongs to, from the view on screen (Settings shows none).
    var toolbarTab: ToolbarSlot.Tab {
        if settingsShown { return .none }
        switch view {
        case .sessions, .trace: return .sessions
        case .browse: return .browse
        case .prs: return .pulls
        case .goals: return .goals
        case .recall: return .recall
        default: return .none
        }
    }
}

/// `[▶ Run | ⌄]` in the capsule: flat at rest (a raised shell inside a glass capsule would be a container in a
/// container; it moves on hover and while a run goes). The left half runs the last task; ⌄ opens the picker. A run in
/// progress is one sunken pill with the elapsed time. After a run the face holds the verdict and the time, and says
/// Run again on hover. `RunSplit` decides each face.
struct ToolbarRunSplit: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let dropWord: Bool
    /// Zen's status line: full ink, the word `Run` or the task's name always shown, and a picker that opens with no
    /// task.
    var zen = false
    @State private var hoverLeft = false
    @State private var hoverMenu = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: ShotMode.active ? 3600 : 1)) { _ in
            if let control = model.runControl { content(control) }
        }
    }

    @ViewBuilder private func content(_ control: (state: RunControl.State, worktree: String, held: String?))
        -> some View
    {
        let duration = RunSplit.lastDuration(of: model.currentRuns?.tabs ?? [])
        let face = zenFace(RunSplit.face(control.state, duration: duration, hovering: hoverLeft), control.state)
        let running = face.menuCommand == nil
        let radius = IconButtonSpec.radius(.regular)
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                glyph(face)
                if zen {
                    Text(face.word == "Run again" ? "Run again" : RunSplit.zenLabel(control.state))
                        .foregroundStyle(Theme.fg)
                } else if let word = face.word, !dropWord || face.time == nil && face.word == "Run again" {
                    Text(word).foregroundStyle(Theme.fg)
                }
                if let time = face.time { Text(time).font(Theme.ui(12.5).monospacedDigit()).foregroundStyle(Theme.fg2) }
            }
            .padding(.horizontal, running ? 12 : 10)
            .frame(height: 28)
            .background { if hoverLeft { RoundedRectangle(cornerRadius: radius).fill(Theme.fg.opacity(0.06)) } }
            .contentShape(Rectangle())
            .tap(radius: radius, hover: false, enabled: face.enabled) {
                model.clickHint(CommandInvocation(name: face.command))
            }
            .onHover { hoverLeft = $0 }
            .help(tooltip(face.title, face.command, held: control.held))
            .accessibilityLabel(face.title)
            .axID("toolbar-run")
            if face.menuCommand != nil {
                Rectangle().fill(Theme.fg.opacity(0.15)).frame(width: 1, height: 14)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(zen ? Theme.fg : Theme.fg2)
                    .frame(width: 25, height: 28)
                    .background { if hoverMenu { RoundedRectangle(cornerRadius: radius).fill(Theme.fg.opacity(0.06)) } }
                    .contentShape(Rectangle())
                    .tap(radius: radius, hover: false, enabled: face.enabled) {
                        model.clickHint(CommandInvocation(name: "task.run"))
                    }
                    .onHover { hoverMenu = $0 }
                    .help(tooltip("Pick a task to run", "task.run", held: control.held))
                    .accessibilityLabel("Pick a task to run")
                    .axID("toolbar-run-menu")
            }
        }
        .font(Theme.ui(12.5, weight: .medium))
        .lineLimit(1).fixedSize()
        .background { if face.shell == .sunken { Sunken(radius: 14) } }
        .clipShape(Capsule())
        .opacity(face.enabled ? 1 : 0.55)
    }

    private func zenFace(_ face: RunSplit.Face, _ state: RunControl.State) -> RunSplit.Face {
        var face = face
        if zen { face.enabled = RunSplit.zenEnabled(state) }
        return face
    }

    @ViewBuilder private func glyph(_ face: RunSplit.Face) -> some View {
        let verdict: Color = face.glyph == .cross ? Theme.err : Theme.done
        switch face.glyph {
        case .playBusy: WorkingGlyphView(size: 11)
        case .play:
            Image(systemName: "play.fill").font(.system(size: 10))
                .foregroundStyle(face
                    .verdict ? (model.runControl?.state.isFailure == true ? Theme.err : Theme.done) :
                    (zen ? Theme.fg : Theme.fg2))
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

/// The `⋯` menu's entries for a folded slot: the Run split's halves (or, while a run goes, its Runs card and Stop), a
/// refresh, New goal or New ask; each with its key.
struct ToolbarSlotMenuItems: View {
    @Environment(AppModel.self) private var model
    let content: ToolbarSlot.Content
    let tab: ToolbarSlot.Tab

    var body: some View {
        switch content {
        case .run:
            if let control = model.runControl {
                let duration = RunSplit.lastDuration(of: model.currentRuns?.tabs ?? [])
                let face = RunSplit.face(control.state, duration: duration, hovering: false)
                if face.menuCommand == nil {
                    item(face.title, face.command)
                    item(RunSplit.face(control.state, duration: duration, hovering: true).title, "task.stop")
                } else {
                    item(control.held ?? face.title, face.command, enabled: face.enabled)
                    item("Pick a task to run", "task.run", enabled: face.enabled)
                }
            }
        case .refresh:
            item("Refresh", ToolbarSlot.command(.refresh, tab: tab) ?? "browse.refresh")
        case .newGoal, .newAsk:
            if let command = ToolbarSlot.command(content, tab: tab), let label = ToolbarSlot.label(content) {
                item(label, command)
            }
        case .empty: EmptyView()
        }
    }

    private func item(_ title: String, _ command: String, enabled: Bool = true) -> some View {
        let key = model.keyText(for: command)
        return Button(key.isEmpty || key.hasPrefix(":") ? title : "\(title) (\(key))") {
            model.perform(CommandInvocation(name: command))
        }
        .disabled(!enabled)
    }
}
