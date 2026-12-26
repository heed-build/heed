import HeedCore
import SwiftUI

// Zen's cards (`ZenRailForm.cards`, from a 220 point rail): the same facts as the lines, one card each. A card is a
// hairline outline with a 10 point radius: no shadow, no fill (except the sunken tint under the session in view and the
// wash under the pointer), no accent bar. Colour is state only. Every card is a button, as every line is: the keys do
// all of it. Design: design-r2/narrow-zen round 6, variant A.

extension ZenPullLine.Mark {
    var zenColor: Color {
        switch self {
        case .failing: Theme.err
        case .changes: Theme.block
        case .running: Theme.busy
        case .ready: Theme.done
        case .waiting: Theme.fg3
        }
    }
}

/// A card's face: a 10 point rounded hairline (the ask colour when it needs you), the sunken tint when it is the
/// session
/// in view and the wash under the pointer. Padded 10 inside; `ZenRowStyle`'s pointing hand.
struct ZenCardStyle: ButtonStyle {
    var outline: Color?
    var tinted = false

    func makeBody(configuration: Configuration) -> some View {
        ZenCardBody(configuration: configuration, outline: outline, tinted: tinted)
    }

    private struct ZenCardBody: View {
        let configuration: ButtonStyleConfiguration
        let outline: Color?
        let tinted: Bool
        @Environment(\.colorScheme) private var scheme
        @State private var hovering = false

        var body: some View {
            let dark = scheme == .dark
            let wash = hovering || configuration.isPressed
                ? ZenInk.hoverWash(dark: dark) : (tinted ? ZenInk.currentTint(dark: dark) : 0)
            configuration.label
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: ZenCard.radius).fill(Theme.fg.opacity(wash)))
                .overlay(
                    RoundedRectangle(cornerRadius: ZenCard.radius)
                        .strokeBorder(outline ?? Theme.fg.opacity(ZenInk.hairline), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: ZenCard.radius))
                .onHover { hovering = $0 }
                .pointerStyle(.link)
        }
    }
}

enum ZenCard {
    static let radius: CGFloat = 10
}

/// A card that is a button: the keyboard reaches it and VoiceOver reads `label`.
private struct ZenCardButton<Content: View>: View {
    let help: String
    let label: String
    var outline: Color?
    var tinted = false
    var selected = false
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) { content }
            .buttonStyle(ZenCardStyle(outline: outline, tinted: tinted))
            .help(help)
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: Sessions

struct ZenSessionCardView: View {
    @Environment(AppModel.self) private var model
    let line: ZenSessionLine

    var body: some View {
        ZenCardButton(
            help: "\(line.title)\nClick goes to it", label: line.spoken,
            outline: line.needsYou ? Theme.ask : nil, tinted: line.current, selected: line.current,
            action: { model.clickSession(line.id) }
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    StateGlyph(state: line.state).padding(.top, 1)
                    Text(line.title).font(ZenType.line).lineLimit(2).multilineTextAlignment(.leading)
                        .foregroundStyle(line.needsYou ? Theme.ask : Theme.fg)
                }
                HStack(spacing: 6) {
                    Text(line.note ?? "").font(ZenType.line).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(line.needsYou ? Theme.ask : Theme.fg3)
                    Spacer(minLength: 4)
                    if let repo = model.sessions.first(where: { $0.id == line.id })?.placeRepo {
                        OrgTile(org: repo.org, color: repo.color, size: 14)
                    }
                    if let key = line.key { Text(key).font(ZenType.line).foregroundStyle(Theme.fg3) }
                }
                .padding(.leading, 20)
            }
        }
    }
}

// MARK: Context

/// The context rail's content in card form: the summary, a card per pull request, the plan, the loose ends. The
/// folded groups under it are the rail's own.
struct ZenCardsContext: View {
    @Environment(AppModel.self) private var model
    let context: ZenContext

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let summary = context.cardSummary {
                ZenRowButton(
                    help: Clicks.help(CommandInvocation(name: "rail.timeline")),
                    label: "Summary: \(summary). Opens the timeline", wraps: true,
                    action: { model.clickHint(CommandInvocation(name: "rail.timeline")) }
                ) {
                    Text(summary).font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(4)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 2)
                }
                .padding(.horizontal, -2)
            }
            ForEach(context.pulls.lines) { ZenPullCardView(line: $0) }
            if context.pulls.more > 0 {
                ZenRowButton(
                    help: "Every pull request in a popout", label: "\(context.pulls.more) more pull requests",
                    action: { model.clickHint(CommandInvocation(name: "rail.pulls")) }
                ) {
                    Text("+\(context.pulls.more) more").font(ZenType.line).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, -2)
            }
            if let plan = context.plan { ZenPlanCardView(plan: plan) }
            if context.looseEnds > 0 { ZenLooseEndsCardView(count: context.looseEnds, texts: context.looseEndTexts) }
        }
        .padding(.bottom, 8)
    }
}

/// `#5472 Deflate llm.zip…` with its mark at the right, the thin checks line, and `27/28 · build failing · no review`.
private struct ZenPullCardView: View {
    @Environment(AppModel.self) private var model
    let line: ZenPullLine

    var body: some View {
        if let ref = line.ref {
            ZenCardButton(
                help: "\(ref.url)\nClick opens it on GitHub; right-click for more", label: line.cardSpoken,
                action: { model.open(.pull(ref), browser: true) }
            ) { content }
                .rightClickMenu { model.rightClickNamed() } _: { model.pullMenu(ref, place: .inspector) }
        } else {
            content.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel(line.cardSpoken)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(verbatim: "#\(line.number)").foregroundStyle(Theme.fg)
                if !line.title.isEmpty { Text(line.title).foregroundStyle(Theme.fg).truncationMode(.tail) }
                Spacer(minLength: 2)
                Text(line.mark.glyph).foregroundStyle(line.mark.zenColor)
            }
            .font(ZenType.line).lineLimit(1)
            ZenChecksLine(shares: line.checkShares)
            Text(line.status).font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
        }
    }
}

/// The thin checks line: passed in green, failed in red, still running in blue, on a hairline track. Two points tall.
private struct ZenChecksLine: View {
    let shares: (passed: Double, failed: Double, pending: Double)

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.fg.opacity(ZenInk.hairline))
                HStack(spacing: 0) {
                    Rectangle().fill(Theme.done).frame(width: area.size.width * shares.passed)
                    Rectangle().fill(Theme.err).frame(width: area.size.width * shares.failed)
                    Rectangle().fill(Theme.busy).frame(width: area.size.width * shares.pending)
                }
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

/// `plan 3/9`, a progress hairline, the current step and `next:` the one after it.
private struct ZenPlanCardView: View {
    @Environment(AppModel.self) private var model
    let plan: ZenPlanLine

    var body: some View {
        ZenCardButton(
            help: Clicks.help(CommandInvocation(name: "pane.plan")),
            label: plan.spoken + (plan.next.map { ", next: \($0)" } ?? ""),
            action: { model.clickHint(CommandInvocation(name: "pane.plan")) }
        ) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text("plan").foregroundStyle(Theme.fg3)
                    Text(plan.fraction).foregroundStyle(Theme.fg)
                }
                .font(ZenType.line)
                GeometryReader { area in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Theme.fg.opacity(ZenInk.hairline))
                        Rectangle().fill(Theme.fg).frame(width: area.size.width * plan.progress)
                    }
                }
                .frame(height: 2).accessibilityHidden(true)
                Text(plan.step).font(ZenType.line).lineLimit(2).foregroundStyle(stepColor)
                if let next = plan.next {
                    Text("next: \(next)").font(ZenType.line).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(Theme.fg3)
                }
            }
        }
    }

    private var stepColor: Color {
        switch plan.tone {
        case .moving: Theme.busy
        case .waiting: Theme.ask
        case .rest: Theme.fg
        }
    }
}

/// `⚑ 82 loose ends` and the top three as one-liners.
private struct ZenLooseEndsCardView: View {
    @Environment(AppModel.self) private var model
    let count: Int
    let texts: [String]

    var body: some View {
        ZenCardButton(
            help: Clicks.help(CommandInvocation(name: "helpers.loose")),
            label: count == 1 ? "1 loose end" : "\(count) loose ends",
            action: { model.clickHint(CommandInvocation(name: "helpers.loose")) }
        ) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("⚑").foregroundStyle(Theme.block)
                    Text("\(count)").foregroundStyle(Theme.fg)
                    Text(count == 1 ? "loose end" : "loose ends").foregroundStyle(Theme.fg3)
                }
                .font(ZenType.line).lineLimit(1)
                ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                    Text(text).font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
                }
            }
        }
    }
}
