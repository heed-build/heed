import HeedCore
import SwiftUI

/// Insights' ledger (`history.ledger`): every piece of work with the summary heed had written of it, kept after its
/// worktree is gone, in three-line rows under week headers; the entry under the cursor as a column of cards on the
/// right (summary with its versions, decisions, follow-ups, then the facts).
struct LedgerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ledger = model.ledger
        let rows = ledger.rows
        let groups = LedgerGroups.groups(rows, now: Clock.now)
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    FacetFilterBar(
                        view: .ledger, stacked: geometry.size.width < 900,
                        noun: model.filterTotal(.ledger) == 1 ? "entry" : "entries"
                    )
                    .padding(.horizontal, 16).padding(.bottom, 6)
                    ListBody(
                        count: rows.count, cursor: ledger.cursor, ids: rows.map(\.id), empty: empty,
                        hintView: .ledger,
                        groups: Dictionary(uniqueKeysWithValues: groups.map { (
                            $0.indices[0],
                            ($0.title, $0.indices.count)
                        ) }),
                        sortedBy: "newest first"
                    ) { index in
                        LedgerRow(
                            entry: rows[index],
                            isCursor: index == ledger.cursor,
                            writing: ledger.writing.contains(rows[index].id)
                        )
                    }
                    .shotRegion(.ledgerList)
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .frame(height: geometry.size.height, alignment: .top)
                .clipped()
                if geometry.size.width >= 1000, let entry = ledger.selected {
                    LedgerDetail(
                        entry: entry, writing: ledger.writing.contains(entry.id),
                        reopenable: model.history.contains { $0.id == entry.id },
                        versions: ledger.selectedVersions, shownIndex: ledger.shownIndex
                    )
                    .frame(height: geometry.size.height)
                    .padding(.leading, Theme.gap)
                    .shotRegion(.ledgerDetail)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
    }

    private var empty: String {
        if !model.ledger.entries.isEmpty { return "Nothing matches." }
        return "No summaries yet. Heed writes one when a PR opens or merges, before a worktree is removed, or after a "
            + "day idle ([summary] when); \(model.keyText(for: "ledger.summarize", in: "ledger")) writes one now."
    }
}

/// An entry's outcome as its glyph: merged is the green check, abandoned a hollow ring, promoted a blue spinner, one
/// still going a spinner.
struct LedgerGlyph: View {
    let outcome: String

    var body: some View {
        switch outcome {
        case "merged": OutcomeGlyph(outcome: .merged)
        case "closed": OutcomeGlyph(outcome: .closed)
        case "abandoned": OutcomeGlyph(outcome: .abandoned)
        case "cleaned up": OutcomeGlyph(outcome: .cleanedUp)
        case "promoted", "active", "PR open": StateGlyph(state: .working)
        default: StateGlyph(state: .idle)
        }
    }

    /// The outcome word's colour: green for merged, blue for promoted, amber for cleaned up, quiet for the rest.
    static func tone(_ outcome: String) -> Color {
        switch outcome {
        case "merged": Theme.done
        case "promoted", "PR open", "active": Theme.busy
        case "cleaned up": Theme.block
        default: Theme.fg3
        }
    }
}

/// Three lines: the title and its day; repo, agent, PR, outcome and how long; the summary, two lines at most.
private struct LedgerRow: View {
    let entry: LedgerEntry
    let isCursor: Bool
    let writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                LedgerGlyph(outcome: entry.outcome).frame(width: 16)
                Text(entry.title.isEmpty ? entry.branch : entry.title)
                    .font(Theme.ui(14, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(1)
                Spacer(minLength: 6)
                Text(LedgerGroups.dayWord(entry.updatedAt, now: Clock.now))
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            HStack(spacing: 6) {
                if let repo = entry.repos.first.flatMap(Self.repo) {
                    OrgTile(org: repo.org, color: repo.color, size: 14)
                    Text(repo.name)
                } else {
                    ChatGlyph(size: 11)
                    Text("chat")
                }
                dot
                Text(entry.agent)
                if let pull = entry.pulls.last {
                    dot
                    Text(verbatim: "#\(pull.number)")
                }
                dot
                Text(writing ? "writing…" : entry.outcome).foregroundStyle(LedgerGlyph.tone(entry.outcome))
                if let time = lifetime {
                    dot
                    Text(time)
                }
            }
            .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            .padding(.leading, 26)
            Text(entry.what ?? entry.summary ?? "No summary yet.")
                .font(Theme.ui(13))
                .foregroundStyle(entry.what ?? entry.summary == nil ? Theme.fg4 : Theme.fg3)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 26)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .calmRow(selected: isCursor)
        .padding(.horizontal, 10)
    }

    private var dot: some View { Text("·").foregroundStyle(Theme.fg4) }

    private var lifetime: String? {
        entry.endedAt.map { Durations.short($0.timeIntervalSince(entry.startedAt)) }
    }

    static func repo(_ slug: String) -> Repo? {
        let parts = slug.split(separator: "/").map(String.init)
        return parts.count == 2 ? Repo(org: parts[0], name: parts[1]) : nil
    }
}

enum LedgerDates {
    /// `12–14 Oct`, `14 Oct`, `since 12 Oct`.
    static func span(_ entry: LedgerEntry) -> String {
        let day = Date.FormatStyle().day().month(.abbreviated)
        guard let end = entry.endedAt else { return "since " + entry.startedAt.formatted(day) }
        let calendar = Calendar.current
        if calendar.isDate(entry.startedAt, inSameDayAs: end) { return end.formatted(day) }
        return entry.startedAt.formatted(.dateTime.day()) + "–" + end.formatted(day)
    }
}

private struct LedgerDetail: View {
    @Environment(AppModel.self) private var model
    let entry: LedgerEntry
    let writing: Bool
    let reopenable: Bool
    var versions: [LedgerVersion] = []
    var shownIndex: Int?

    /// The version shown, when the entry has any: its title, summary, decisions and follow-ups stand in for the
    /// entry's own (the facts below stay the entry's).
    private var version: LedgerVersion? { shownIndex.map { versions[$0] } }
    private var isLatest: Bool { shownIndex.map { $0 == versions.count - 1 } ?? true }
    private var title: String { version?.entry.title ?? entry.title }
    /// The entry as shown: the version stepped to, else the entry as it is now.
    private var shown: LedgerEntry { version?.entry ?? entry }
    private var summary: String? { shown.what ?? shown.summary }
    private var decisions: [String] { version?.entry.decisions ?? entry.decisions }
    private var followUps: [String] { version?.entry.followUps ?? entry.followUps }

    var body: some View {
        let actions = InsightsDock.ledger(writing: writing, reopenable: reopenable)
        InsightsStack(
            actions: actions,
            dock: { ActionsDock(tab: InsightsDock.tab(id: nil, word: entry.outcome), actions: actions) },
            entry: { summaryIsland },
            clamped: { rest }
        )
    }

    /// The version switcher and when it was written, the title, who and what, and the summary with its fields.
    @ViewBuilder private var summaryIsland: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if versions.count > 1, let index = shownIndex { switcher(index) }
                Spacer(minLength: 0)
                Text(Clock.relative(version?.writtenAt ?? entry.summarizedAt ?? entry.updatedAt, named: true))
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
            HStack(spacing: 10) {
                LedgerGlyph(outcome: entry.outcome)
                Text(title).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }
            meta
            Theme.hairline.frame(height: 1)
            StackTitle(title: "Summary")
            Text(summary ?? (writing ? "Writing…" : "No summary yet."))
                .prose(shown.isStructured ? 15 : 14, weight: shown.isStructured ? .medium : .regular)
                .foregroundStyle(summary == nil ? Theme.fg3 : Theme.fg)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if shown.isStructured { fields }
            if isLatest, let failure = entry.failure {
                Text("The last attempt failed: \(failure)")
                    .font(Theme.ui(12))
                    .foregroundStyle(Theme.block)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(sourceLine.replacingOccurrences(of: "Summary · ", with: "").capitalizedFirst)
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }

    /// Decisions, follow-ups, the versions, the numbers and the files: the clamped island.
    @ViewBuilder private var rest: some View {
        if !decisions.isEmpty {
            StackTitle(title: "Decisions", note: "\(decisions.count)")
            marks(decisions, done: true)
        }
        if !followUps.isEmpty {
            if !decisions.isEmpty { Theme.hairline.frame(height: 1) }
            StackTitle(title: "Follow-ups", note: "\(followUps.count)")
            marks(followUps, done: false)
        }
        if !versions.isEmpty {
            if !decisions.isEmpty || !followUps.isEmpty { Theme.hairline.frame(height: 1) }
            versionsSection.shotRegion(.ledgerVersions)
        }
        if !decisions.isEmpty || !followUps.isEmpty || !versions.isEmpty { Theme.hairline.frame(height: 1) }
        StackTitle(title: "Numbers")
        VStack(spacing: 7) {
            fact("Lifetime", lifetime)
            if let time = entry.agentTime {
                fact("Agent time", (entry.agentTimeEstimated ? "≈ " : "") + Durations.short(time) + " · \(entry.agent)")
            }
            if let diff = entry.diff { fact("Diff", diff.text) }
            if !entry.pulls.isEmpty { fact("PRs", entry.pulls.map { "#\($0.number)" }.joined(separator: ", ")) }
            if let usage = entry.usage, !usage.tokens.isEmpty {
                fact(
                    "Used",
                    [
                        usage.model,
                        Counts.text(usage.tokens.allInput + usage.tokens.output) + " tokens",
                        usage.costUSD.map { String(format: "$%.2f", $0) },
                    ]
                    .compactMap(\.self).joined(separator: " · ")
                )
            }
            fact("Outcome", entry.outcome)
        }
        .padding(14)
        .well(radius: 12)
        if !entry.files.isEmpty {
            Theme.hairline.frame(height: 1)
            StackTitle(title: "Files", note: "\(entry.files.count)")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(entry.files, id: \.self) { file in
                    Text(file).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                        .truncationMode(.head)
                }
            }
        }
    }

    /// Why, the components it affects and how, under the what: the structured summary's other three fields.
    @ViewBuilder private var fields: some View {
        if let why = shown.why, !why.isEmpty { field("Why") { Text(why).foregroundStyle(Theme.fg) } }
        if let affects = shown.affects, !affects.isEmpty {
            field("Affects") {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(affects, id: \.self) { CalmChip(text: $0) }
                }
            }
        }
        if let how = shown.how, !how.isEmpty { field("How") { Text(how).foregroundStyle(Theme.fg2) } }
    }

    private func field(_ label: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg3)
                .frame(width: 50, alignment: .leading).padding(.top, 1)
            content().font(Theme.prose(13.5)).tracking(0).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// `docs-toolkit  claude  PR #2841 merged  2 h 8 m  agent time 1 h 41 m  $0.12`.
    private var meta: some View {
        // Wraps: in a 400 pt stack a line of six parts does not fit, and a cut part says nothing.
        FlowLayout(spacing: 10, lineSpacing: 4) {
            HStack(spacing: 6) {
                if let repo = entry.repos.first.flatMap(LedgerRow.repo) {
                    OrgTile(org: repo.org, color: repo.color, size: 14)
                    Text(repo.name)
                } else {
                    ChatGlyph(size: 11)
                    Text("chat")
                }
            }
            Text(entry.agent)
            if let pull = entry.pulls.last { Text(verbatim: "PR #\(pull.number) \(entry.outcome)") }
            if let end = entry.endedAt { Text(Durations.short(end.timeIntervalSince(entry.startedAt))) }
            if let time = entry.agentTime { Text("agent time \(Durations.short(time))") }
            if let cost = entry.usage?.costUSD { Text(String(format: "$%.2f", cost)) }
        }
        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
    }

    /// The version switcher: `‹ v2 of 2 ›`, as `<` and `>` step.
    private func switcher(_ index: Int) -> some View {
        HStack(spacing: 6) {
            stepper("chevron.left", "ledger.version.older", enabled: index > 0)
            Text("v\(index + 1)").font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
            Text("of \(versions.count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            stepper("chevron.right", "ledger.version.newer", enabled: index < versions.count - 1)
        }
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised2))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
    }

    private func stepper(_ symbol: String, _ command: String, enabled: Bool) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .medium))
            .foregroundStyle(enabled ? Theme.fg2 : Theme.fg4)
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            .tap { if enabled { model.perform(CommandInvocation(name: command)) } }
    }

    /// The versions as chips, `1 · PR opened`, the one shown lifted; and what it changed from the one before it. A
    /// click shows one, as `<` and `>` step.
    private var versionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            StackTitle(title: LedgerVersioning.count(versions.count))
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(Array(versions.enumerated()), id: \.element.id) { index, item in
                    let on = index == shownIndex
                    Text("\(index + 1) · " + Self.chip(item))
                        .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.fg : Theme.fg2)
                        .padding(.horizontal, 10).frame(height: 28)
                        .heedSelected(on, radius: 8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
                        .tap { model.ledger.showVersion(index) }
                        .help(Clock.relative(item.writtenAt, named: true))
                }
            }
            if let index = shownIndex {
                let change = LedgerVersioning.change(
                    from: index > 0 ? versions[index - 1].entry : nil,
                    to: versions[index].entry
                )
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(change.lines, id: \.self) { line in
                        Text(line).font(Theme.ui(12)).foregroundStyle(Self.tone(line))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.leading, 2)
            }
        }
    }

    /// What wrote a version, as a chip says it: `PR opened`, `edited`, `written`.
    private static func chip(_ item: LedgerVersion) -> String {
        item.trigger ?? "written"
    }

    private static func tone(_ line: String) -> Color {
        if line.hasPrefix("+") { return Theme.done }
        if line.hasPrefix("−") { return Theme.block }
        return Theme.fg2
    }

    /// `Summary · written when the PR was opened, 3 h ago`.
    private var sourceLine: String {
        guard summary != nil else { return "Summary" }
        if let version {
            let when = ", " + Clock.relative(version.writtenAt, named: true)
            switch version.trigger {
            case "edited": return "Summary · edited by you" + when
            case "renamed": return "Summary · renamed" + when
            case let trigger?: return "Summary · written " + (
                    trigger == "on demand" ? "on demand" : "when \(trigger)"
                ) +
                    when
            case nil: return "Summary" + when
            }
        }
        let when = entry.summarizedAt.map { ", " + Clock.relative($0, named: true) } ?? ""
        switch entry.source {
        case .edited: return "Summary · edited by you" + when
        case .signOff: return "Summary · the agent's own sign-off" + when
        default: return "Summary · written " + (entry.trigger.map { $0 == "on demand" ? "on demand" : "when \($0)" }
                ?? "") + when
        }
    }

    private var lifetime: String {
        let day = Date.FormatStyle().day().month(.abbreviated).hour().minute()
        guard let end = entry.endedAt else { return "since " + entry.startedAt.formatted(day) }
        return Durations.short(end.timeIntervalSince(entry.startedAt)) + " · " + LedgerDates.span(entry)
    }

    /// Decisions with a check, follow-ups with an empty box.
    private func marks(_ items: [String], done: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 10) {
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.done).frame(width: 14, height: 18)
                    } else {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.fg3, lineWidth: 1.2)
                            .frame(width: 13, height: 13).padding(.top, 2).padding(.horizontal, 0.5)
                    }
                    Text(item).font(Theme.ui(13.5)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.fg3)
            Spacer()
            Text(value).foregroundStyle(Theme.fg).lineLimit(1)
        }
        .font(Theme.ui(12.5))
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
