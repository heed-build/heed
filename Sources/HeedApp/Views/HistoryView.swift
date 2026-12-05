import HeedCore
import SwiftUI

/// Insights › History (`history.list`): the work that ended by day, each piece with its story on the line under it and
/// what belongs to no session as quiet lines, and the piece of work under the cursor told in full on the right. The
/// filter bar narrows it (the keys `t` `r` `w` `K` `c` show as tokens), the sort header orders each day (`s`), and
/// `e`, or the switch, unfolds every event as its own line: what the timeline was.
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let browser = model.historyBrowser
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    bar(browser, stacked: geometry.size.width < 900)
                    sortHeader(browser)
                    HistoryLines(browser: browser).shotRegion(.historyList)
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .frame(height: geometry.size.height, alignment: .top)
                .clipped()
                if geometry.size.width >= 1150, let line = browser.selected {
                    Group {
                        if let entry = browser.selectedEntry {
                            HistoryDetail(entry: entry, story: browser.story(of: entry.id), facts: browser.facts)
                        } else if case let .event(item) = line {
                            EventDetail(item: item, facts: browser.facts)
                        }
                    }
                    .frame(height: geometry.size.height)
                    .shotRegion(.historyDetail)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
    }

    /// The field, the tokens (what the keys narrow by too), the count, and the Work / Every event switch.
    private func bar(_ browser: HistoryBrowser, stacked: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            FacetFilterBar(
                view: .history, stacked: stacked, kept: kept(browser), suffix: "last \(HistoryBrowser.days) days",
                noun: "ended"
            )
            SegmentedControl(
                options: [(false, "Work"), (true, "Every event")], selection: browser.everyEvent
            ) { wanted in
                if wanted != browser.everyEvent { model.perform(CommandInvocation(name: "history.events")) }
            }
            .help("\(model.keyText(for: "history.events", in: "history")) switches")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    /// What `t`, `r`, `w`, `K` and `c` narrow by, as tokens: the same narrowing, one place to see it.
    private func kept(_ browser: HistoryBrowser) -> [KeptFilter] {
        let filter = browser.filter
        var out: [KeptFilter] = []
        if let outcome = browser.outcome {
            out.append(KeptFilter(title: "outcome", value: outcome.rawValue) {
                model.perform(CommandInvocation(name: "history.outcome", arguments: ["all"]))
            })
        }
        if let repo = filter.repo {
            out.append(KeptFilter(title: "repo", value: String(repo.split(separator: "/").last ?? "")) {
                model.perform(CommandInvocation(name: "timeline.repo", arguments: ["all"]))
            })
        }
        if let place = filter.place {
            out.append(KeptFilter(title: "host", value: place == "local" ? "this Mac" : place) {
                model.perform(CommandInvocation(name: "timeline.where", arguments: ["all"]))
            })
        }
        if browser.everyEvent, filter.kinds != Set(TimelineItem.Kind.allCases) {
            out.append(KeptFilter(
                title: "kind",
                value: TimelineItem.Kind.allCases.filter { filter.kinds.contains($0) }.map(\.title)
                    .joined(separator: ", ")
            ) { model.perform(CommandInvocation(name: "timeline.kind", arguments: ["all"])) })
        }
        if !filter.showGone {
            out.append(KeptFilter(title: "hide", value: "removed worktrees") {
                model.perform(CommandInvocation(name: "timeline.gone"))
            })
        }
        return out
    }

    /// `Ended ↑   Outcome   Open for`: what each day is ordered by; a click picks one, and the picked one again turns
    /// it.
    private func sortHeader(_ browser: HistoryBrowser) -> some View {
        HStack(spacing: 18) {
            ForEach(HistoryFeed.Sort.allCases, id: \.self) { sort in
                let on = browser.sort == sort
                HStack(spacing: 4) {
                    Text(sort.title)
                    if on { Image(systemName: browser.reversed ? "arrow.down" : "arrow.up").font(.system(
                        size: 9,
                        weight: .semibold
                    )) }
                }
                .font(Theme.ui(12, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.fg : Theme.fg3)
                .contentShape(Rectangle())
                .tap { model.perform(CommandInvocation(name: "history.sort", arguments: [sort.rawValue])) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.leading, 28)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }
}

/// The days, and their lines: a piece of work with its story, a quiet line, or (unfolded) one event.
private struct HistoryLines: View {
    @Environment(AppModel.self) private var model
    let browser: HistoryBrowser

    var body: some View {
        let lines = browser.lines
        let cursor = browser.cursor
        if lines.isEmpty {
            empty
        } else {
            GeometryReader { geometry in
                let compact = geometry.size.width < 700
                ScrollViewReader { proxy in
                    ListScroll {
                        ListStack(alignment: .leading, spacing: 0) {
                            ForEach(browser.feed.days, id: \.start) { day in
                                DayHeader(day: day)
                                ForEach(day.indices, id: \.self) { index in
                                    line(lines[index], isCursor: index == cursor, compact: compact)
                                        .hint(model.hintLabel(for: .row(.history, index)))
                                        .contentShape(Rectangle())
                                        .tap { model.clickRow(.history, index) }
                                        // A double-click reopens, as ↩ does here.
                                        .simultaneousGesture(TapGesture(count: 2).onEnded {
                                            model.clickRow(.history, index, open: true)
                                        })
                                        .rightClickMenu { model.rightClickRow(.history, index) } _: {
                                            model.rowMenu(.history, index)
                                        }
                                        .id(lines[index].id)
                                }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                    .onChange(of: browser.cursor) {
                        if lines.indices.contains(browser.cursor) { proxy.scrollTo(lines[browser.cursor].id) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func line(_ line: HistoryFeed.Line, isCursor: Bool, compact: Bool) -> some View {
        switch line {
        case let .work(work) where work.quiet: QuietWorkRow(work: work, isCursor: isCursor)
        case let .work(work): WorkRow(work: work, isCursor: isCursor, compact: compact)
        case let .event(item) where browser.everyEvent: EventRow(item: item, isCursor: isCursor)
        case let .event(item): QuietEventRow(item: item, isCursor: isCursor)
        }
    }

    @ViewBuilder
    private var empty: some View {
        if model.history.isEmpty, browser.items.isEmpty {
            EmptyState(
                title: "Nothing ended yet",
                detail: "A session lands here when you close it (\(model.keyText(for: "session.close"))) or its "
                    + "worktree is removed.",
                actions: [
                    .init("every event: sessions, worktrees and PRs as they happened", "history.events"),
                    .init("the ledger: a summary of each piece of work", "history.ledger"),
                ]
            )
        } else {
            Text(browser.unavailable && browser.everyEvent
                ? "The event log could not be opened; there are no events to show." : "Nothing matches.")
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// `Today   2 merged · 1 abandoned`: a day and what it came to.
private struct DayHeader: View {
    let day: HistoryFeed.Day

    var body: some View {
        HStack(spacing: 8) {
            Text(day.title).font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
            Text(day.totals.text).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 6)
    }
}

/// How a piece of work ended, in words, outlined in its colour.
struct OutcomeBadge: View {
    let outcome: Outcome

    var body: some View {
        Text(outcome.rawValue)
            .font(Theme.mono(11))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .frame(minWidth: 84, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(tint.opacity(0.45)))
            .fixedSize()
    }

    private var tint: Color {
        switch outcome {
        case .merged, .promoted: Theme.done
        case .abandoned: Theme.fg2
        case .closed, .cleanedUp: Theme.fg3
        }
    }
}

/// A piece of work: how it ended, its title and PR, its outcome and how long it was open, then its repo and agent, and
/// under them its story in one line.
private struct WorkRow: View {
    let work: HistoryFeed.Work
    let isCursor: Bool
    let compact: Bool

    var body: some View {
        let session = work.entry.session
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                OutcomeGlyph(outcome: work.entry.outcome).frame(width: 16)
                HStack(spacing: 8) {
                    Text(session.title).font(Theme.ui(14, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(1)
                    if let pull = session.trackedPRs.last {
                        Text(verbatim: "#\(pull.number)").font(Theme.mono(12)).foregroundStyle(Theme.fg2).fixedSize()
                    }
                }
                .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                Text(work.entry.outcome.rawValue).font(Theme.ui(13)).foregroundStyle(tone)
                    .frame(width: 92, alignment: .leading)
                if !compact {
                    Text(Durations.short(work.entry.duration)).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                        .frame(width: 76, alignment: .trailing)
                }
            }
            HStack(spacing: 6) {
                if let repo = session.repos.first {
                    OrgTile(org: repo.org, color: repo.color, size: 14)
                    Text(repo.name)
                    Text("·")
                }
                Text(session.agent)
                if let host = session.host { HostChip(location: .host(host)).fixedSize() }
            }
            .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            .padding(.leading, 26)
            if !story.isEmpty {
                StoryLine(parts: story).padding(.leading, 26)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .calmRow(selected: isCursor)
        .padding(.horizontal, 10)
    }

    /// The outcome in its colour; never colour alone, the word is there.
    private var tone: Color {
        switch work.entry.outcome {
        case .merged: Theme.done
        case .promoted: Theme.busy
        case .cleanedUp: Theme.block
        case .abandoned, .closed: Theme.fg3
        }
    }

    private var story: [(Date, String)] {
        work.story.compactMap { item in
            HistoryFeed.storyWord(item, outcome: work.entry.outcome).map { (item.at, $0) }
        }
    }
}

/// `started 06:31 · PR #2810 07:36 · merged 08:39`: one line, cut at its end when it is long.
private struct StoryLine: View {
    let parts: [(Date, String)]

    var body: some View {
        parts.enumerated().reduce(Text("")) { text, element in
            let (index, part) = element
            let time = Text(part.0, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .foregroundColor(Theme.fg2)
            let word = Text(part.1 + " ").foregroundColor(tint(part.1))
            return text + (index > 0 ? Text("  ·  ").foregroundColor(Theme.fg4) : Text("")) + word + time
        }
        .font(Theme.mono(12))
        .lineLimit(1)
        .truncationMode(.tail)
    }

    private func tint(_ word: String) -> Color {
        if word == "merged" { return Theme.done }
        if word == "you answered" { return Theme.ask }
        return Theme.fg2
    }
}

/// A chat that ended: a quiet line in its day, as it has no repo or PR to tell.
private struct QuietWorkRow: View {
    let work: HistoryFeed.Work
    let isCursor: Bool

    var body: some View {
        let session = work.entry.session
        HStack(spacing: 10) {
            ChatGlyph().frame(width: 16)
            Text(work.entry.closedAt, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
            (Text("Chat ").foregroundColor(Theme.fg2) + Text(session.title).foregroundColor(Theme.fg)
                + Text(" · \(session.agent) · \(Durations.short(work.entry.duration))").foregroundColor(Theme.fg3))
                .font(Theme.ui(12.5))
                .lineLimit(1)
            Spacer(minLength: 8)
            OutcomeBadge(outcome: work.entry.outcome)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .calmRow(selected: isCursor)
        .padding(.horizontal, 10)
    }
}

/// An event of no session (a worktree made by hand, a PR merged outside a session): a quiet line in its day.
private struct QuietEventRow: View {
    let item: TimelineItem
    let isCursor: Bool

    var body: some View {
        HStack(spacing: 10) {
            TimelineRing(gone: item.gone).frame(width: 16)
            Text(item.at, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
            (Text(item.lead + " ").foregroundColor(Theme.fg2) + Text(item.name).foregroundColor(Theme.fg)
                + Text(item.detail.isEmpty ? "" : " · " + item.detail).foregroundColor(Theme.fg3))
                .font(Theme.ui(12.5))
                .strikethrough(item.gone, color: Theme.fg3)
                .lineLimit(1)
            Spacer(minLength: 8)
            TimelineBadge(text: item.badge)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .calmRow(selected: isCursor)
        .padding(.horizontal, 10)
    }
}

/// Where the rule of the unfolded events runs: the glyph column's center.
private let railX: CGFloat = 86

/// One event as its own line (every event unfolded): its time, a ring on the day's rule, what happened.
private struct EventRow: View {
    let item: TimelineItem
    let isCursor: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(item.at, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .font(Theme.mono(11.5))
                .foregroundStyle(Theme.fg3)
                .frame(width: railX - 32, alignment: .trailing)
                .padding(.top, 1)
            TimelineRing(gone: item.gone).frame(width: 14, height: 16)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.lead).foregroundStyle(Theme.fg)
                    Text(item.name)
                        .fontWeight(.semibold)
                        .strikethrough(item.gone, color: Theme.fg3)
                        .foregroundStyle(item.gone ? Theme.fg2 : Theme.fg)
                        .lineLimit(1)
                    if let host = item.host { HostChip(location: .host(host)).fixedSize() }
                }
                .font(Theme.ui(13))
                Text(item.saved.map { "\(item.detail) · \($0)" } ?? item.detail)
                    .font(Theme.ui(12))
                    .foregroundStyle(Theme.fg2)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if item.saved != nil { TimelineBadge(text: "work saved") }
                TimelineBadge(text: item.badge)
            }
            .padding(.top, 1)
        }
        .padding(.horizontal, 16)
        .padding(.leading, 9)
        .padding(.vertical, 9)
        .background(alignment: .leading) { Theme.line.frame(width: 1).padding(.leading, railX - 0.5) }
        .calmRow(selected: isCursor)
    }
}

/// A live thing is a solid ring; a worktree that no longer exists, a dashed one.
private struct TimelineRing: View {
    let gone: Bool

    var body: some View {
        Circle()
            .strokeBorder(gone ? Theme.fg3 : Theme.fg, style: StrokeStyle(lineWidth: 1.5, dash: gone ? [2, 2] : []))
            .background(Circle().fill(Theme.bg))
            .frame(width: 11, height: 11)
    }
}

/// What happened, in words: outcome is never colour alone.
private struct TimelineBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.mono(11))
            .foregroundStyle(Theme.fg2)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
            .fixedSize()
    }
}

/// Outcome glyphs reuse the state shapes: merged is done, closed a hollow square, abandoned a hollow circle, cleaned
/// up a dotted ring.
struct OutcomeGlyph: View {
    let outcome: Outcome

    var body: some View {
        switch outcome {
        case .merged: StateGlyph(state: .done)
        case .closed: StateGlyph(state: .exited)
        case .abandoned: StateGlyph(state: .idle)
        case .promoted:
            Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.done).frame(width: 12, height: 12)
        case .cleanedUp:
            Circle().strokeBorder(Theme.fg3, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])).frame(
                width: 12,
                height: 12
            )
        }
    }
}

/// A piece of work in full, as the right stack: its island (when it ended, its title, who and how long, its prompt),
/// the
/// island of what happened and the ledger's words, and the dock: Reopen, New from prompt, PR, Every event.
private struct HistoryDetail: View {
    @Environment(AppModel.self) private var model
    let entry: HistoryEntry
    let story: [TimelineItem]
    let facts: TimelineFacts

    var body: some View {
        let session = entry.session
        let actions = InsightsDock.history(
            isChat: session.isChat, hasPR: !session.trackedPRs.isEmpty, everyEvent: model.historyBrowser.everyEvent
        )
        InsightsStack(
            actions: actions,
            dock: {
                ActionsDock(
                    tab: InsightsDock.tab(id: session.shortID, word: entry.outcome.rawValue), actions: actions
                )
            },
            entry: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(Self.when(entry, now: Clock.now)).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                        Spacer()
                        if session.isChat {
                            ChatKindChip()
                        } else if let repo = session.repos.first {
                            RepoChip(repo: repo)
                        }
                    }
                    Text(session.title).font(Theme.ui(CalmType.pageTitle))
                        .fixedSize(horizontal: false, vertical: true)
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        CalmChip(text: session.agent)
                        if let pull = session.trackedPRs.last { CalmChip(text: "PR #\(pull.number)", tint: Theme.done) }
                        CalmChip(text: Durations.short(entry.duration))
                    }
                    Text(session.prompt.isEmpty ? "(no prompt)" : session.prompt)
                        .font(Theme.mono(12))
                        .lineLimit(3)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .well(radius: 6)
                }
            },
            clamped: { happened(session) }
        )
        .padding(.leading, Theme.gap)
    }

    /// `Merged 1 hour ago`.
    static func when(_ entry: HistoryEntry, now _: Date) -> String {
        let word = entry.outcome.rawValue
        return word.prefix(1).uppercased() + word.dropFirst() + " " + Clock.relative(entry.closedAt, named: true)
    }

    /// What happened, the ledger's summary and how to resume it.
    @ViewBuilder private func happened(_ session: Session) -> some View {
        StackTitle(
            title: "What happened",
            note: facts.agentTime.flatMap { $0 > 0 ? DashboardWords.hours($0) + " agent time" : nil }
        )
        VStack(alignment: .leading, spacing: 8) {
            if story.isEmpty {
                // No event log: the session's own lines.
                ForEach(Array(session.timeline.suffix(8).enumerated()), id: \.offset) { _, event in
                    storyRow(event.at, event.text, Theme.fg3)
                }
            } else {
                ForEach(story.suffix(9)) { item in
                    storyRow(item.at, HistoryFeed.storySentence(item, agent: session.agent), dot(item.event))
                }
            }
        }
        if let summary = model.ledger.entries[entry.id]?.summary, !summary.isEmpty {
            Theme.hairline.frame(height: 1)
            StackTitle(title: "From the ledger")
            Text(summary).foregroundColor(Theme.fg2)
                .font(Theme.ui(12.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        if let id = session.agentSessionID,
           let command = model.settings.agent(session.agent)?.resumeCommand(id: id)
        {
            Text(command.posix)
                .font(Theme.mono(12))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .well(radius: 6)
        }
    }

    private func storyRow(_ at: Date, _ text: String, _ dot: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(at, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                .frame(width: 42, alignment: .leading)
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(2)
        }
    }

    private func dot(_ event: EventKind) -> Color {
        switch event {
        case .sessionStarted, .sessionReopened: Theme.busy
        case .questionAnswered: Theme.ask
        case .pullMerged: Theme.done
        case .worktreeRemoved, .worktreeArchived, .sessionClosed: Theme.fg3
        default: Theme.fg2
        }
    }
}

/// An event of no session that ended: what it is, when, and the worktree's life when it is about one.
private struct EventDetail: View {
    @Environment(AppModel.self) private var model
    let item: TimelineItem
    let facts: TimelineFacts

    var body: some View {
        let actions = InsightsDock.event(everyEvent: model.historyBrowser.everyEvent)
        InsightsStack(
            actions: actions,
            dock: { ActionsDock(tab: InsightsDock.tab(id: nil, word: item.kind.title.lowercased()), actions: actions) },
            entry: {
                VStack(alignment: .leading, spacing: 10) {
                    Text([item.repository?.name, item.place, item.kind.title.lowercased()].compactMap(\.self)
                        .joined(separator: " · "))
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                    Text(item.name)
                        .font(Theme.ui(CalmType.pageTitle))
                        .strikethrough(item.gone, color: Theme.fg3)
                    Text(
                        "\(item.lead) \(item.at.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))"
                    )
                    .font(Theme.ui(12.5))
                    .foregroundStyle(Theme.fg2)
                }
            },
            clamped: {
                if let saved = item.saved {
                    Text(saved.prefix(1).uppercased() + saved.dropFirst() + " before removing it.")
                        .font(Theme.ui(12.5))
                        .foregroundStyle(Theme.fg)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .well(radius: 6)
                } else if item.gone {
                    Text("This worktree no longer exists.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                }
                if let lived = facts.lived {
                    HStack {
                        Text("Lived").foregroundStyle(Theme.fg3)
                        Spacer()
                        Text(lived.to.map { "\(day(lived.from)) → \(day($0))" } ?? "since \(day(lived.from))")
                            .foregroundStyle(Theme.fg)
                    }
                    .font(Theme.ui(12.5))
                }
            }
        )
        .padding(.leading, Theme.gap)
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }
}

enum Durations {
    /// `2h 10m`, `41m`.
    static func short(_ interval: TimeInterval) -> String {
        let minutes = max(Int(interval / 60), 0)
        return minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" : "\(minutes)m"
    }
}
