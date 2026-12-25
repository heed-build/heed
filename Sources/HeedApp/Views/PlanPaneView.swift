import AppKit
import HeedCore
import SwiftUI

/// The session's plan, drawn in a pane of its own (`PaneSpec.Role.plan`), as part of the terminal beside it: the
/// terminal's surface, text and ANSI colours (`TerminalTheme`), never the window's, so it matches in a light or a dark
/// terminal and under any Ghostty theme, and follows when either changes. A quiet header (the count, a hairline of
/// progress in the terminal's green, where the plan came from), then the steps, then the counts.
///
/// Every colour comes through `PlanLook` (HeedCore), drawn from the terminal's; this file holds none of its own
/// (`PlanPaneGuardTests`). Insets and radii are the rail's (`RailGrid`).
struct PlanPaneView: View {
    let plan: AgentPlan
    private var theme: TerminalTheme { .shared }

    var body: some View {
        let look = PlanLook(theme.colors)
        let focus = PlanProgress.focusStep(plan)
        ConditionalScroll(scrolls: !ShotMode.active) { proxy in
            VStack(alignment: .leading, spacing: 0) {
                PlanHeader(plan: plan, look: look)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.steps) { step in
                        PlanStepRow(step: step, number: step.id + 1, gutter: gutterDigits, look: look)
                            .id(step.id)
                    }
                }
                .padding(.horizontal, CGFloat(RailGrid.inset))
                Text(PlanProgress.footer(plan))
                    .font(Theme.mono(10.5))
                    .foregroundStyle(look.faint.color)
                    .padding(.horizontal, CGFloat(RailGrid.contentEdge))
                    .padding(.top, CGFloat(CalmSpace.l))
                    .padding(.bottom, CGFloat(CalmSpace.xl))
            }
            .onAppear { reveal(focus, proxy) }
            .onChange(of: focus) { _, new in reveal(new, proxy) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(look.surface.color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plan, \(plan.doneCount) of \(plan.steps.count) done")
    }

    /// The digits the number gutter holds, so 1...9 and 10...12 each line up.
    private var gutterDigits: Int { String(plan.steps.count).count }

    private func reveal(_ id: Int?, _ proxy: ScrollViewProxy?) {
        guard let id, let proxy else { return }
        withAnimation(nil) { proxy.scrollTo(id, anchor: .center) }
    }
}

/// The count, a hairline of progress, and where the plan came from.
private struct PlanHeader: View {
    let plan: AgentPlan
    let look: PlanLook

    var body: some View {
        let total = plan.steps.count
        VStack(alignment: .leading, spacing: CGFloat(CalmSpace.m)) {
            // The pane's own header already says "plan": this line is the count, and where the list came from.
            HStack(alignment: .firstTextBaseline, spacing: CGFloat(CalmSpace.m)) {
                Text(PlanProgress.summary(done: plan.doneCount, total: total))
                    .font(Theme.mono(11.5, weight: .semibold)).foregroundStyle(look.text.color)
                Spacer(minLength: 0)
                Text(
                    "\(PlanProgress.sourceLabel(plan.source)) · \(AgeFormat.compact(from: plan.updatedAt, to: Clock.now))"
                )
                .font(Theme.mono(10.5)).foregroundStyle(look.faint.color)
                .lineLimit(1)
            }
            // One continuous hairline: the track is the terminal's own faint line, the fill its green.
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(look.hairline.color)
                    Capsule().fill(look.done.color)
                        .frame(width: geometry.size.width * PlanProgress.fraction(done: plan.doneCount, total: total))
                }
            }
            .frame(height: 2)
        }
        .padding(.horizontal, CGFloat(RailGrid.contentEdge))
        .padding(.top, CGFloat(CalmSpace.l))
        .padding(.bottom, CGFloat(CalmSpace.m))
        .accessibilityElement(children: .combine)
    }
}

private struct PlanStepRow: View {
    let step: PlanStep
    let number: Int
    let gutter: Int
    let look: PlanLook
    @State private var over = false

    private var glyph: PlanGlyph { PlanGlyph(step) }
    private var lineHeight: CGFloat { 18 }

    var body: some View {
        let text = PlanText(step.title)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: CGFloat(CalmSpace.m)) {
                // The number: dim digits, right-aligned, so a step can be named ("step 4") and a long one found again.
                Text("\(number)")
                    .font(Theme.mono(10.5))
                    .foregroundStyle(look.faint.color)
                    .frame(width: CGFloat(gutter) * 7 + 2, height: lineHeight, alignment: .trailing)
                PlanGlyphView(glyph: glyph, look: look).frame(width: 14, height: lineHeight)
                VStack(alignment: .leading, spacing: CGFloat(CalmSpace.xs)) {
                    Text(attributed(text))
                        .strikethrough(glyph == .done, color: look.faint.color)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(step.links, id: \.ref) { link in
                        HStack(spacing: CGFloat(CalmSpace.xs)) {
                            Image(systemName: link.kind == .pull ? "arrow.triangle.branch" : "circle.dotted")
                                .font(.system(size: 9))
                            Text(link.ref).font(Theme.mono(11))
                        }
                        .foregroundStyle(look.active.color)
                        .tap(radius: CGFloat(RailGrid.minRadius)) { open(link) }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, CGFloat(RailGrid.contentPad))
            .padding(.vertical, CGFloat(CalmSpace.s))
            .background {
                // Sunken, never a blue fill: the step in hand is pressed into the terminal's surface, a hovered one a
                // shade of it.
                let shape = RoundedRectangle(cornerRadius: CGFloat(RailGrid.wellRadius), style: .continuous)
                if glyph == .active || glyph == .waiting {
                    shape.fill(look.well.color)
                } else if over {
                    shape.fill(look.well.color.opacity(0.5))
                }
            }
            // A hairline between steps, inset to the text.
            Rectangle().fill(look.hairline.color).frame(height: 1)
                .padding(.horizontal, CGFloat(RailGrid.contentPad))
        }
        .onHover { over = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(text.plain), \(glyph.spoken)")
    }

    /// The step as one run of text: a heading in the text colour and heavier, the rest as the terminal would draw it,
    /// code in a chip tinted from the surface. A done step is dimmed and struck lightly.
    private func attributed(_ text: PlanText) -> AttributedString {
        let done = glyph == .done
        let ink = done ? look.dim.color : look.text.color
        var result = AttributedString()
        func run(_ string: String, weight: Font.Weight = .regular, code: Bool = false) {
            var piece = AttributedString(code ? "\u{202F}\(string)\u{202F}" : string)
            piece.font = Theme.mono(code ? 11.5 : 12, weight: weight)
            piece.foregroundColor = code && !done ? look.text.color : ink
            if code { piece.backgroundColor = look.chip.color }
            result += piece
        }
        if let heading = text.heading {
            run(heading + (text.body.isEmpty ? "" : ": "), weight: .semibold)
        }
        for span in text.body {
            switch span {
            case let .text(string): run(string)
            case let .code(string): run(string, code: true)
            }
        }
        return result
    }

    private func open(_ link: PlanLink) {
        let kind = link.kind == .pull ? "pull" : "issues"
        let parts = link.ref.split(separator: "#")
        guard parts.count == 2,
              let url = URL(string: "https://github.com/\(parts[0])/\(kind)/\(parts[1])") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// A step's state as a mark in the terminal's colours: a hollow ring to come, a pulsing blue dot for the step in
/// hand, the yellow hand when it waits for you, a green check when done.
private struct PlanGlyphView: View {
    let glyph: PlanGlyph
    let look: PlanLook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        switch glyph {
        case .pending:
            Circle().strokeBorder(look.faint.color, lineWidth: 1.2).frame(width: 10, height: 10)
        case .active:
            ZStack {
                // The pulse stops moving under reduced motion (and in a shot); the ring stays.
                Circle().strokeBorder(look.active.color.opacity(0.5), lineWidth: 1)
                    .frame(width: 13, height: 13)
                    .scaleEffect(moving && pulse ? 1.25 : 1)
                    .opacity(moving && pulse ? 0.15 : 0.7)
                Circle().fill(look.active.color).frame(width: 6, height: 6)
            }
            .onAppear {
                guard moving else { return }
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { pulse = true }
            }
        case .waiting:
            Image(systemName: "hand.raised.fill").font(.system(size: 10.5)).foregroundStyle(look.waiting.color)
        case .done:
            Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(look.done.color)
        }
    }

    private var moving: Bool { !reduceMotion && !ShotMode.active }
}

/// A scroll view that hands its proxy to the content, or the content as it is (a shot draws without scrolling: a
/// scroll view renders empty in one).
private struct ConditionalScroll<Content: View>: View {
    let scrolls: Bool
    @ViewBuilder let content: (ScrollViewProxy?) -> Content

    var body: some View {
        if scrolls {
            ScrollViewReader { proxy in ScrollView { content(proxy) } }
        } else {
            content(nil)
        }
    }
}

private extension String {
    /// A `rrggbb` from `PlanLook` as a colour.
    var color: Color {
        let value = UInt32(self, radix: 16) ?? 0
        return Color(hex: value)
    }
}
