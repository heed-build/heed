import AppKit
import HeedCore
import SwiftUI

/// The session's plan, drawn in a pane of its own (`PaneSpec.Role.plan`): one segment per step above, then the steps
/// with a glyph each (done, current, next), the hand on the step that waits for you, and the PR or issue a step made.
/// Nothing else: no heading text, no empty state (a session with no plan has no plan pane).
struct PlanPaneView: View {
    let plan: AgentPlan

    var body: some View {
        // A shot draws without scrolling (a scroll view renders empty in one).
        ConditionalScroll(scrolls: !ShotMode.active) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    ForEach(plan.steps) { step in
                        Capsule().fill(color(of: step)).frame(height: 3)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(plan.steps) { step in PlanStepRow(step: step) }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plan, \(plan.doneCount) of \(plan.steps.count) done")
    }

    private func color(of step: PlanStep) -> Color {
        switch step.state {
        case .done: Theme.done
        case .current: step.needsYou ? Theme.block : Theme.busy
        case .next: Theme.fg4.opacity(0.5)
        }
    }
}

private struct PlanStepRow: View {
    let step: PlanStep

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            glyph.frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(Theme.ui(12.5, weight: step.state == .current ? .semibold : .regular))
                    .foregroundStyle(step.state == .next ? Theme.fg2 : Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(step.links, id: \.ref) { link in
                    HStack(spacing: 4) {
                        Image(systemName: link.kind == .pull ? "arrow.triangle.branch" : "circle.dotted")
                            .font(.system(size: 9))
                        Text(link.ref).font(Theme.mono(11))
                    }
                    .foregroundStyle(Theme.fg3)
                    .tap(radius: 4) { open(link) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .heedSelected(step.state == .current)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(step.title), \(step.needsYou ? "waiting for you" : step.state == .done ? "done" : step.state == .current ? "current" : "next")"
        )
    }

    @ViewBuilder private var glyph: some View {
        switch step.state {
        case .done: StateGlyph(state: .done, size: 13)
        case .current:
            if step.needsYou {
                WaitingGlyph(symbol: "hand.raised.fill", tint: Theme.block, size: 12)
            } else {
                StateGlyph(state: .working, size: 13)
            }
        case .next: Circle().strokeBorder(Theme.fg4, lineWidth: 1.5).frame(width: 12, height: 12)
        }
    }

    private func open(_ link: PlanLink) {
        let kind = link.kind == .pull ? "pull" : "issues"
        let parts = link.ref.split(separator: "#")
        guard parts.count == 2,
              let url = URL(string: "https://github.com/\(parts[0])/\(kind)/\(parts[1])") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// A scroll view, or its content as it is.
private struct ConditionalScroll<Content: View>: View {
    let scrolls: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if scrolls { ScrollView { content } } else { content }
    }
}
