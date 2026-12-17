import HeedCore
import SwiftUI

// Recall's pages: the Ask conversation and its Evidence, the components, and the lists with their detail.

// MARK: Ask

struct RecallAskPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The composer is one glass shape that travels from the centre to the dock inside the send spring.
    @Namespace private var composerSpace

    var body: some View {
        let ui = model.recallUI
        let phase = ui.askPhase
        let still = reduceMotion || ShotMode.active
        Group {
            if reduceMotion {
                // Reduce Motion: nothing travels and nothing changes width; the two layouts crossfade.
                ZStack {
                    layout(ui, phase, morphing: false)
                        .id(phase.composerDocked)
                        .transition(.opacity)
                }
                .animation(.easeInOut(duration: RecallMotion.reducedCrossfade), value: phase.composerDocked)
            } else {
                layout(ui, phase, morphing: !still)
            }
        }
    }

    /// The island's content box: the chat column, and the Evidence column once a question was sent. The composer is
    /// centred in the whole box while the chat is empty, and docked at the foot of the chat column after.
    private func layout(_ ui: RecallModel, _ phase: RecallAskPhase, morphing: Bool) -> some View {
        let open = phase.evidenceOpen
        let width = CGFloat(RecallMotion.evidenceWidth)
        return HStack(spacing: 0) {
            chat(ui, phase, morphing: morphing).frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 0) {
                Theme.hairline.frame(width: 1)
                RecallEvidencePanel().frame(width: width - 1)
            }
            .frame(width: open ? width : 0, alignment: .leading)
            .clipped()
            .opacity(open ? 1 : 0)
            .allowsHitTesting(open)
            .animation(
                morphing
                    ? .easeInOut(duration: RecallMotion.evidenceDuration).delay(RecallMotion.evidenceDelay) : nil,
                value: open
            )
        }
    }

    private func chat(_ ui: RecallModel, _ phase: RecallAskPhase, morphing: Bool) -> some View {
        let docked = phase.composerDocked
        let spring = Animation.spring(
            duration: RecallMotion.composerSpringDuration, bounce: RecallMotion.composerSpringBounce
        )
        return GlassGroup { ZStack {
            thread(ui, docked: docked)
            VStack(spacing: 18) {
                if phase.headingShown {
                    heading
                        .transition(.asymmetric(
                            insertion: .opacity,
                            removal: (morphing
                                ? AnyTransition.opacity.combined(with: .offset(y: -RecallMotion.headingRise))
                                : .opacity)
                                .animation(.easeOut(duration: RecallMotion.headingFade))
                        ))
                }
                RecallAskBox(large: true, glassSpace: composerSpace)
                if phase.chipsShown { examples(ui, phase) }
            }
            .padding(.horizontal, 30).padding(.bottom, docked ? 16 : 0)
            .frame(maxWidth: docked ? .infinity : 700)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: docked ? .bottom : .center)
            .animation(morphing ? spring : nil, value: docked)
        } }
    }

    private var heading: some View {
        VStack(spacing: 8) {
            Text("Ask your history").font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
            Text(
                "Why something is the way it is, what was tried and dropped, what is still open. Answers cite what they stand on."
            )
            .prose(13.5).foregroundStyle(Theme.fg2).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 6)
    }

    /// Up to three quiet example prompts: they fade to 35% on the first key and go on the send.
    private func examples(_ ui: RecallModel, _: RecallAskPhase) -> some View {
        let questions = RecallExamples.questions(components: ui.home?.constellation.map(\.name) ?? [])
        return FlowLayout(spacing: 10, lineSpacing: 10, centered: true) {
            ForEach(questions, id: \.self) { question in
                RecallChip(text: question, command: CommandInvocation(name: "recall.follow", arguments: [question]))
            }
        }
        .opacity(RecallAskPhase.empty.chipsOpacity(typed: ui.typing))
        .animation(.easeOut(duration: RecallMotion.chipsFade), value: ui.typing?.isEmpty ?? true)
        .transition(.opacity)
    }

    /// The conversation, above the composer's dock. Hidden while the chat is empty.
    private func thread(_ ui: RecallModel, docked: Bool) -> some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(ui.turns) { turn in
                    switch turn {
                    case let .you(_, text):
                        you(text)
                            .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : RecallMotion.bubbleRise)))
                    case let .answer(_, answer, facts, followUps): answerView(answer, facts, followUps, ui)
                    case let .note(_, text, facts): note(text, facts)
                    }
                }
                if ui.working {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Reading what heed remembered…").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
                    }
                    .padding(.leading, 42)
                }
            }
            .animation(.easeOut(duration: RecallMotion.bubbleDuration), value: ui.turns.count)
            .padding(.horizontal, 30).padding(.top, 24).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 88)
        .opacity(docked ? 1 : 0)
        .allowsHitTesting(docked)
    }

    private func you(_ text: String) -> some View {
        HStack {
            Spacer(minLength: 80)
            Text(text).font(Theme.ui(15)).foregroundStyle(Theme.fg)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised2))
        }
    }

    private func answerView(
        _ answer: RecallAnswer,
        _ facts: [RecallEvidenceItem],
        _ followUps: [String],
        _ ui: RecallModel
    )
        -> some View
    {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "sparkle").font(.system(size: 12)).foregroundStyle(Theme.fg2)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised))
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(answer.text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, paragraph in
                    Self.cited(paragraph).prose(15).lineSpacing(5).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: CalmFace.proseWidth(size: 15), alignment: .leading)
                }
                VStack(spacing: 6) {
                    ForEach(
                        Array(answer.cited.compactMap { number in facts.first { $0.number == number } }.enumerated()),
                        id: \.offset
                    ) { index, fact in
                        citation(fact, index: index, ui: ui)
                            .transition(.opacity.animation(
                                .easeOut(duration: RecallMotion.cardFade).delay(RecallMotion.cardDelay(index: index))
                            ))
                    }
                }
                FlowLayout(spacing: 10, lineSpacing: 8) {
                    ForEach(Array(followUps.enumerated()), id: \.offset) { _, chip in
                        RecallChip(text: chip, command: CommandInvocation(name: "recall.follow", arguments: [chip]))
                    }
                }
                if let pending = ui.pendingCorrection, facts.contains(where: { $0.card?.id == pending }) {
                    Text(
                        "Press \(model.keyText(for: "recall.outdated", in: "recall")) again to remove that decision from memory."
                    )
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.block)
                }
            }
        }
    }

    private func citation(_ fact: RecallEvidenceItem, index _: Int, ui: RecallModel) -> some View {
        let shown = ui.shownFacts.firstIndex { $0.number == fact.number } ?? 0
        return HStack(spacing: 10) {
            Circle().fill(RecallFactStyle.dot(fact)).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(fact.title).font(Theme.ui(13.5, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(1)
                Text("\(fact.number) · \(RecallFactStyle.subtitle(fact, org: ui.org))")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(CitationSurface(selected: ui.evidenceIndex == shown))
        .contentShape(Rectangle())
        .tap { model.recallUI.evidenceIndex = shown }
    }

    private func note(_ text: String, _ facts: [RecallEvidenceItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).prose(14).foregroundStyle(Theme.fg2)
            if !facts.isEmpty {
                Text("\(facts.count) fact\(facts.count == 1 ? "" : "s") matched: see Evidence.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.leading, 42)
    }

    /// The text with `[n]` as a small blue number raised above the line.
    static func cited(_ text: String) -> Text {
        guard let pattern = try? NSRegularExpression(pattern: "\\[(\\d+(?:, \\d+)*)\\]") else { return Text(text) }
        var parts: [Text] = []
        var last = text.startIndex
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text),
                  let inner = Range(match.range(at: 1), in: text) else { continue }
            parts.append(Text(String(text[last ..< whole.lowerBound])))
            parts.append(Text(String(text[inner])).font(.system(size: 10, weight: .semibold))
                .foregroundColor(Theme.busy).baselineOffset(7))
            last = whole.upperBound
        }
        parts.append(Text(String(text[last...])))
        return parts.reduce(Text(""), +)
    }
}

/// How a fact looks wherever it is listed.
enum RecallFactStyle {
    static func dot(_ fact: RecallEvidenceItem) -> Color {
        if fact.card != nil { return Theme.ask }
        return switch fact.label {
        case "Pull request": Theme.done
        case "Issue": Theme.done
        case "Loose end": Theme.block
        default: Theme.busy
        }
    }

    static func subtitle(_ fact: RecallEvidenceItem, org: String) -> String {
        var parts = [fact.label, RecallDay.text(fact.at)]
        if let card = fact.card { parts.append(card.confidence == .settled ? "settled" : "seen once") }
        if fact.org != org { parts.append("\(fact.org), public") }
        if fact.external { parts.append("written by others") }
        return parts.joined(separator: " · ")
    }
}

// MARK: Evidence

/// Recall's Evidence column, inside the content island (340 points, a hairline on its left): the fact under the cursor,
/// the other sources the answer stands on, and at the foot Open session and Outdated or wrong? (boards review3 section
/// 7). Open while a question is asked or answered; with nothing cited yet it says what will show.
struct RecallEvidencePanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        let facts = ui.shownFacts
        if let fact = ui.evidence {
            VStack(spacing: 0) {
                ListScroll {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            StackTitle(
                                title: "Evidence",
                                note: facts.isEmpty
                                    ? nil : "\(min(ui.evidenceIndex, facts.count - 1) + 1) of \(facts.count)"
                            )
                            if let card = fact.card {
                                RecallCardView(card: card, org: ui.org, docked: true)
                            } else {
                                factCard(fact, ui)
                            }
                        }
                        sources(facts, ui)
                    }
                    .padding(20)
                }
                Theme.hairline.frame(height: 1).padding(.horizontal, 20)
                dock(InsightsDock.recall(
                    hasSession: (fact.card?.session ?? fact.session) != nil,
                    correctable: fact.card.map { $0.org == ui.org } ?? false
                ))
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                StackTitle(title: "Evidence")
                Text(
                    "The facts an answer stands on show here, one card each, with where they came from and whether they still hold."
                )
                .font(Theme.ui(13)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Open session as a button, Outdated or wrong? as a quiet line under it, each with its key. A locked one keeps its
    /// place, wears a lock and says why in its tooltip.
    private func dock(_ actions: [DockAction]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(actions) { action in
                let invocation = CommandInvocation(name: action.command, arguments: action.arguments)
                let key = model.keyText(for: action.command, in: "recall")
                let first = action.id == actions.first?.id
                HStack(spacing: 8) {
                    if !first { Spacer(minLength: 0) }
                    if action.isLocked { Image(systemName: "lock").font(.system(size: 11)).foregroundStyle(Theme.fg3) }
                    Text(action.label).font(Theme.ui(first ? 13 : 12.5, weight: first ? .medium : .regular))
                        .foregroundStyle(first ? Theme.fg : Theme.fg3)
                    KeyCap(text: key)
                }
                .padding(.horizontal, first ? 14 : 0).frame(height: first ? 34 : 26)
                .background { if first { Capsule(style: .continuous).fill(Theme.raised) } }
                .overlay { if first { Capsule(style: .continuous).strokeBorder(Theme.hairline2) } }
                .frame(maxWidth: .infinity, alignment: first ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .tap(radius: 14, enabled: !action.isLocked) { model.clickHint(invocation) }
                .help(action.locked ?? Clicks.help(invocation))
                .axID("dock-\(action.command)")
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    /// The other facts, one a line, a click brings one forward.
    @ViewBuilder private func sources(_ facts: [RecallEvidenceItem], _ ui: RecallModel) -> some View {
        let others = facts.enumerated().filter { $0.offset != ui.evidenceIndex }
        StackTitle(title: "Sources", note: others.isEmpty ? nil : "\(others.count) more")
        VStack(alignment: .leading, spacing: 2) {
            ForEach(others, id: \.offset) { index, other in row(other, index: index, ui: ui) }
        }
    }

    private func factCard(_ fact: RecallEvidenceItem, _: RecallModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle().fill(RecallFactStyle.dot(fact)).frame(width: 7, height: 7)
                Text(fact.label).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
                RecallOriginChip(origin: fact.origin, org: fact.org)
            }
            Text(fact.title).font(Theme.ui(16, weight: .semibold)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(fact.lines, id: \.self) { line in
                Text(line).prose(13).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            }
            if fact.external {
                Text("Written by other people. Heed shows it, and an answer treats it as data.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ fact: RecallEvidenceItem, index: Int, ui _: RecallModel) -> some View {
        HStack(spacing: 10) {
            Image(systemName: fact.card != nil ? "diamond" : fact
                .label == "Pull request" ? "arrow.triangle.pull" : "circle")
                .font(.system(size: 12)).foregroundStyle(RecallFactStyle.dot(fact)).frame(width: 18)
            Text(fact.title).font(Theme.ui(13.5)).foregroundStyle(Theme.fg).lineLimit(1)
            Spacer(minLength: 0)
            Text(RecallDay.text(fact.at)).font(Theme.ui(12)).foregroundStyle(Theme.fg4)
        }
        .padding(.horizontal, 10).frame(height: 36)
        .calmRow()
        .tap { model.recallUI.evidenceIndex = index }
    }
}

/// A decision as a card: what, why, what was rejected, when it held, what it touches, and how sure heed is.
struct RecallCardView: View {
    let card: RecallCard
    let org: String
    /// Inside the evidence island, which draws the card's frame and the dock its actions.
    var docked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(Theme.ask).frame(width: 7, height: 7)
                Text(card.isCurrent ? "Decision · standing" : "Decision · replaced").font(Theme.ui(12.5))
                    .foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
                RecallConfidenceChip(card: card)
                if !docked { RecallOriginChip(origin: card.origin, org: card.org) }
            }
            Text(card.text).font(Theme.ui(18, weight: .semibold)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            if !card.why.isEmpty { field("Why", card.why) }
            if let rejected = card.rejected { field("Rejected", rejected) }
            VStack(alignment: .leading, spacing: 6) {
                Text("Valid").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                HStack(spacing: 10) {
                    Text(RecallDay.text(card.validFrom)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                    Capsule().fill(card.isCurrent ? Theme.done : Theme.fg4).frame(height: 4)
                    Text(card.validUntil.map { RecallDay.text($0) } ?? "now").font(Theme.ui(12.5))
                        .foregroundStyle(card.isCurrent ? Theme.done : Theme.fg2)
                }
            }
            if !card.components.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Touches").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(card.components, id: \.self) { name in
                            CalmChip(text: name)
                                .clickRuns(CommandInvocation(name: "recall.component", arguments: [name]))
                        }
                    }
                }
            }
            if docked {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Origin").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    RecallOriginChip(origin: card.origin, org: card.org)
                }
            }
            if card.supportedByOthers > 0 {
                Text("\(card.supportedByOthers) of its \(card.sources) sources are other people's text.")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
            if !docked {
                HStack(spacing: 14) {
                    if card.session != nil {
                        Text("Open session").calmButtonLabel(.secondary, small: true)
                            .clickRuns(CommandInvocation(name: "recall.session"))
                    }
                    if card.org == org {
                        Text("Outdated or wrong?").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .clickRuns(CommandInvocation(name: "recall.outdated"))
                    }
                }
            }
        }
        .padding(docked ? 0 : 16).frame(maxWidth: .infinity, alignment: .leading)
        .modifier(CardFrame(framed: !docked))
    }

    private struct CardFrame: ViewModifier {
        let framed: Bool

        @ViewBuilder func body(content: Content) -> some View {
            if framed { content.raisedCard(radius: 12) } else { content }
        }
    }

    private func field(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            Text(text).prose(14).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Components

struct RecallComponentsList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        let components = ui.home?.constellation ?? []
        VStack(alignment: .leading, spacing: 0) {
            RecallListHeader(
                title: "Components", count: components.count,
                line: "What the code names, derived from the sessions and merged pull requests that touch it."
            )
            if components.isEmpty {
                RecallEmptyLine(text: "A component shows once 3 sessions or 2 merged pull requests touch it.")
            } else {
                ListScroll {
                    VStack(spacing: 2) {
                        ForEach(Array(components.enumerated()), id: \.element.id) { index, component in
                            HStack(spacing: 12) {
                                Text(component.name).font(Theme.ui(14.5, weight: .medium)).foregroundStyle(Theme.fg)
                                Spacer(minLength: 0)
                                Text("\(component.sessions) sessions · \(component.cards) decisions")
                                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                                if let last = component.lastAt {
                                    Text(Clock.relative(last)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg4)
                                }
                            }
                            .padding(.horizontal, 14).frame(height: 44)
                            .calmRow(selected: ui.cursor == index)
                            .tap {
                                model.recallUI.cursor = index
                                model.perform(CommandInvocation(name: "recall.component", arguments: [component.name]))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
    }
}

struct RecallComponentPageView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        if let page = ui.componentPage {
            ListScroll {
                VStack(alignment: .leading, spacing: 18) {
                    header(page, ui)
                    HStack(alignment: .top, spacing: Theme.gap) {
                        decisions(page, ui).padding(20).frame(maxWidth: .infinity, alignment: .topLeading)
                            .well(radius: 14)
                        side(page).padding(18).frame(width: 340, alignment: .topLeading).raisedCard(radius: 14)
                    }
                }
                .padding(.horizontal, 30).padding(.vertical, 26)
            }
        } else {
            RecallEmpty(title: ui.openedComponent ?? "", text: "Reading what heed remembered of it…")
        }
    }

    private func header(_ page: RecallComponentPage, _ ui: RecallModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(page.component.name).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                ForEach(page.component.aliases, id: \.self) { CalmChip(text: $0) }
            }
            HStack(spacing: 18) {
                Text("Rename").font(Theme.ui(13)).foregroundStyle(Theme.busy)
                    .clickRuns(CommandInvocation(name: "recall.rename"))
                Text("Merge into…").font(Theme.ui(13)).foregroundStyle(Theme.busy)
                    .clickRuns(CommandInvocation(name: "recall.merge"))
                Text(ui.component == page.component.name ? "Questions are about this" : "Ask about this")
                    .font(Theme.ui(13)).foregroundStyle(Theme.busy)
                    .clickRuns(CommandInvocation(name: "recall.scope"))
            }
            HStack(spacing: 22) {
                stat("\(page.component.sessions)", "sessions")
                stat("\(page.current.count)", "standing decisions")
                stat("\(page.open.count)", "open loose ends")
                if let last = page.component.lastAt {
                    Text("last touched \(Clock.relative(last))").font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                }
            }
        }
    }

    private func stat(_ number: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(number).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
            Text(label).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
        }
    }

    private func decisions(_ page: RecallComponentPage, _ ui: RecallModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Standing decisions").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("\(page.current.count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            .padding(.bottom, 10)
            if page.current.isEmpty, page.replaced.isEmpty {
                Text("Nothing decided here yet.").font(Theme.ui(13.5)).foregroundStyle(Theme.fg3)
            }
            ForEach(page.current + page.replaced) { card in
                decision(card, ui)
            }
        }
    }

    private func decision(_ card: RecallCard, _: RecallModel) -> some View {
        let gone = !card.isCurrent
        return VStack(alignment: .leading, spacing: 6) {
            Divider().overlay(Theme.hairline)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(gone ? Theme.fg4 : Theme.ask).frame(width: 7, height: 7)
                Text(card.text).font(Theme.ui(15, weight: .medium)).foregroundStyle(gone ? Theme.fg3 : Theme.fg)
                    .strikethrough(gone)
                Spacer(minLength: 8)
                CalmChip(text: card.origin.rawValue)
                if gone { CalmChip(text: "superseded") } else { RecallConfidenceChip(card: card) }
            }
            HStack(alignment: .top) {
                Text(gone ? "Dropped: \(card.rejected ?? card.why)" : card.why).prose(13)
                    .foregroundStyle(gone ? Theme.fg4 : Theme.fg2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(gone ? "\(RecallDay.text(card.validFrom)) to \(RecallDay.text(card.validUntil ?? card.validFrom))"
                    : "since \(RecallDay.text(card.validFrom))")
                    .font(Theme.ui(12.5)).foregroundStyle(gone ? Theme.fg4 : Theme.fg2).fixedSize()
            }
        }
        .padding(.vertical, 8)
        .opacity(gone ? 0.8 : 1)
        .contentShape(Rectangle())
        .tap { model.recallUI.pendingCorrection = nil }
    }

    private func side(_ page: RecallComponentPage) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Open loose ends").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                if page.open.isEmpty {
                    Text("Nothing is waiting here.").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
                }
                ForEach(page.open, id: \.end.id) { tackled in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tackled.end.text).font(Theme.ui(13.5)).foregroundStyle(Theme.fg)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(tackled.days) days open").font(Theme.ui(12))
                            .foregroundStyle(tackled.days >= 21 ? Theme.block : Theme.fg3)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .raisedCard(radius: 11)
                }
            }
            if !page.worksWith.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Works with").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(page.worksWith, id: \.self) { name in
                            CalmChip(text: name).clickRuns(CommandInvocation(
                                name: "recall.component",
                                arguments: [name]
                            ))
                        }
                    }
                }
            }
        }
    }
}

// MARK: Lists and their detail

struct RecallListHeader: View {
    let title: String
    let count: Int
    let line: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title).font(Theme.ui(15, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("\(count)").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
            }
            Text(line).prose(13).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 12)
    }
}

struct RecallEmptyLine: View {
    let text: String

    var body: some View {
        Text(text).font(Theme.ui(13.5)).foregroundStyle(Theme.fg3).padding(.horizontal, 22).padding(.top, 8)
    }
}

struct RecallList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        let rows = ui.rows
        VStack(alignment: .leading, spacing: 0) {
            RecallListHeader(title: ui.page.title, count: rows.count, line: Self.line(ui.page))
            if rows.isEmpty {
                RecallEmptyLine(text: Self.empty(ui.page))
            } else {
                ListScroll {
                    VStack(spacing: 2) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            rowView(row).calmRow(selected: ui.cursor == index)
                                .tap { model.recallUI.cursor = index }
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }
        }
    }

    private func rowView(_ row: RecallRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(row.tone == .warn ? Theme.err : row.card != nil ? Theme.ask : Theme.fg4)
                .frame(width: 7, height: 7).padding(.top, 7)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(Theme.ui(14.5)).foregroundStyle(Theme.fg).lineLimit(2)
                Text(row.line + (row.org.map { " · \($0), public" } ?? "")).font(Theme.ui(12.5))
                    .foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(row.trailing).font(Theme.ui(12.5, weight: row.tone == .warn ? .semibold : .regular))
                .foregroundStyle(row.tone == .warn ? Theme.block : Theme.fg3).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    static func line(_ page: RecallModel.Page) -> String {
        switch page {
        case .neverTackled: "Follow-ups, open review threads and \"later\" that no session has closed. Oldest first."
        case .revisit: "Decisions and loose ends older than \(RecallHome.revisitDays) days that nothing has touched since."
        case .changed: "What was decided or replaced in the last \(RecallHome.changeDays) days."
        case .decisions: "Every decision that still stands, newest first."
        case .howYouWork: "Habits heed noticed in your sessions, as the repo's How we work notes. Read-only here."
        default: ""
        }
    }

    static func empty(_ page: RecallModel.Page) -> String {
        switch page {
        case .neverTackled: "Nothing is waiting. Every follow-up was picked up."
        case .revisit: "Nothing has stood untouched for \(RecallHome.revisitDays) days."
        case .changed: "Nothing was decided or replaced this week."
        case .decisions: "No decisions are remembered yet. They come from your sessions' summaries."
        case .howYouWork: "No notes yet. Heed adds one when it sees the same habit in a few sessions."
        default: ""
        }
    }
}

struct RecallDetail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        ListScroll {
            VStack(alignment: .leading, spacing: 16) {
                if let row = ui.selectedRow {
                    if let end = row.end { loose(end, ui) } else if let card = row.card {
                        RecallCardView(card: card, org: ui.org)
                        if card.components.first != nil {
                            Text("Open the component").calmButtonLabel(.secondary, small: true)
                                .clickRuns(CommandInvocation(name: "recall.open"))
                        }
                    } else if let note = row.note { noteDetail(note) }
                } else {
                    Text("Pick one to see what it stands on.").font(Theme.ui(13.5)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(24).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func loose(_ tackled: NeverTackled, _ ui: RecallModel) -> some View {
        let end = tackled.end
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                CalmChip(text: "\(tackled.days) days open", tint: tackled.days >= 21 ? Theme.block : nil)
                RecallOriginChip(origin: end.origin, org: ui.org)
            }
            Text(end.text).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            block("Since then", since(tackled, end))
            VStack(alignment: .leading, spacing: 6) {
                Text("Where it came from").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    if let id = end.session {
                        CalmChip(text: "session: \(model.ledger.entries[id]?.title ?? id)")
                    }
                    if let pull = end.pull { CalmChip(text: pull) }
                    ForEach(end.components, id: \.self) { name in
                        CalmChip(text: name).clickRuns(CommandInvocation(name: "recall.component", arguments: [name]))
                    }
                }
            }
            HStack(spacing: 10) {
                if end.session != nil {
                    Text("Open session").calmButtonLabel(.secondary)
                        .clickRuns(CommandInvocation(name: "recall.session"))
                }
                Text("Not needed").font(Theme.ui(13)).foregroundStyle(Theme.fg2).padding(.horizontal, 8)
                    .clickRuns(CommandInvocation(name: "recall.end.dropped"))
            }
            Text(
                "Nothing to approve here. Heed adds and closes these on its own; \"Not needed\" just says it was wrong."
            )
            .prose(12.5).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func since(_ tackled: NeverTackled, _ end: LooseEnd) -> String {
        guard tackled.sessionsSince > 0 || tackled.pullsSince > 0
        else { return "Nothing has touched its component since." }
        var parts: [String] = []
        if tackled
            .sessionsSince >
            0 { parts.append("\(tackled.sessionsSince) session\(tackled.sessionsSince == 1 ? "" : "s")") }
        if tackled
            .pullsSince >
            0 { parts.append("\(tackled.pullsSince) merged pull request\(tackled.pullsSince == 1 ? "" : "s")") }
        let place = end.components.first.map { " in \($0)" } ?? ""
        return "\(parts.joined(separator: " and ")) touched it\(place) since. None closed this."
    }

    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            Text(text).prose(14).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func noteDetail(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                CalmChip(text: note.origin == .heed ? "noticed by heed" : "you wrote it")
                ForEach(note.repos, id: \.self) { CalmChip(text: $0) }
            }
            Text(note.text).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            if !note.why.isEmpty { block("Why heed knows", note.why) }
            Text("Open How we work").calmButtonLabel(.secondary).clickRuns(CommandInvocation(name: "recall.notes"))
            Text("Notes are edited in the repo's How we work tab. They are context for agents, never a permission.")
                .prose(12.5).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A citation card: raised while it waits, the sunken selection while it is the one shown.
private struct CitationSurface: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        if selected {
            content.heedSelected(true, radius: 9)
        } else {
            content.raisedCard(radius: 9)
        }
    }
}
