import HeedCore
import SwiftUI

/// The footer's Run control, centred between the branch and the path: `▶ Run · test ✓ 2m  !`. The Run part opens the
/// palette (`task.run`); the result part runs the last task again (`task.rerun`), or opens the Runs card at a failure
/// or a run in progress (`task.show`); `stop` stops the run (`task.stop`). Parts are dropped, never clipped, to fit
/// the free width (`RunControl.fit`).
struct RunControlView: View {
    @Environment(AppModel.self) private var model
    /// The width between what sits left and right of the centre, from `RunControl.centredFree`.
    let free: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: ShotMode.active ? 3600 : 1)) { _ in
            if let control = model.runControl {
                content(control.state, worktree: control.worktree, held: control.held)
            }
        }
        .task(id: model.currentSession?.id) { model.readTasksForControl() }
    }

    private struct Result {
        var glyph: String
        var color: Color
        var task: String
        var age: String
    }

    private static let column = Theme.monoColumn(11.5)

    private func chars(_ text: String) -> CGFloat { CGFloat(text.count) * Self.column }

    @ViewBuilder private func content(_ state: RunControl.State, worktree: String, held: String?) -> some View {
        let key = model.keyText(for: "task.run")
        let result = result(of: state)
        let running = if case .running = state { true } else { false }
        // Widths as drawn: 8 pt of padding either side of a part, 6 between a glyph and its words.
        let play = 16 + 12 + 6 + chars("Run")
        let glyphPart: CGFloat = 16 + 12
        let widths = RunControl.Widths(
            glyphs: running ? glyphPart + 1 + 16 + chars("stop") : play + (result == nil ? 0 : 1 + glyphPart),
            age: result.map { chars($0.age) + 6 } ?? 0,
            task: state == .none ? chars("no tasks") + 6 : state == .held ? chars("held back") + 6
                : (result.map { chars($0.task) + 6 } ?? 0),
            key: running || result == nil && (state == .none || state == .held) ? 0 : chars(key) + 12
        )
        let fit = RunControl.fit(free: Double(free), widths: widths)
        if fit != .hidden {
            HStack(spacing: 0) {
                if running, let result {
                    segment(command: "task.show", help: help("task.show", "bring the Runs card into view")) {
                        HStack(spacing: 6) {
                            WorkingGlyphView(size: 11)
                            if fit >= .withTask { Text(result.task).foregroundStyle(Theme.fg) }
                            if fit >= .withAge { Text(result.age).foregroundStyle(Theme.fg3) }
                        }
                    }
                    divider
                    segment(command: "task.stop", help: help("task.stop", "stop \(result.task)")) {
                        Text("stop").foregroundStyle(Theme.fg2)
                    }
                } else {
                    segment(command: "task.run", help: held ?? help("task.run", "run a task in \(worktree)")) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill").font(.system(size: 9)).foregroundStyle(Theme.done)
                            Text("Run").foregroundStyle(Theme.fg)
                            if state == .none, fit >= .withTask { Text("no tasks").foregroundStyle(Theme.fg3) }
                            if state == .held, fit >= .withTask { Text("held back").foregroundStyle(Theme.fg3) }
                        }
                    }
                    if let result {
                        divider
                        segment(
                            command: RunControl.resultCommand(state) ?? "task.show",
                            help: resultHelp(state, result)
                        ) {
                            HStack(spacing: 6) {
                                if fit >= .withTask { Text(result.task).foregroundStyle(Theme.fg2) }
                                Text(result.glyph).foregroundStyle(result.color)
                                if fit >= .withAge { Text(result.age).foregroundStyle(Theme.fg3) }
                            }
                        }
                    }
                    if fit == .full, state != .none, state != .held {
                        Text(key).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).padding(.trailing, 8)
                    }
                }
            }
            .font(Theme.mono(11.5))
            .lineLimit(1)
            .fixedSize()
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(state == .none || state == .held ? 0.6 : 1)
            .axID("status-run")
        }
    }

    private var divider: some View { Theme.hairline.frame(width: 1, height: 12) }

    private func segment(command: String, help: String, @ViewBuilder _ label: () -> some View) -> some View {
        label()
            .padding(.horizontal, 8)
            .frame(height: 22)
            .contentShape(Rectangle())
            .clickable()
            // hover-exempt: wears `clickable` just above: the shared affordance
            .onTapGesture { model.clickHint(CommandInvocation(name: command)) }
            .help(help)
    }

    private func help(_ command: String, _ why: String) -> String {
        let key = model.keyText(for: command)
        return key.hasPrefix(":") ? "\(command): \(why)" : "\(command) (\(key)): \(why)"
    }

    private func resultHelp(_ state: RunControl.State, _ result: Result) -> String {
        switch state {
        case .failed: help(
                "task.show",
                "\(result.task) failed \(result.age == "now" ? "just now" : result.age + " ago"); open the Runs card at it"
            )
        default: help("task.rerun", "run \(result.task) again in the Runs card")
        }
    }

    private func result(of state: RunControl.State) -> Result? {
        switch state {
        case let .running(task, elapsed): Result(glyph: "", color: Theme.fg, task: task, age: elapsed)
        case let .passed(task, age): Result(glyph: "✓", color: Theme.done, task: task, age: age)
        case let .failed(task, age): Result(glyph: "✕", color: Theme.err, task: task, age: age)
        case let .stopped(task, age): Result(glyph: "■", color: Theme.fg3, task: task, age: age)
        case .none, .idle, .held: nil
        }
    }
}
