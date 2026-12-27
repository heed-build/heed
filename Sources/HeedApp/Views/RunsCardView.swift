import HeedCore
import SwiftUI

/// The Runs card: its own rounded card under the agent's, a gap between, one tab per task. The strip names the
/// command, the worktree and where it runs, the time and the exit status, with Stop while it runs and Send to agent
/// and Run again once it ended; `⋯` lists the same actions with their keys. It has the keys in RUN.
struct RunsCard: View {
    @Environment(AppModel.self) private var model
    let runs: TaskRuns
    let sessionID: String
    private var menuOpen: Bool { model.runsMenuOpen }

    private let scope = "sessionsruns"

    var body: some View {
        VStack(spacing: 0) {
            tabs
            if let run = runs.current {
                strip(run)
                Theme.hairline.frame(height: 1)
                terminal(run)
            }
        }
        .overlay(alignment: .topTrailing) {
            if menuOpen, let run = runs.current { menu(run).padding(.top, 72).padding(.trailing, 10) }
        }
        .background(Theme.pane)
        .onChange(of: runs.current?.id) { model.runsMenuOpen = false }
        .shotRegion(.runs)
    }

    // MARK: Tabs

    private var tabs: some View {
        HStack(spacing: 0) {
            Text("Runs").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).padding(.horizontal, 16)
            ForEach(Array(runs.tabs.enumerated()), id: \.element.id) { index, run in
                let on = index == runs.active
                HStack(spacing: 8) {
                    RunGlyph(run: run)
                    Text(run.name).lineLimit(1).fixedSize()
                    IconButton("xmark", "Close tab (x in RUN)", size: .inline) { model.closeRunTab(index) }
                        .frame(width: 16, height: 16)
                }
                .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.fg : Theme.fg3)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .overlay(alignment: .bottom) { if on { Theme.inverse.frame(height: 2) } }
                .contentShape(Rectangle())
                .tap { model.selectRun(index) }
            }
            Spacer(minLength: 8)
            IconButton("xmark", "Close every tab", command: "taskrun.close.all", scope: scope)
                .padding(.trailing, 12)
        }
        .frame(height: 40)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
    }

    // MARK: The strip

    private func strip(_ run: TaskRun) -> some View {
        HStack(spacing: 10) {
            Text(run.command).font(Theme.mono(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
                .lineLimit(1).truncationMode(.middle)
            Text("\(run.worktree) · \(run.place)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                .lineLimit(1).truncationMode(.middle)
            RunClock(run: run)
            Spacer(minLength: 8)
            if run.isRunning {
                CommandButton(label: "Stop", command: "taskrun.stop", scope: scope)
            } else {
                CommandButton(label: "Send to agent", command: "taskrun.send", scope: scope, primary: true)
                CommandButton(label: "Run again", command: "taskrun.again", scope: scope)
            }
            IconButton("ellipsis", "Actions", tint: menuOpen ? Theme.fg : nil) { model.runsMenuOpen.toggle() }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }

    // MARK: The terminal

    @ViewBuilder private func terminal(_ run: TaskRun) -> some View {
        Group {
            if ShotMode.active || model.tutor != nil {
                FakeTerminal(pane: run.pane)
            } else {
                TerminalPane(
                    pane: run.pane, sessionID: sessionID,
                    isFocused: runs.focused && model.mode == .insert, focusRequest: model.terminalFocusRequest
                )
            }
        }
        // One terminal per tab, kept under the tab's pane: switching tabs shows another, none restarts.
        .id(run.id)
        .contentShape(Rectangle())
        // hover-exempt: the terminal surface: a click focuses the pane, the terminal sets its own cursor
        .onTapGesture { model.clickedRun(run.id) }
    }

    // MARK: The menu

    private func menu(_ run: TaskRun) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            menuRow("Send to agent", "taskrun.send")
            menuRow("Run again", "taskrun.again")
            menuRow("Stop", "taskrun.stop", enabled: run.isRunning)
            menuRow("Copy output", "taskrun.copy")
            menuRow("Open full width", "taskrun.zoom")
            Theme.hairline.frame(height: 1).padding(.vertical, 4)
            menuRow("Close tab", "taskrun.close")
            menuRow("Close finished", "taskrun.close.finished")
            menuRow("Close all", "taskrun.close.all")
        }
        .padding(.vertical, 6)
        .frame(width: 268)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: Theme.shadow(0.4), radius: 14, y: 4)
    }

    private func menuRow(_ title: String, _ command: String, enabled: Bool = true) -> some View {
        HStack {
            Text(title).font(Theme.ui(13)).foregroundStyle(enabled ? Theme.fg : Theme.fg4)
            Spacer()
            KeyCap(text: model.keyText(for: command, in: scope), always: true)
        }
        .padding(.horizontal, 16)
        .frame(height: 26)
        .contentShape(Rectangle())
        .tap(enabled: enabled) {
            guard enabled else { return }
            model.runsMenuOpen = false
            model.clickHint(CommandInvocation(name: command))
        }
    }
}

/// A tab's state: a spinner while it runs, a check when it passed, a red square when it failed.
struct RunGlyph: View {
    let run: TaskRun

    var body: some View {
        if run.isRunning {
            StateGlyph(state: .working, size: 11)
        } else if run.exit == 0 {
            StateGlyph(state: .done, size: 11)
        } else {
            RoundedRectangle(cornerRadius: 2).fill(Theme.err).frame(width: 9, height: 9)
        }
    }
}

/// How long it has run, ticking each second; once it ended, its exit status and how long it took.
private struct RunClock: View {
    let run: TaskRun

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let elapsed = Elapsed.text(run.elapsed(at: Clock.now))
            if run.isRunning {
                Text(elapsed).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            } else if let exit = run.exit {
                Text(exit == 0 ? "passed · \(elapsed)" : "exit \(exit) · \(elapsed)").font(Theme.ui(11.5))
                    .foregroundStyle(exit == 0 ? Theme.done : Theme.err)
            } else {
                Text("stopped · \(elapsed)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// The middle column of Sessions: the session's panes in their card and, once a task has run, the Runs card under it
/// with a gap between, like every other section. The panes' card keeps its place in the column when the Runs card
/// opens and closes, so the agent's terminal is not rebuilt. The card opens without taking the keys.
struct CenterColumn: View {
    @Environment(AppModel.self) private var model

    /// The Runs card's share of the column.
    private static let share = 0.42

    var body: some View {
        let runs = model.currentRuns
        let zoomed = runs?.zoomed == true
        GeometryReader { geometry in
            VStack(spacing: Theme.gap) {
                // The helper's pane splits the session's tab: the terminal on the left, the pane on the right.
                if !zoomed {
                    HStack(spacing: Theme.gap) {
                        let side = model.sideHelper.pane.flatMap { model.sidePaneOpen ? $0 : nil }
                        let fit = SidePaneFit.layout(column: Double(geometry.size.width), gap: Double(Theme.gap))
                        // In a column too narrow for both, the pane takes it and the terminal waits behind.
                        if side == nil || fit != .fills {
                            CenterArea().shotRegion(.center).section(material: .thick)
                        }
                        if let pane = side {
                            SidePane(pane: pane)
                                .frame(width: fit.paneWidth.map { CGFloat($0) })
                                .frame(maxWidth: fit == .fills ? .infinity : nil)
                                .section(focused: true, ring: Theme.fg4)
                                .transition(.identity)
                        }
                    }
                }
                if let runs, let session = model.currentSession {
                    RunsCard(runs: runs, sessionID: session.id)
                        .section(focused: runs.focused, ring: model.mode == .insert ? Theme.done : Theme.fg4)
                        .frame(height: zoomed ? nil : ((geometry.size.height - Theme.gap) * Self.share).rounded())
                }
            }
        }
        .shotRegion(.runsColumn)
    }
}
