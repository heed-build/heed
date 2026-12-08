import HeedCore
import SwiftUI

/// The first run of a new session, centred in the agent's pane: steps and their states, nothing else. The command and
/// its output wait behind Show output. A failed step turns amber with Show output and Retry, and the agent starts
/// anyway, told what did not run. A repo that arrived another way asks for trust here, as the first step.
struct ToolchainCardView: View {
    @Environment(AppModel.self) private var model
    let run: ToolchainRun

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    Text(title).font(Theme.ui(16, weight: .semibold))
                    Text(subtitle).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                .padding(.bottom, 18)
                if run.phase == .asking { ask } else { steps }
                Text(caption).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).multilineTextAlignment(.center)
                    .frame(maxWidth: 400).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                if run.bootstrapping {
                    // No worktree yet, so nothing to start the agent in: what can be done is change the folder or stop.
                    HStack(spacing: 8) {
                        if run.failedClone != nil {
                            Button { model.performToolchain(CommandInvocation(name: "toolchain.folder")) } label: {
                                Text("Change folder…")
                            }
                            .buttonStyle(DialogButtonStyle())
                        }
                        Button { model.performToolchain(CommandInvocation(name: "toolchain.cancel")) } label: {
                            Text("Cancel session")
                        }
                        .buttonStyle(DialogButtonStyle())
                    }
                    .padding(.top, 12)
                } else if run.phase == .running {
                    Button { model.performToolchain(CommandInvocation(name: "toolchain.start")) } label: {
                        Text("Start now")
                    }
                    .buttonStyle(DialogButtonStyle(primary: run.slow))
                    .padding(.top, 12)
                }
            }
            .padding(24)
            .shotRegion(.toolchainCard)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.pane)
    }

    private var title: String {
        run.phase == .asking ? "Trust this repo's setup?" : "Getting \(run.repo.name) ready"
    }

    private var subtitle: String {
        run.phase == .asking ? "\(run.repo.name) · first time" : run.branch
    }

    private var caption: String {
        switch run.phase {
        case .asking: "Without it the agent starts with your own tools instead of the repo's."
        case .running where run.bootstrapping:
            run.plan.bootstrapSteps.contains { $0.state.isFailed }
                ? "The session waits for this. Retry it, clone somewhere else, or cancel the session."
                : "The agent starts once the repo is cloned and its worktree is made. The rest of heed is yours meanwhile."
        case .running:
            run.slow ? "This is taking a while. The agent starts by itself soon; Start now skips what is left."
                : "The agent starts when this is done. Later worktrees are quicker."
        case .finished:
            run.plan.external != nil
                ? "This work is from an external contributor, so heed ran none of the repo's setup. The agent was told "
                + "nothing was installed."
                : run.failed ? "A failed step never stops the session. The agent is told what did not run."
                : "Ready."
        }
    }

    // MARK: Asking

    private var ask: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(run.plan.trustSentence).font(Theme.ui(13)).fixedSize(horizontal: false, vertical: true)
            if !run.plan.trustLines.isEmpty {
                Text(run.outputOpen.contains(.trust) ? "Hide what they do" : "Show what they do")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
                    .tap { model.toggleToolchainOutput(run.paneID, .trust) }
                if run.outputOpen.contains(.trust) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(run.plan.trustLines, id: \.self) { line in
                            Text(line).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Button { model.performToolchain(CommandInvocation(name: "toolchain.trust")) } label: {
                    Text("Trust and continue").lineLimit(1)
                }
                .buttonStyle(DialogButtonStyle(primary: true))
                Button { model.performToolchain(CommandInvocation(name: "toolchain.skip")) } label: {
                    Text("Continue without").lineLimit(1)
                }
                .buttonStyle(DialogButtonStyle())
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: 440, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
    }

    // MARK: Steps

    private var steps: some View {
        VStack(spacing: 0) {
            ForEach(run.plan.steps) { step in
                row(step)
                Divider().overlay(Theme.hairline)
            }
            agentRow
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .frame(maxWidth: 434)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
    }

    private func row(_ step: ToolchainStep) -> some View {
        let open = run.outputOpen.contains(step.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                glyph(step.state)
                Text(step.title).font(Theme.ui(13.5)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !step.state.isFailed || step.id.isSetup { trailing(step).lineLimit(1).fixedSize() }
            }
            if case let .failed(failure) = step.state, !open, let line = failure.firstLine {
                Text(line).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(2).padding(.leading, 28)
            }
            if !step.id.isSetup, !step.log.isEmpty, !step.state.isFailed {
                showOutput(step).padding(.leading, 28)
            }
            // A clone's reason is a sentence: its links go under it, not beside it.
            if step.state.isFailed, !step.id.isSetup {
                trailing(step).lineLimit(1).fixedSize().padding(.leading, 28)
            }
            if open { output(step) }
        }
        .padding(.vertical, 11)
    }

    @ViewBuilder private func glyph(_ state: ToolchainState) -> some View {
        Group {
            switch state {
            case .pending: Circle().fill(Theme.fg4).frame(width: 6, height: 6)
            case .running: StateGlyph(state: .working, size: 12)
            case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.done)
            case .skipped: Image(systemName: "minus").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.fg3)
            case .failed: Image(systemName: "exclamationmark.triangle").font(.system(size: 12))
                .foregroundStyle(Theme.block)
            }
        }
        .frame(width: 16, height: 16)
    }

    @ViewBuilder private func trailing(_ step: ToolchainStep) -> some View {
        switch step.state {
        case .running where step.progress != nil:
            Text("\(Int(((step.progress ?? 0) * 100).rounded()))%").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                .monospacedDigit()
        case let .done(detail?): Text(detail).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
        case .failed:
            HStack(spacing: 6) {
                Text(run.outputOpen.contains(step.id) ? "Hide output" : "Show output")
                    .tap { model.toggleToolchainOutput(run.paneID, step.id) }
                Text("·").foregroundStyle(Theme.fg3)
                Text("Retry").tap { model.performToolchain(CommandInvocation(name: "toolchain.retry")) }
            }
            .font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
        case let .skipped(why):
            Text(why == ToolchainPlan.externalWhy ? "Skipped: \(why)" : why).font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg3)
        default: EmptyView()
        }
    }

    private func showOutput(_ step: ToolchainStep) -> some View {
        Text(run.outputOpen.contains(step.id) ? "Hide output" : "Show output")
            .font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
            .tap { model.toggleToolchainOutput(run.paneID, step.id) }
    }

    /// The command, how it ended and the end of its output: only when asked for.
    private func output(_ step: ToolchainStep) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(step.commands.joined(separator: " && ")).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
            if !step.log.isEmpty, !step.state.isFailed {
                ScrollView {
                    Text(step.log).font(Theme.mono(11)).foregroundStyle(Theme.fg2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)
            }
            if case let .failed(failure) = step.state {
                Text(failure.status.map { "exit \($0)" } ?? failure.reason).font(Theme.mono(11.5))
                    .foregroundStyle(Theme.block)
                if !failure.output.isEmpty {
                    ScrollView {
                        Text(failure.output).font(Theme.mono(11)).foregroundStyle(Theme.fg2).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                }
            }
        }
        .padding(.leading, 28)
    }

    /// The last line: the agent starts after the steps, or already did.
    private var agentRow: some View {
        let waiting = run.phase == .running
        return HStack(spacing: 12) {
            Group {
                if run.agentStarted { StateGlyph(state: .working, size: 12) } else {
                    Circle().fill(waiting ? Theme.fg4 : Theme.fg3).frame(width: 6, height: 6)
                }
            }
            .frame(width: 16, height: 16)
            Text("Start the agent").font(Theme.ui(13.5))
                .foregroundStyle(run.agentStarted || !waiting ? Theme.fg : Theme.fg2)
            Spacer()
        }
        .padding(.vertical, 11)
    }

    private var dismiss: some View {
        HStack(spacing: 8) {
            Button { model.performToolchain(CommandInvocation(name: "toolchain.dismiss")) } label: {
                Text("Close")
            }
            .buttonStyle(DialogButtonStyle())
        }
        .padding(.bottom, 4)
    }
}

// MARK: The Toolchain page

/// A repo's Toolchain page, in Browse's Worktrees tab: what heed found, the steps that get a worktree ready and their
/// state, and the tasks by source. Nothing to configure but the per-worktree install.
struct ToolchainPageView: View {
    @Environment(AppModel.self) private var model
    let repo: Repo

    var body: some View {
        let state = model.toolchainPages[repo.slug]
        ListScroll {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Toolchain in \(repo.name)").font(Theme.ui(18, weight: .semibold))
                    Text("Heed reads what the repo uses and gets each new worktree ready. Nothing to set up.")
                        .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                }
                if let state {
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 14) {
                            found(state.page)
                            ready(state.page)
                        }
                        .frame(maxWidth: .infinity)
                        tasks(state.tasks).frame(width: 440)
                    }
                } else {
                    Text("reading the checkout…").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).padding(.top, 20)
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func card(_ title: String, count: Int? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(Theme.ui(13.5, weight: .semibold))
                if let count { Text("\(count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3) }
            }
            .padding(.bottom, 10)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
    }

    private func found(_ page: ToolchainPage) -> some View {
        card("Found", count: page.found.count) {
            if page.found.isEmpty {
                Text("Nothing heed installs for: no mise config, lockfile or solution in the main checkout.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            ForEach(page.found) { item in
                HStack(spacing: 12) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.done).frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(Theme.ui(13.5, weight: .medium))
                        Text(item.detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    }
                    Spacer()
                    if let badge = item.badge {
                        Text(badge == .trusted ? "trusted" : "not trusted").font(Theme.ui(11.5))
                            .foregroundStyle(badge == .trusted ? Theme.done : Theme.block)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Capsule().fill((badge == .trusted ? Theme.done : Theme.block).opacity(0.14)))
                    }
                }
                .padding(.vertical, 8)
                Divider().overlay(Theme.hairline)
            }
        }
    }

    private func ready(_ page: ToolchainPage) -> some View {
        card("Getting a worktree ready") {
            ForEach(page.rows) { row in
                HStack(spacing: 12) {
                    Group {
                        if row.isSwitch {
                            Image(systemName: "bolt.fill").font(.system(size: 11)).foregroundStyle(Theme.busy)
                        } else if row.done {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.done)
                        } else {
                            Circle().fill(Theme.fg4).frame(width: 6, height: 6)
                        }
                    }
                    .frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title).font(Theme.ui(13.5, weight: .medium))
                        Text(row.detail).font(row.id == .packages || row.id == .tools ? Theme.mono(11.5) : Theme.ui(12))
                            .foregroundStyle(Theme.fg3)
                    }
                    Spacer()
                    if row.isSwitch {
                        Toggle("", isOn: Binding(
                            get: { model.settings.installPerWorktree },
                            set: { model.setInstallPerWorktree($0) }
                        ))
                        .toggleStyle(CalmToggleStyle()).labelsHidden()
                    } else if let trailing = row.trailing {
                        Text(trailing).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                    }
                }
                .padding(.vertical, 9)
                Divider().overlay(Theme.hairline)
            }
            if page.rows.isEmpty {
                Text("Nothing to get ready: the repo has no mise config and no package install.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
        }
    }

    private func tasks(_ tasks: [TaskSpec]) -> some View {
        let groups = Dictionary(grouping: tasks) { TaskChip.label($0) }
        let order = tasks.map { TaskChip.label($0) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return card("Tasks", count: tasks.count) {
            ForEach(order, id: \.self) { chip in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(chip).font(Theme.mono(11.5)).foregroundStyle(TaskChip.color(chip))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6).fill(TaskChip.color(chip).opacity(0.16)))
                        .fixedSize()
                        .frame(width: 130, alignment: .leading)
                    Text((groups[chip] ?? []).prefix(6).map(\.name).joined(separator: " · "))
                        .font(Theme.ui(13)).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 9)
                Divider().overlay(Theme.hairline)
            }
            Text("What the repo defines comes first. Built-in commands appear only where it defines none.")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg2).padding(.top, 10)
        }
    }
}

/// A task's source chip: its name, and a colour of its own.
enum TaskChip {
    static func label(_ task: TaskSpec) -> String {
        task.builtIn ? "\(task.source.rawValue) (built in)" : task.source.rawValue
    }

    static func color(_ label: String) -> Color {
        switch label.split(separator: " ")[0] {
        case "mise": Theme.ask
        case "make": Theme.block
        case "package.json": Theme.done
        case "vscode": Theme.busy
        case "dotnet", "cargo", "go": Theme.busy
        default: Theme.fg2
        }
    }
}

// MARK: Add repo

/// "Get it ready": the three switches under the Add repo dialog's list.
struct AddRepoToolchainRows: View {
    @Environment(AppModel.self) private var model
    let form: AddRepoForm

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Get it ready").font(Theme.ui(12)).foregroundStyle(Theme.fg2).padding(.bottom, 4)
            row(
                "Trust it for Claude Code", "Skips the folder-trust question in every session",
                isOn: form.toolchain.claude, key: "⌃1"
            ) { model.editAddRepo { $0.toolchain.claude.toggle() } }
            row(
                "Trust its mise config", "Only if it has one, and only what it asks for: [env] and hooks",
                isOn: form.toolchain.mise, key: "⌃2"
            ) { model.editAddRepo { $0.toolchain.mise.toggle() } }
            row(
                "Install its tools now", "mise install, once, in the main checkout", mono: true,
                isOn: form.toolchain.tools, key: "⌃3"
            ) { model.editAddRepo { $0.toolchain.tools.toggle() } }
        }
        .shotRegion(.addRepoToolchain)
    }

    private func row(
        _ title: String, _ detail: String, mono: Bool = false, isOn: Bool, key: String, toggle: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.ui(13.5, weight: .medium))
                Text(detail).font(mono ? Theme.mono(11.5) : Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
            Spacer()
            KeyCap(text: key)
            Toggle("", isOn: Binding(get: { isOn }, set: { _ in toggle() }))
                .toggleStyle(CalmToggleStyle()).labelsHidden()
        }
        .padding(.vertical, 7)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
    }
}

/// After a step failed or was cut short the agent runs, and this strip sits over its pane's top: what went wrong in
/// plain words, Show output, Retry, and the way on. It never covers the agent.
struct ToolchainStripView: View {
    @Environment(AppModel.self) private var model
    let run: ToolchainRun

    var body: some View {
        if run.plan.external != nil { external } else { problemsBody }
    }

    /// Setup held back for work from an external contributor: each step as skipped and why, Run anyway… (which asks),
    /// and Close. The agent is running, told nothing was installed.
    private var external: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "person.badge.shield.exclamationmark").font(.system(size: 12))
                    .foregroundStyle(Theme.ask)
                Text("This work is from an external contributor: heed ran none of the repo's setup.")
                    .font(Theme.ui(13, weight: .medium)).lineLimit(2)
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(run.plan.steps.filter(\.id.isSetup)) { step in
                    HStack(spacing: 10) {
                        Image(systemName: "minus").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.fg3)
                            .frame(width: 16)
                        Text(step.title).font(Theme.ui(12.5))
                        Spacer(minLength: 8)
                        Text("Skipped: \(ToolchainPlan.externalWhy)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    }
                }
            }
            HStack(spacing: 10) {
                Button { model.performToolchain(CommandInvocation(name: "toolchain.runanyway")) } label: {
                    Text("Run anyway…")
                }
                .buttonStyle(DialogButtonStyle())
                Button { model.performToolchain(CommandInvocation(name: "toolchain.dismiss")) } label: {
                    Text("Close")
                }
                .buttonStyle(DialogButtonStyle(primary: true))
                Text("The agent is running and was told nothing was installed.").font(Theme.ui(12))
                    .foregroundStyle(Theme.fg3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.wellFill)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
    }

    @ViewBuilder private var problemsBody: some View {
        let problems = run.plan.steps.filter { step in
            if case .pending = step.state { return false }
            if case .done = step.state { return false }
            if case .running = step.state { return false }
            return true
        }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(problems) { step in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle").font(.system(size: 12))
                            .foregroundStyle(Theme.block)
                        Text(headline(step)).font(Theme.ui(13, weight: .medium)).lineLimit(2)
                        Spacer(minLength: 8)
                        if case .failed = step.state {
                            HStack(spacing: 6) {
                                Text(run.outputOpen.contains(step.id) ? "Hide output" : "Show output")
                                    .tap { model.toggleToolchainOutput(run.paneID, step.id) }
                                Text("·").foregroundStyle(Theme.fg3)
                                Text("Retry").tap { model.performToolchain(CommandInvocation(name: "toolchain.retry")) }
                            }
                            .font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
                        }
                    }
                    if case let .failed(failure) = step.state {
                        if run.outputOpen.contains(step.id) {
                            ScrollView {
                                Text(failure.output.isEmpty ? failure.reason : failure.output)
                                    .font(Theme.mono(11)).foregroundStyle(Theme.fg2).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 140)
                        } else if let line = failure.firstLine {
                            Text(line).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(2)
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                Button { model.performToolchain(CommandInvocation(name: "toolchain.dismiss")) } label: {
                    Text(continueLabel)
                }
                .buttonStyle(DialogButtonStyle(primary: true))
                Text("The agent is running and was told what did not run.").font(Theme.ui(12))
                    .foregroundStyle(Theme.fg3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.bg2)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
    }

    private func headline(_ step: ToolchainStep) -> String {
        if case let .skipped(why) = step.state { return "\(step.title): \(why)" }
        return step.title
    }

    private var continueLabel: String {
        run.plan.steps
            .contains { $0.id == .packages && !$0.state.isFinished || $0.id == .packages && $0.state.isFailed }
            ? "Continue without packages" : "Continue"
    }
}
