import HeedCore
import SwiftUI

/// Goals › Unassigned (`goal.unassigned`): how new work found its goal. What it decided just now, with reasons, and
/// goals it suggests from work on no goal; on the right, what it asks you (y n m i) and what it learnt from you. How
/// heed decides (signals, the model only when unsure, acting by confidence) shows on top while nothing waits for you,
/// and folds to a line otherwise; `goal.unassigned.how` shows or hides it.
struct UnassignedPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let attach = model.goals.attach
        let rows = attach.rows
        let settings = model.config.goals.attach
        ListScroll {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Spacer(minLength: 12)
                    Text(settings.enabled ? "you do nothing unless heed asks" : "off: [goals] attach = false")
                        .font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                if attach.showsExplainer {
                    HowItWorks(settings: settings)
                } else {
                    HStack(spacing: 8) {
                        Text("How work finds its goal").font(Theme.ui(12.5, weight: .semibold))
                            .foregroundStyle(Theme.fg2)
                        Text("signals, the model only when unsure, acting by confidence")
                            .font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                        Spacer(minLength: 8)
                        KeyHint("goal.unassigned.how", scope: "unassigned", label: "show")
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .well(radius: 12)
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Just now")
                        if attach.feed.isEmpty, attach.suggestions.isEmpty {
                            Text("Nothing yet: heed looks when a session or chat starts, gets its first prompt, tracks "
                                + "a PR or gets a ledger entry.")
                                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            switch row {
                            case .ask: EmptyView()
                            case let .suggestion(suggestion):
                                SuggestionCard(suggestion: suggestion, isCursor: index == attach.cursor)
                                    .tap { model.clickAttachRow(index) }
                                    .hint(model.hintLabel(for: .row(.goals, index)))
                            case let .decision(decision):
                                DecisionCard(decision: decision, isCursor: index == attach.cursor)
                                    .tap { model.clickAttachRow(index) }
                                    .hint(model.hintLabel(for: .row(.goals, index)))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Proposed · \(attach.asks.count)")
                        if attach.asks.isEmpty {
                            Text("No asks: heed is sure, or leaves it.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if case let .ask(decision) = row {
                                AskCard(decision: decision, isCursor: index == attach.cursor)
                                    .tap { model.clickAttachRow(index) }
                                    .hint(model.hintLabel(for: .row(.goals, index)))
                            }
                        }
                        Learnt()
                    }
                    .frame(width: 360)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .shotRegion(.goalsUnassigned)
    }

    static func number(_ value: Double) -> String { String(format: "%.2f", value) }
}

/// How heed decides, in three steps: the signals, the model only when unsure, acting by confidence.
private struct HowItWorks: View {
    @Environment(AppModel.self) private var model
    let settings: AttachSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("How work finds its goal").font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg2)
                Spacer(minLength: 8)
                KeyHint("goal.unassigned.how", scope: "unassigned", label: "hide")
            }
            HStack(alignment: .top, spacing: 12) {
                Step(number: 1, title: "Signals", lead: "Free, local, instant", lines: [
                    "same worktree or branch family", "files touched already on the goal", "a linked PR or issue",
                    "the prompt against GOAL.md", "repo and recency",
                ])
                Step(
                    number: 2, title: "Model", lead: settings.model && model.config.llm.enabled
                        ? "Cheap, only when unsure" : "Off: signals alone",
                    lines: [
                        "Reads the goals and the work; picks a goal or none, with a reason and how sure.",
                        "Logged as a decide call (:log).",
                    ]
                )
                Step(number: 3, title: "Act by confidence", lead: "Every act has undo", lines: [
                    "≥ \(UnassignedPane.number(settings.auto))  attach, \(model.keyText(for: "goal.attach.undo", in: "unassigned")) undoes",
                    "\(UnassignedPane.number(settings.ask))–\(UnassignedPane.number(settings.auto))  ask, one key",
                    "< \(UnassignedPane.number(settings.ask))  leave it, cluster later",
                ])
            }
        }
    }
}

/// One of the three steps on top.
private struct Step: View {
    let number: Int
    let title: String
    let lead: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(number) · \(title.uppercased())").font(Theme.mono(10.5, weight: .semibold))
                .foregroundStyle(Theme.fg3)
            Text(lead).font(Theme.ui(13, weight: .semibold))
            ForEach(lines, id: \.self) { line in
                Text("· " + line).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .well(radius: 12)
    }
}

/// A card in the feed, highlighted under the cursor.
private struct Card<Content: View>: View {
    let isCursor: Bool
    var tint: Color?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .raisedCard(radius: 12, accent: tint)
            .heedSelected(isCursor, radius: 12)
            .contentShape(Rectangle())
    }
}

private struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text).font(Theme.mono(11, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.6)))
            .lineLimit(1).fixedSize()
    }
}

private func kindWord(_ subject: AttachSubject) -> String { subject.kind == .chat ? "Chat" : "Session" }

/// `feature/x · acme/docs-toolkit`: where the work is.
private func place(_ subject: AttachSubject) -> String {
    var parts: [String] = []
    if !subject.branch.isEmpty { parts.append(subject.branch) }
    parts.append(subject.repos.first ?? "no repo")
    return parts.joined(separator: " · ")
}

private struct DecisionCard: View {
    @Environment(AppModel.self) private var model
    let decision: AttachDecision
    let isCursor: Bool

    var body: some View {
        Card(isCursor: isCursor) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(kindWord(decision.subject)): “\(decision.subject.title)”")
                    .font(Theme.ui(13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Badge(text: badge, color: color)
            }
            Text([place(decision.subject), Clock.relative(decision.at)].joined(separator: " · "))
                .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
            Text(decision.verdict.reason).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                .fixedSize(horizontal: false, vertical: true)
            if isCursor {
                HStack(spacing: 14) {
                    if decision.verdict.action == .attach, decision.state == .settled {
                        KeyHint("goal.attach.undo", scope: "unassigned", label: "undo")
                    }
                    KeyHint("goal.ask.move", scope: "unassigned", label: "put on a goal")
                    if decision.state != .ignored { KeyHint(
                        "goal.ask.ignore",
                        scope: "unassigned",
                        label: "ignore like this"
                    ) }
                }
                .font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
            }
        }
    }

    private var goal: String {
        (decision.goal ?? decision.verdict.goal).flatMap { model.goals.snapshot.goal($0)?.title } ?? "a goal"
    }

    private var badge: String {
        switch decision.state {
        case .undone: "undone"
        case .declined: "said no"
        case .ignored: "ignored"
        case .moved: "moved → \(goal)"
        case .accepted: "yes → \(goal)"
        case .clustered: "new goal → \(goal)"
        default:
            switch decision.verdict.action {
            case .attach: "\(decision.label) → \(goal)"
            case .ask: "proposed → \(goal)"
            case .leave: "unassigned"
            case .ignore: "ignored"
            }
        }
    }

    private var color: Color {
        switch decision.state {
        case .undone, .declined, .ignored: Theme.fg3
        case .moved, .accepted, .clustered: Theme.done
        default:
            switch decision.verdict.action {
            case .attach: Theme.done
            case .ask: Theme.block
            case .leave, .ignore: Theme.fg2
            }
        }
    }
}

private struct SuggestionCard: View {
    let suggestion: GoalSuggestion
    let isCursor: Bool

    var body: some View {
        Card(isCursor: isCursor) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(
                    "\(suggestion.subjects.count) on no goal about \(suggestion.terms.prefix(2).joined(separator: " and "))"
                )
                .font(Theme.ui(13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Badge(text: "suggest new goal", color: Theme.busy)
            }
            Text(suggestion.place).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            Text("Offers “\(suggestion.title)”, with a drafted GOAL.md: "
                + suggestion.subjects.map(\.title).joined(separator: " · "))
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            if isCursor {
                HStack(spacing: 14) {
                    KeyHint("goal.ask.yes", scope: "unassigned", label: "make the goal")
                    KeyHint("goal.ask.no", scope: "unassigned", label: "not a goal")
                }
                .font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
            }
        }
    }
}

/// One ask: the thing, the goal, why, and the four keys.
struct AskCard: View {
    @Environment(AppModel.self) private var model
    let decision: AttachDecision
    let isCursor: Bool
    var scope = "unassigned"
    /// ASK's ring, when the card is answered in Needs you rather than in Unassigned.
    var ring: Color?

    var body: some View {
        let goal = decision.verdict.goal.flatMap { model.goals.snapshot.goal($0)?.title } ?? "a goal"
        Card(isCursor: isCursor, tint: ring ?? Theme.block.opacity(isCursor ? 0.8 : 0.4)) {
            (Text("Put \(decision.subject.kind == .chat ? "chat" : "session") ")
                + Text("“\(decision.subject.title)”").fontWeight(.semibold) + Text(" on ")
                + Text(goal).fontWeight(.semibold) + Text("?"))
                .font(Theme.ui(13)).fixedSize(horizontal: false, vertical: true)
            Text("\(Int((decision.verdict.confidence * 100).rounded()))% · " + decision.verdict.reason)
                .font(Theme.ui(12)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            let others = decision.candidates.filter { $0.goal != decision.verdict.goal }
            if !others.isEmpty {
                Text("also: " + others.map { candidate in
                    let title = model.goals.snapshot.goal(candidate.goal)?.title ?? candidate.goal
                    return "\(title) \(Int((candidate.confidence * 100).rounded()))%"
                }.joined(separator: " · "))
                    .font(Theme.mono(11)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 14) {
                KeyHint("goal.ask.yes", scope: scope, label: "yes")
                KeyHint("goal.ask.no", scope: scope, label: "no")
                KeyHint("goal.ask.move", scope: scope, label: "other goal")
                KeyHint(
                    "goal.ask.ignore",
                    scope: scope,
                    label: decision.subject.kind == .chat
                        ? "ignore chats like this" : "ignore like this"
                )
            }
            .font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            .opacity(isCursor ? 1 : 0.55)
        }
    }
}

/// What heed learnt from you: the rules file, its problems, and today's numbers.
private struct Learnt: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let attach = model.goals.attach
        GoalPanel(
            title: "It learns from you",
            note: "\(attach.rules.rules.count) rule\(attach.rules.rules.count == 1 ? "" : "s")"
        ) {
            Text(
                "Undo, \(model.keyText(for: "goal.ask.no", in: "unassigned")), a move or "
                    + "\(model.keyText(for: "goal.ask.ignore", in: "unassigned")) adds a line to attach.rules (“never branch:feature/x-* -> goal”), and rules apply "
                    + "before any signal. Plain lines you can edit."
            )
            .font(Theme.ui(12)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            ForEach(attach.rules.rules.suffix(3), id: \.line) { rule in
                Text(rule.text).font(Theme.mono(11)).foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(attach.rules.problems.prefix(2), id: \.line) { problem in
                Text(problem.description).font(Theme.mono(11)).foregroundStyle(Theme.err).lineLimit(2)
            }
            Text(Paths.tilde(model.goals.files.rules.path))
                .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.head)
            Text("today: " + attach.today(now: Clock.now).text)
                .font(Theme.mono(11)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The sidebar's last row: what is on no goal, below the goals.
struct UnassignedRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // The foot is drawn over the rail, outside its environment, so the rail's state is read from the model.
        let shut = model.isRailCollapsed("goals")
        let goals = model.goals
        let current = goals.pane == .unassigned
        Group {
            if shut { ring(goals).frame(maxWidth: .infinity).padding(.vertical, 8) } else { row(goals) }
        }
        .heedSelected(current, radius: 12)
        .heedHover(radius: 12)
        .padding(.horizontal, shut ? 8 : 6)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .tap(hover: false) { model.perform(CommandInvocation(name: "goal.unassigned")) }
        .help("Unassigned")
    }

    private func ring(_ goals: GoalsBrowser) -> some View {
        ZStack {
            Circle().stroke(Theme.fg3, style: StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
            Text("\(goals.attach.unassignedCount)").font(Theme.mono(10, weight: .semibold))
                .foregroundStyle(Theme.fg2)
        }
        .frame(width: 30, height: 30)
    }

    private func row(_ goals: GoalsBrowser) -> some View {
        // Nothing waiting: the foot is quiet, and says so.
        let empty = goals.attach.unassignedCount == 0 && goals.attach.asks.isEmpty
        return HStack(spacing: 12) {
            ring(goals)
            VStack(alignment: .leading, spacing: 3) {
                Text("Unassigned").font(Theme.ui(13, weight: .semibold)).foregroundStyle(empty ? Theme.fg3 : Theme.fg)
                Text(empty ? "nothing waiting" : goals.attach.asks.isEmpty ? "work heed left alone"
                    : "\(goals.attach.asks.count) proposed · "
                    + "\(max(goals.attach.unassignedCount - goals.attach.asks.count, 0)) left")
                    .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 0)
            if !empty { KeyHint("goal.unassigned", scope: "goals") { EmptyView() } }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
