import HeedCore
import SwiftUI

/// The new-goal wizard, over the whole of Goals: the chevron flow of its three stages (Plan, Done when, Getting it
/// done)
/// on top, the goal's title under it, and the stage's page: the planner's chat on the left and what it decides on the
/// right, or on the last stage the sliders and the live agent distribution.
struct GoalWizardView: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        VStack(spacing: Theme.gap) {
            WizardFlow(wizard: wizard)
            WizardHeader(wizard: wizard)
            Group {
                switch wizard.stage {
                case .plan: WizardPlanStage(wizard: wizard)
                case .doneWhen: WizardDoneStage(wizard: wizard)
                case .gettingItDone: GettingItDoneStage(wizard: wizard)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .shotRegion(.goalWizard)
        .rightClickMenu { true } _: {
            ContextMenus.wizard(
                title: model.goals.snapshot.goal(wizard.goal)?.title ?? "New goal",
                tldr: model.tldrBadge(wizard.goal) != nil
            )
        }
    }
}

// MARK: The flow

/// The three stages as large chevrons, left to right: a finished one tinted green with its check, the one that shows
/// lifted with its number, the ones ahead dim. A reached stage is a click.
private struct WizardFlow: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        HStack(spacing: -6) {
            ForEach(WizardStage.allCases, id: \.self) { stage in
                cell(stage)
            }
        }
        .padding(.horizontal, 6)
        .shotRegion(.wizardRail)
        .axID("wizard-flow")
    }

    private func cell(_ stage: WizardStage) -> some View {
        let state = wizard.stageState(of: stage)
        let shape = Chevron(notchLeft: stage != .plan, pointRight: stage != WizardStage.allCases.last)
        return HStack(spacing: 12) {
            StageMark(number: stage.number, state: state)
            Text(stage.title).font(Theme.mono(15, weight: state == .now ? .semibold : .regular))
                .foregroundStyle(state == .next ? Theme.fg3 : state == .done ? Theme.done : Theme.fg).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background {
            switch state {
            case .now:
                shape.fill(LinearGradient(colors: [Theme.raised2, Theme.raised], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.stroke(Theme.hairline2, lineWidth: 1))
            case .done:
                shape.fill(Theme.done.opacity(0.10)).overlay(shape.stroke(Theme.done.opacity(0.18), lineWidth: 1))
            case .next:
                shape.fill(Theme.raised.opacity(0.45))
            }
        }
        .contentShape(shape)
        .tap(radius: 6, hover: state != .now) {
            if stage <= wizard.reachStage, stage != wizard.stage {
                model.perform(CommandInvocation(name: "wizard.step", arguments: [Self.word(stage)]))
            }
        }
        .help(stage <= wizard.reachStage ? stage.title : "\(stage.title): not reached yet")
        .zIndex(state == .now ? 1 : 0)
    }

    private static func word(_ stage: WizardStage) -> String {
        switch stage {
        case .plan: "plan"
        case .doneWhen: "done"
        case .gettingItDone: "go"
        }
    }
}

/// A stage's mark: a check once done, its number in a light disc while it shows, its number ringed ahead.
private struct StageMark: View {
    let number: Int
    let state: WizardStepState

    var body: some View {
        ZStack {
            switch state {
            case .done:
                Circle().fill(Theme.done.opacity(0.28))
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.done)
            case .now:
                Circle().fill(Theme.inverse)
                Text("\(number)").font(Theme.mono(11, weight: .bold)).foregroundStyle(Theme.ink)
            case .next:
                Circle().strokeBorder(Theme.keyCapBorder, lineWidth: 1)
                Text("\(number)").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
            }
        }
        .frame(width: 24, height: 24)
    }
}

/// A step's mark in the TL;DR's list: a check once done, its number ringed while it shows, its number dim ahead.
struct StepDot: View {
    let step: WizardStep
    let state: WizardStepState

    var body: some View { StageMark(number: step.number, state: state) }
}

/// A chevron: a point on the right, a notch on the left to take the one before's point.
private struct Chevron: Shape {
    var notchLeft: Bool
    var pointRight: Bool
    var depth: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r: CGFloat = 8
        path.move(to: CGPoint(x: rect.minX + (notchLeft ? 0 : r), y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - (pointRight ? depth : r), y: rect.minY))
        if pointRight {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - depth, y: rect.maxY))
        } else {
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        path.addLine(to: CGPoint(x: rect.minX + (notchLeft ? 0 : r), y: rect.maxY))
        if notchLeft {
            path.addLine(to: CGPoint(x: rect.minX + depth, y: rect.midY))
        } else {
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
            return path
        }
        path.closeSubpath()
        return path
    }
}

// MARK: The header

/// Over the whole wizard, as a goal's pages have it: the goal (or New goal) as the title, the TL;DR beside it, and a
/// way
/// back to the Goals list (⎋; the wizard keeps its place). No breadcrumb.
private struct WizardHeader: View {
    let wizard: GoalWizard
    @Environment(AppModel.self) private var model

    var body: some View {
        let title = model.goals.snapshot.goal(wizard.goal)?.title ?? ""
        ObjectHeader(title: title.isEmpty ? "New goal" : title, version: nil, trailing: {
            HStack(spacing: 14) {
                if model.tldrBadge(wizard.goal) != nil { TLDRChip(goal: wizard.goal) }
                KeyHint("wizard.leave", label: "back to Goals", color: Theme.fg2)
                    .help("Goals: back to the list; the wizard keeps its place")
            }
        })
        .padding(.horizontal, 6)
        .axID("wizard-header")
    }
}

// MARK: Shared pieces

/// "heed is thinking…" in the working glyph, or what went wrong.
struct BusyLine: View {
    @Environment(AppModel.self) private var model
    let goal: String

    var body: some View {
        if let busy = model.goals.wizard.busy[goal] {
            HStack(spacing: 8) {
                WorkingGlyphView(size: 11)
                Text(busy + "…").font(Theme.mono(12.5)).foregroundStyle(Theme.busy)
            }
        } else if let problem = model.goals.wizard.problem[goal] {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.err)
                Text(problem).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(3)
            }
        }
    }
}

/// The input at the foot of a chat: what to type to the planner, or the text as it is typed. A click starts typing
/// (`wizard.answer`); ↩ sends.
struct WizardInput: View {
    @Environment(AppModel.self) private var model
    let placeholder: String
    var kinds: [WizardBrowser.Typing.Kind] = [.answer, .doneChat]
    @FocusState private var focused: Bool

    var body: some View {
        let typing = model.goals.wizard.typing.flatMap { kinds.contains($0.kind) ? $0 : nil }
        HStack(spacing: 10) {
            if let typing {
                let binding = Binding(
                    get: { model.goals.wizard.typing?.text ?? "" },
                    set: { model.goals.wizard.typing?.text = $0 }
                )
                if ShotMode.active {
                    Text(typing.text.isEmpty ? placeholder : typing.text)
                        .foregroundStyle(typing.text.isEmpty ? Theme.fieldPlaceholder : Theme.fg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(placeholder, text: binding)
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onSubmit { model.submitWizardTyping() }
                        .onAppear { focused = true }
                }
            } else {
                Text(placeholder).foregroundStyle(Theme.fieldPlaceholder).frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
            }
            KeyCap(text: typing == nil ? model.wizardKey("wizard.answer") : "esc")
        }
        .font(Theme.mono(13.5))
        .padding(.horizontal, 14)
        .frame(height: 44)
        .fieldSurface(radius: 10, ring: typing == nil ? nil : Theme.done)
        .contentShape(Rectangle())
        // hover-exempt: text field: a click starts typing, the field keeps the text cursor
        .onTapGesture { if typing == nil { model.perform(CommandInvocation(name: "wizard.answer")) } }
        .axID("wizard-input")
    }
}

/// The inline prompt at the foot of the chat: where the stage stands and what it offers next (`WizardPrompt`): the
/// planner working, not ready with a way on anyway, or ready with the deep-green way on.
struct WizardPromptView: View {
    @Environment(AppModel.self) private var model
    let prompt: WizardPrompt

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(prompt.title).font(Theme.mono(13.5, weight: .semibold)).foregroundStyle(titleColor)
                Text(prompt.line).font(Theme.mono(11.5)).foregroundStyle(lineColor).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let secondary = prompt.secondary { button(secondary, primary: false) }
            if let primary = prompt.primary { button(primary, primary: true) }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity)
        .raisedCard(radius: 12, accent: prompt.tone == .good ? Theme.done : prompt.tone == .warn ? Theme.block : nil)
        .axID("wizard-prompt-\(prompt.tone.rawValue)")
    }

    private var titleColor: Color {
        switch prompt.tone {
        case .working: Theme.busy
        case .warn: Theme.block
        case .good: Theme.done
        }
    }

    private var lineColor: Color { prompt.tone == .good ? Theme.done.opacity(0.8) : Theme.fg3 }

    private func button(_ action: WizardPrompt.Action, primary: Bool) -> some View {
        HStack(spacing: 7) {
            Text(action.label).font(Theme.mono(13, weight: primary ? .semibold : .regular)).lineLimit(1)
            if primary { KeyCap(text: model.wizardKey(action.command)) }
        }
        .foregroundStyle(primary ? GoLook.onGreen : Theme.fg)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background {
            if primary {
                GoLook.fill(radius: 8)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised2)
            }
        }
        .overlay {
            if !primary { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2) }
        }
        .fixedSize()
        .clickRuns(CommandInvocation(name: action.command, arguments: action.arguments))
        .axID("wizard-prompt-\(action.command)")
    }
}

/// The deep green of the ways on: the prompt's Continue and Get it done.
enum GoLook {
    static let top = Color.adaptive(0x2F9A63)
    static let bottom = Color.adaptive(0x237A4C)
    static let onGreen = Color.adaptive(0xF2FFF7)

    static func fill(radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// The planner's chat, Plan's and Done when's: a bordered column (the ring is green while you type to it), its header,
/// the feed, then the prompt and the input at the foot.
struct PlannerPanel<Header: View, Feed: View>: View {
    @Environment(AppModel.self) private var model
    let goal: String
    @ViewBuilder var header: Header
    @ViewBuilder var feed: Feed
    let prompt: WizardPrompt
    let placeholder: String

    var body: some View {
        let typing = model.goals.wizard.typing != nil
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Planner").font(Theme.mono(14, weight: .bold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 8)
                header
            }
            .padding(.horizontal, 18).frame(height: 46)
            Theme.hairline.frame(height: 1)
            ScrollViewReader { proxy in
                ListScroll {
                    VStack(alignment: .leading, spacing: 14) {
                        feed
                        BusyLine(goal: goal)
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 18).padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: model.goals.wizard.current?.plan.turns.count) { proxy.scrollTo("end") }
                .onChange(of: model.goals.wizard.current?.doneTurns?.count) { proxy.scrollTo("end") }
            }
            VStack(spacing: 10) {
                WizardPromptView(prompt: prompt)
                WizardInput(placeholder: placeholder)
            }
            .padding(12)
        }
        .island(radius: 14)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(typing ? Theme.done : Theme.hairline2, lineWidth: typing ? 1.5 : 1))
    }
}

/// One turn of a chat: yours as a bubble on the right, the planner's as a card with its question's answers as chips
/// you tap (numbered while they can be taken).
struct ChatTurnView: View {
    let turn: PlanTurn
    let open: Bool

    var body: some View {
        switch turn.role {
        case .you:
            VStack(alignment: .trailing, spacing: 3) {
                Text("you").font(Theme.mono(10.5)).foregroundStyle(Theme.fg4)
                Text(turn.text).font(Theme.prose(14)).foregroundStyle(Theme.fg)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised2))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 60)
        case .heed:
            VStack(alignment: .leading, spacing: 3) {
                Text("planner").font(Theme.mono(10.5)).foregroundStyle(Theme.fg4)
                VStack(alignment: .leading, spacing: 11) {
                    Text(turn.text).font(Theme.prose(14)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    if !turn.options.isEmpty {
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(Array(turn.options.enumerated()), id: \.offset) { index, option in
                                OptionChip(
                                    number: open ? index + 1 : nil, text: option, picked: turn.picked.contains(index),
                                    answered: !turn.picked.isEmpty
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 40)
        }
    }
}

/// An option the planner offers: numbered while it can be picked, lit once it was.
private struct OptionChip: View {
    let number: Int?
    let text: String
    let picked: Bool
    let answered: Bool

    var body: some View {
        HStack(spacing: 7) {
            if picked { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
            if let number { Text("\(number)").font(Theme.mono(11)).foregroundStyle(Theme.fg3) }
            Text(text).font(Theme.mono(12.5)).lineLimit(1)
        }
        .foregroundStyle(picked ? Theme.ink : answered ? Theme.fg3 : Theme.fg)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(picked ? Theme.inverse : .clear))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(picked ? .clear : Theme.keyCapBorder))
        .clickRuns(number.map { CommandInvocation(name: "wizard.pick", arguments: [String($0)]) })
    }
}

/// What the session's agent handed over when its work became a goal, above the conversation the planner starts from
/// it: each section's first lines. It lives in GOAL.md's Handoff section, so `e` edits it there.
struct HandoffCard: View {
    @Environment(AppModel.self) private var model
    let handoff: SessionHandoff

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.turn.down.right").font(.system(size: 10))
                Text("handoff from the session").font(Theme.mono(11.5, weight: .semibold))
                Spacer()
                Text("the planner starts from it").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                KeyCap(text: model.wizardKey("wizard.handoff.edit"))
            }
            .foregroundStyle(Theme.fg2)
            ForEach(handoff.filled, id: \.self) { section in
                let items = section == .work ? [handoff.work] : SessionHandoff.items(handoff[section])
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(section.heading.lowercased()).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                        .frame(width: 74, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { _, item in
                            Text(item).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if items.count > 3 {
                            Text("+ \(items.count - 3) more").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedCard(radius: 12)
        .shotRegion(.handoffCard)
    }
}

// MARK: The TL;DR's entries

/// News on the TL;DR: the open points' count, amber when one needs you; a dot when none is open.
struct TLDRNews: View {
    let badge: TLDRBadge

    var body: some View {
        let color = badge.needsYou ? Theme.block : Theme.fg2
        if badge.open > 0 {
            Text("\(badge.open)").font(Theme.mono(10, weight: .bold)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 5).frame(minWidth: 16, minHeight: 16)
                .background(Capsule().fill(color))
        } else {
            Circle().fill(color).frame(width: 7, height: 7)
        }
    }
}

/// A quiet TL;DR chip beside a title: the wizard's stages and the goal's page.
struct TLDRChip: View {
    @Environment(AppModel.self) private var model
    let goal: String

    var body: some View {
        let badge = model.tldrBadge(goal)
        HStack(spacing: 6) {
            Image(systemName: "text.alignleft").font(.system(size: 10, weight: .semibold))
            Text("TL;DR").font(Theme.mono(11.5))
            if let badge, badge.news { TLDRNews(badge: badge) }
            KeyCap(text: model.keyText(for: "goal.tldr", in: model.goals.scope))
        }
        .foregroundStyle(Theme.fg2)
        .padding(.leading, 8).padding(.trailing, 4).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.chip))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
        .fixedSize()
        .clickRuns(CommandInvocation(name: "goal.tldr"))
    }
}
