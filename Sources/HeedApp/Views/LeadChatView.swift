import HeedCore
import SwiftUI

/// The Lead page's chat: the lead's words as bubbles, quiet event lines, question and approval cards whose answers are
/// buttons (Approve is the one deep-green primary), flat status cards with heed's four numbers, proposals with heed's
/// numbers on their confirm chips, quick chips and a field to steer by typing. It sits in a bordered container, whose
/// ring turns green while you type (INSERT). The page reads `LeadModel` and acts only through its methods and named
/// commands.
struct LeadChatView: View {
    @Environment(AppModel.self) private var model
    let swarm: GoalSwarm
    let goal: HeedGoal
    let running: AppModel.RunningGoal
    var body: some View {
        let lead = model.leadModel(swarm.id)
        VStack(spacing: 0) {
            header(lead)
            Theme.hairline2.frame(height: 1)
            if lead.items.isEmpty, !lead.isRunning, running.notice == nil {
                notStarted(lead)
            } else {
                feed(lead)
                // Nothing to add to, change the pace of or pause once it is done or failed: the card says what fits.
                if running.phase != .done, running.phase != .failed { quickChips(lead) }
                composer(lead)
            }
        }
        .modifier(ChatContainer(ringed: lead.editing))
        .shotRegion(.goalLead)
    }

    // MARK: Header

    private func header(_ lead: LeadModel) -> some View {
        HStack(spacing: 10) {
            Text("Lead").font(Theme.ui(13, weight: .bold)).foregroundStyle(Theme.fg)
            Text(LeadWords.phase(lead.phase, agents: running.header.agents))
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
            Spacer(minLength: 8)
            UpdateStyleToggle(style: model.goals.leadUpdates)
            if lead.spend > 0 {
                Text(AgentUsage.dollars(lead.spend) + (lead.cap > 0 ? " of " + AgentUsage.dollars(lead.cap) : ""))
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .help("What the lead itself has cost: its own line in the goal's spend")
            }
            if let elapsed = running.header.elapsed {
                Text(GoalHeaderStatus.duration(elapsed) + " in").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.horizontal, 14).frame(height: 40)
    }

    private func notStarted(_ lead: LeadModel) -> some View {
        VStack(spacing: 12) {
            Text("The lead of this goal is not running.").font(Theme.ui(13)).foregroundStyle(Theme.fg2)
            notices(lead)
            Button("Start the lead") { model.perform(CommandInvocation(name: "lead.restart")) }
                .buttonStyle(.calm(.primary))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Feed

    private func feed(_ lead: LeadModel) -> some View {
        ScrollViewReader { proxy in
            ListScroll {
                feedRows(lead)
            }
            .onChange(of: lead.scrollTo) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
                lead.scrollTo = nil
            }
        }
    }

    private func feedRows(_ lead: LeadModel) -> some View {
        let last = lead.items.lastIndex { if case .status = $0 { true } else { false } }
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lead.items.enumerated()), id: \.offset) { index, item in
                row(item, lead, pulse: index == last ? lead.pulse : nil)
            }
            AttachAskCards(goal: goal.id)
            if let notice = running.notice { NoticeCard(notice: notice) }
            notices(lead)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What needs a button: the lead lost, capped, reconnecting, or the higher tier on a complex goal.
    @ViewBuilder
    private func notices(_ lead: LeadModel) -> some View {
        if let failure = lead.failure {
            Text(failure).font(Theme.ui(12)).foregroundStyle(Theme.block)
        }
        if let fallback = lead.fallback {
            Text("This lead runs in a terminal: \(fallback).").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
        switch lead.phase {
        case let .lost(why):
            if running.notice?.phase != .failed {
                CardBox(tint: Theme.err) {
                    Text("The lead is lost: \(why)").font(Theme.prose(13)).foregroundStyle(Theme.fg)
                    HStack(spacing: 8) {
                        CommandChip(label: "Restart the lead", command: "lead.restart", primary: true)
                        CommandChip(label: "Use a terminal lead", command: "lead.terminal")
                    }
                }
            }
        case .respawning:
            Text("The lead is reconnecting. The parts at work keep going.")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        case .capped:
            CardBox(tint: Theme.block) {
                Text("The lead waits: its cap is reached.").font(Theme.prose(13)).foregroundStyle(Theme.fg)
                Button("Raise it by $2") { lead.raiseCap(to: lead.cap + 2) }.buttonStyle(.calm(.secondary, small: true))
            }
        default:
            let tasks = model.goals.board?.tasks.count ?? 0
            if TaskCountComplexity(tasks: tasks).isComplex, lead.isRunning {
                Button("Use \(model.config.goals.lead.complexModel) for this complex goal") {
                    model.restartLead(swarm, higher: true)
                }
                .buttonStyle(.calm(.quiet, small: true))
            }
        }
    }

    @ViewBuilder
    private func row(_ item: LeadItem, _ lead: LeadModel, pulse: LeadPulse?) -> some View {
        switch item {
        case let .user(text):
            Text(text).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Theme.fg.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case let .agent(text):
            VStack(alignment: .leading, spacing: 3) {
                Text("lead").font(Theme.ui(10.5)).foregroundStyle(Theme.fg3)
                Text(LeadWords.markdown(text)).font(Theme.prose(13)).foregroundStyle(Theme.fg).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case let .line(text):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(Theme.fg3).frame(width: 3, height: 3).offset(y: -2)
                Text(text).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 6)
        case let .status(since, next, deltas):
            if model.goals.leadUpdates == .prose {
                ProseUpdate(
                    text: pulse.map { $0.prose(
                        since: since,
                        next: next,
                        elapsed: running.header.elapsed.map { $0 / 3600 }
                    ) }
                        ?? ([deltas.joined(separator: ", ") + "."] + [since, next].filter { !$0.isEmpty })
                        .joined(separator: " ")
                )
            } else {
                StatusCard(since: since, next: next, deltas: deltas, pulse: pulse)
            }
        case let .question(question):
            CardBox(tint: question.answer == nil ? Theme.block : Theme.line) {
                Text(LeadWords.markdown(question.text)).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                if let answer = question.answer {
                    Text("You answered: \(answer)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                } else {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(question.options, id: \.self) { option in
                            AnswerChip(label: option) { lead.tap(question.id, option) }
                        }
                    }
                }
            }
            .id("question-\(question.id)")
        case let .proposal(proposal):
            CardBox(tint: proposal.state == .pending ? Theme.block : Theme.line) {
                Text(proposal.change.line).font(Theme.prose(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if !proposal.why.isEmpty {
                    Text(proposal.why).font(Theme.prose(12.5)).foregroundStyle(Theme.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // heed's numbers, not the lead's words.
                ForEach(proposal.preview.lines, id: \.self) { line in
                    Text(line).font(Theme.ui(12)).foregroundStyle(Theme.fg)
                }
                switch proposal.state {
                case .pending:
                    HStack(spacing: 8) {
                        Button("Confirm") { lead.confirm(proposal.id) }.buttonStyle(.calm(.primary, small: true))
                        Button("Not now") { lead.dismiss(proposal.id) }.buttonStyle(.calm(.secondary, small: true))
                    }
                case .confirmed: Text("Confirmed").font(Theme.ui(11.5)).foregroundStyle(Theme.done)
                case .dismissed: Text("Dismissed").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                case .failed:
                    Text("Could not apply: \(proposal.note ?? "")").font(Theme.ui(11.5)).foregroundStyle(Theme.block)
                }
            }
            .id("proposal-\(proposal.id)")
        case let .approval(id, text, state):
            CardBox(tint: state == "waiting" ? Theme.block : Theme.line) {
                Text(text).font(Theme.prose(13)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
                if state == "waiting" {
                    HStack(spacing: 8) {
                        Button("Approve") { model.answerLeadApproval(id, allow: true) }
                            .buttonStyle(.calm(.primary, small: true))
                        Button("Deny") { model.answerLeadApproval(id, allow: false) }
                            .buttonStyle(.calm(.secondary, small: true))
                        Text("Open approvals").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                            .clickRuns(CommandInvocation(name: "approvals.open"))
                    }
                } else {
                    Text(state).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                }
            }
            .id("approval-\(id)")
        }
    }

    // MARK: Foot

    /// Add a task and Pause are the commands they are; Change pace types the ask for the lead.
    private func quickChips(_: LeadModel) -> some View {
        HStack(spacing: 8) {
            CommandChip(label: "Add a task", command: "swarm.task.add")
            Text("Change pace").font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg)
                .padding(.horizontal, 11).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.dockButtonFill))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
                .tap(radius: 8) { model.perform(CommandInvocation(name: "lead.say", arguments: ["Change the pace: "])) }
                .help("Tell the lead how fast or how careful to go; it answers with the time and the spend")
            CommandChip(label: running.phase == .paused ? "Resume" : "Pause", command: "swarm.pause")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
    }

    private func composer(_ lead: LeadModel) -> some View {
        HStack(spacing: 8) {
            if lead.input.isEmpty, !lead.editing {
                Text("Tell the lead anything, or ask how it is going…").foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                CaretText(input: lead.input, active: lead.editing).frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "return").font(.system(size: 9.5)).foregroundStyle(Theme.fg3)
                .frame(width: 22, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.keyCapBorder))
        }
        .font(Theme.ui(12.5)).lineLimit(1)
        .padding(.horizontal, 12).frame(height: 38)
        .fieldSurface(radius: 10)
        .contentShape(Rectangle())
        .clickRuns(CommandInvocation(name: "lead.say"))
        .padding(.horizontal, 12).padding(.bottom, 12)
        .axID("lead-input")
    }
}

// MARK: Pieces

/// The chat's container: bordered, its ring green while you type.
private struct ChatContainer: ViewModifier {
    let ringed: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content
            .background(shape.fill(Theme.wellFill.opacity(0.55)))
            .clipShape(shape)
            .overlay(shape.strokeBorder(
                ringed ? Theme.done.opacity(0.85) : Theme.hairline2, lineWidth: ringed ? 1.5 : 1
            ))
    }
}

/// heed's which-goal asks about this goal, as the lead's own questions: a session or a chat that may belong to it, with
/// the answers as buttons. The same ask is in Needs you and in Goals > Unassigned; answering in one answers all.
struct AttachAskCards: View {
    @Environment(AppModel.self) private var model
    let goal: String

    var body: some View {
        ForEach(model.attachAsks(for: goal), id: \.id) { decision in
            CardBox(tint: Theme.block) {
                Text(LeadWords.markdown("Is this on the goal? **\(decision.subject.title)**"))
                    .font(Theme.prose(13)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
                Text(decision.verdict.reason).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    AnswerChip(label: "Yes, put it here") { model.answerGoal(decision, .yes) }
                    AnswerChip(label: "No, not this goal") { model.answerGoal(decision, .no) }
                }
            }
            .axID("attach-ask-\(decision.id)")
        }
    }
}

/// A card in the feed: a rounded box with a quiet tint on its edge, for what asks something of you.
private struct CardBox<Content: View>: View {
    let tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tint.opacity(0.55)))
    }
}

/// A tappable answer on a card.
private struct AnswerChip: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Text(label).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg)
            .padding(.horizontal, 11).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.dockButtonFill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
            .tap(radius: 8, action)
    }
}

/// A chip that runs one named command.
struct CommandChip: View {
    @Environment(AppModel.self) private var model
    let label: String
    let command: String
    var arguments: [String] = []
    var primary = false

    var body: some View {
        Text(label).font(Theme.ui(12, weight: .medium))
            .foregroundStyle(primary ? Theme.primaryText : Theme.fg)
            .padding(.horizontal, 11).frame(height: 26)
            .background {
                if primary { PrimaryFill() } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.dockButtonFill)
                }
            }
            .overlay {
                if !primary { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2) }
            }
            .tap(radius: 8) { model.perform(CommandInvocation(name: command, arguments: arguments)) }
            .help(Commands.spec(command)?.summary ?? label)
    }
}

/// The header's choice of how updates read: card or prose, each a cell that runs `lead.updates`.
private struct UpdateStyleToggle: View {
    @Environment(AppModel.self) private var model
    let style: LeadUpdateStyle

    var body: some View {
        HStack(spacing: 8) {
            Text("updates").font(Theme.ui(11)).foregroundStyle(Theme.fg4)
            HStack(spacing: 2) {
                ForEach(LeadUpdateStyle.allCases, id: \.self) { option in
                    let on = option == style
                    Text(option.title).font(Theme.ui(11.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.fg : Theme.fg3)
                        .padding(.horizontal, 9).frame(height: 22)
                        .heedSelected(on, radius: 6)
                        .contentShape(Rectangle())
                        .tap(radius: 6, hover: !on) {
                            model.perform(CommandInvocation(name: "lead.updates", arguments: [option.rawValue]))
                        }
                        .axID("lead-updates-\(option.rawValue)")
                }
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.wellFill))
        }
        .help("How the lead's status updates read")
    }
}

/// An update as a paragraph: the numbers heed counts, then what the lead says.
private struct ProseUpdate: View {
    let text: String

    var body: some View {
        Text(text).font(Theme.prose(13)).foregroundStyle(Theme.fg)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A status card: flat, hairlines, heed's four facts with their changes, then what the lead says since and next.
private struct StatusCard: View {
    let since: String
    let next: String
    let deltas: [String]
    let pulse: LeadPulse?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Theme.hairline2.frame(height: 1)
            HStack(spacing: 8) {
                WorkingGlyphView(size: 10)
                Text("Status").font(Theme.ui(12.5, weight: .bold)).foregroundStyle(Theme.fg)
            }
            if let pulse {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(facts(pulse).enumerated()), id: \.offset) { index, fact in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fact.title).font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                            Text(fact.value).font(Theme.ui(19, weight: .bold)).foregroundStyle(Theme.fg)
                            Text(fact.delta ?? " ").font(Theme.ui(11)).foregroundStyle(fact.tint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, index == 0 ? 0 : 12)
                        .overlay(alignment: .leading) { if index > 0 { Theme.hairline2.frame(width: 1) } }
                    }
                }
            } else {
                ForEach(deltas, id: \.self) { Text($0).font(Theme.ui(12)).foregroundStyle(Theme.fg) }
            }
            if !since.isEmpty {
                (Text("Since the last update. ").font(Theme.prose(13, weight: .semibold)) + Text(since)
                    .font(Theme.prose(13))).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
            }
            if !next.isEmpty {
                (Text("Next. ").font(Theme.prose(13, weight: .semibold)) + Text(next).font(Theme.prose(13)))
                    .foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
            }
            Theme.hairline2.frame(height: 1)
        }
    }

    private struct Fact {
        var title: String
        var value: String
        var delta: String?
        var tint: Color
    }

    private func facts(_ pulse: LeadPulse) -> [Fact] {
        func delta(_ prefix: String) -> String? { deltas.first { $0.hasPrefix(prefix) } }
        return [
            Fact(
                title: "Parts", value: "\(pulse.done)/\(pulse.total)",
                delta: delta("parts").flatMap { LeadWords.delta($0, unit: "done") }, tint: Theme.done
            ),
            Fact(
                title: "Bars", value: "\(pulse.barsMet)/\(pulse.barsTotal)",
                delta: delta("bars").flatMap { LeadWords.delta($0, unit: "met") }, tint: Theme.done
            ),
            Fact(
                title: "Finish", value: pulse.finishHours.map { "~" + SplitSchedule.text($0) } ?? "–",
                delta: delta("finish").flatMap(LeadWords.finishDelta),
                tint: delta("finish")?.contains("later") == true ? Theme.block : Theme.done
            ),
            Fact(
                title: "Spend", value: AgentUsage.dollars(pulse.spend),
                delta: delta("spend").flatMap(LeadWords.spendDelta), tint: Theme.block
            ),
        ]
    }
}

/// A stalled, failed, paused or done goal's message in the lead's place, with its buttons.
private struct NoticeCard: View {
    let notice: GoalStateNotice

    var body: some View {
        let tint: Color = switch notice.phase {
        case .failed: Theme.err
        case .stalled: Theme.block
        case .done: Theme.done
        default: Theme.line
        }
        CardBox(tint: tint) {
            HStack(spacing: 8) {
                PhaseMark(phase: notice.phase)
                Text(notice.title).font(Theme.ui(13, weight: .bold)).foregroundStyle(Theme.fg)
            }
            Text(notice.message).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(notice.actions) { action in
                    CommandChip(
                        label: action.label, command: action.command, arguments: action.arguments,
                        primary: action.primary
                    )
                }
            }
        }
        .axID("goal-notice-\(notice.phase.rawValue)")
    }
}

/// The state glyph of a goal's phase, as the header and notice show it.
struct PhaseMark: View {
    let phase: GoalPhase

    var body: some View {
        switch phase {
        case .running: WorkingGlyphView(size: 11)
        case .needsYou: Circle().fill(Theme.block).frame(width: 8, height: 8)
        case .stalled: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
            .foregroundStyle(Theme.block)
        case .failed: Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(Theme.err)
        case .paused: Image(systemName: "pause.fill").font(.system(size: 9)).foregroundStyle(Theme.fg2)
        case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(Theme.done)
        case .planning: Circle().strokeBorder(Theme.fg3, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2]))
            .frame(width: 9, height: 9)
        case .archived: Image(systemName: "archivebox").font(.system(size: 10)).foregroundStyle(Theme.fg3)
        }
    }
}

/// How the chat words its numbers: pure, so a view stays a layout.
enum LeadWords {
    static func phase(_ phase: LeadSession.Phase, agents: Int) -> String {
        switch phase {
        case .idle: "not running"
        case .connecting: "connecting"
        case .ready, .turn: agents > 0 ? "working with \(agents) agent\(agents == 1 ? "" : "s")" : "waiting"
        case .respawning: "reconnecting"
        case .capped: "waiting for the cap"
        case let .lost(why): "lost: \(why)"
        }
    }

    /// The lead's `**bold**` and `` `code` `` as styled text.
    static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }

    /// `parts 1 to 2 of 8` -> `+1 done`.
    static func delta(_ line: String, unit: String) -> String? {
        let numbers = line.split(separator: " ").compactMap { Int($0) }
        guard numbers.count >= 2 else { return nil }
        let change = numbers[1] - numbers[0]
        return change == 0 ? nil : "\(change > 0 ? "+" : "")\(change) \(unit)"
    }

    /// `finish sooner by 3 h, about 16 h away` -> `3 h sooner`.
    static func finishDelta(_ line: String) -> String? {
        guard let by = line.range(of: " by "), let comma = line.range(of: ",") else { return nil }
        let amount = line[by.upperBound ..< comma.lowerBound]
        return "\(amount) \(line.contains("sooner") ? "sooner" : "later")"
    }

    /// `spend $4.00 to $5.00` -> `+$1`.
    static func spendDelta(_ line: String) -> String? {
        let numbers = line.split(whereSeparator: { " $".contains($0) }).compactMap { Double($0) }
        guard numbers.count >= 2 else { return nil }
        let change = numbers[1] - numbers[0]
        return String(format: "%@$%.0f", change < 0 ? "-" : "+", abs(change))
    }
}
