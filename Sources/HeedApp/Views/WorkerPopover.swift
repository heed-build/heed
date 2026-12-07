import HeedCore
import SwiftUI

/// A part's worker: what its agent does now, the files it touched, the lines it left, why it waits or looks stuck, who
/// it is, how long it has run, its PR, and the action that opens its session. It opens beside the rail from a
/// Working-on row (`WorkerPopover`, the card with its notch) and folds out of the Board where a part's block is
/// (`WorkerBoardCard`); both draw the same `WorkerContent`.
struct WorkerContent: View {
    let glance: WorkerGlance
    var now: Date = Clock.now

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let agent = glance.agent { AgentTile(id: agent, size: 28) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(glance.number) · \(glance.title)").font(Theme.ui(13, weight: .bold))
                        .foregroundStyle(Theme.fg).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if glance.state == .working, !glance.stuck { WorkingGlyphView(size: 9) }
                        Text(glance.stateWord).foregroundStyle(glance.stuck ? Theme.block : Theme.fg2)
                        Text(facts).foregroundStyle(Theme.fg3)
                    }
                    .font(Theme.ui(11)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if let reason = glance.reason {
                Text(reason).font(Theme.ui(11.5)).foregroundStyle(glance.stuck ? Theme.block : Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let doing = glance.doing {
                section("Now") {
                    Text(doing).font(Theme.mono(11.5)).foregroundStyle(Theme.fg).lineLimit(2)
                }
            }
            if !glance.files.isEmpty {
                section("Files", note: glance.changes) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(glance.files.prefix(5), id: \.self) { file in
                            Text(file).font(Theme.mono(11)).foregroundStyle(Theme.fg2).lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if glance.files.count > 5 {
                            Text("+ \(glance.files.count - 5) more").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                        }
                    }
                }
            }
            if !glance.recent.isEmpty {
                section("Recent") {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(glance.recent) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(Self.ago(now.timeIntervalSince(line.at))).font(Theme.ui(10.5))
                                    .foregroundStyle(Theme.fg4).frame(width: 30, alignment: .trailing)
                                Text(line.text).font(Theme.mono(11)).lineLimit(1).truncationMode(.tail)
                                    .foregroundStyle(line.error ? Theme.err : Theme.fg2)
                            }
                        }
                    }
                }
            } else if glance.state == .working {
                Text("Nothing recorded yet.").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
            }
            footer
        }
        .axID("worker-\(glance.number)")
    }

    /// `codex · 1 h 12 in · about 2 h`.
    private var facts: String {
        [
            glance.agent,
            glance.elapsed == nil ? nil : "\(glance.elapsedText) in",
            glance.estimate.map { "of ~\(SplitSchedule.text(Double($0) / 60))" },
        ]
        .compactMap(\.self).joined(separator: " · ")
    }

    private func section(_ title: String, note: String? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Theme.hairline2.frame(height: 1)
            HStack(spacing: 6) {
                Text(title).font(Theme.ui(11, weight: .bold)).foregroundStyle(Theme.fg2)
                if let note { Text(note).font(Theme.ui(11)).foregroundStyle(Theme.fg3) }
            }
            content()
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let pull = glance.pull {
                HStack(spacing: 6) {
                    Circle().fill(Self.tint(pull.state)).frame(width: 6, height: 6)
                    Text("#\(pull.ref.number)").foregroundStyle(Theme.fg)
                    Text(pull.state).foregroundStyle(Self.tint(pull.state))
                }
                .font(Theme.ui(11.5))
                .contentShape(Rectangle())
                .clickRuns(CommandInvocation(name: "overlay.item", target: .pull(pull.ref)))
                .help("Open the PR")
            }
            Spacer(minLength: 0)
            if glance.canOpen {
                CommandChip(label: "Open the session", command: "swarm.task.open", arguments: [glance.id])
            }
        }
    }

    static func tint(_ state: String) -> Color {
        switch state {
        case "green", "merged": Theme.done
        case "checks failing", "closed": Theme.err
        default: Theme.fg3
        }
    }

    /// `12s`, `4m`, `2h`.
    static func ago(_ seconds: TimeInterval) -> String {
        switch max(seconds, 0) {
        case ..<60: "\(Int(seconds))s"
        case ..<3600: "\(Int(seconds / 60))m"
        default: "\(Int(seconds / 3600))h"
        }
    }
}

/// The card beside the rail: its notch points at the row it is about.
struct WorkerPopover: View {
    let glance: WorkerGlance

    var body: some View {
        WorkerContent(glance: glance)
            .padding(14).frame(width: 340, alignment: .leading)
            .popoverBox(radius: 12, notch: .trailing, along: 26)
            .shotRegion(.workerPopover)
    }
}

/// The same content folded out of the Board under a part's block, where the planned parts' fold shows what they would
/// do.
struct WorkerBoardCard: View {
    let glance: WorkerGlance

    var body: some View {
        WorkerContent(glance: glance)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg3))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.keyCapBorder))
            .shadow(color: Theme.shadow(0.45), radius: 18, y: 8)
            .shotRegion(.workerPopover)
    }
}
