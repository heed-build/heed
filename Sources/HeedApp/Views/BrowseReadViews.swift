import HeedCore
import SwiftUI

// heed's read of an item in Browse: the columns of a row, the card in the reader, and the verbs an agent can be
// sent with. A read is local to this Mac and never written to GitHub.

extension BrowseVerb {
    /// Fix red, Implement blue, Chat purple, Review green.
    var tint: Color {
        switch self {
        case .fix: Theme.err
        case .implement: Theme.busy
        case .chat: Theme.ask
        case .review: Theme.done
        }
    }

    var symbol: String {
        switch self {
        case .fix: "ladybug"
        case .implement: "sparkle"
        case .chat: "bubble.left"
        case .review: "arrow.triangle.pull"
        }
    }
}

extension BrowseClass {
    var symbol: String {
        switch self {
        case .bug: "ladybug"
        case .feature: "sparkle"
        case .docs: "tag"
        case .question: "questionmark.bubble"
        case .chore: "flag"
        }
    }

    var tint: Color {
        switch self {
        case .bug: Theme.err
        case .feature: Theme.busy
        case .docs: Theme.done
        case .question: Theme.ask
        case .chore: Theme.fg2
        }
    }
}

extension BrowseRead {
    /// Green from 70, amber from 40, gray under it.
    var readyTint: Color { agentReady >= BrowseRead.readyLine ? Theme.done : agentReady >= 40 ? Theme.block : Theme.fg3
    }
}

/// Three ascending bars, as many lit as the size says.
struct ReadPips: View {
    let size: BrowseSize
    var dimmed = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0 ..< 3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < size.pips ? Theme.fg : Theme.fg3.opacity(0.35))
                    .frame(width: 4, height: CGFloat(4 + index * 3))
            }
        }
        .frame(height: 10, alignment: .bottom)
        .opacity(dimmed ? 0.5 : 1)
        .help("\(size.title)")
    }
}

/// A ring filled to the readiness, with the number beside it when asked.
struct ReadyRing: View {
    let read: BrowseRead
    var number = true
    var dimmed = false

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle().stroke(Theme.fg3.opacity(0.3), lineWidth: 2.5)
                Circle().trim(from: 0, to: CGFloat(read.agentReady) / 100)
                    .stroke(read.readyTint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
            if number {
                Text(verbatim: "\(read.agentReady)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
            }
        }
        .opacity(dimmed ? 0.5 : 1)
        .help("\(read.agentReady)% agent-ready")
    }
}

/// The hatch an unread row shows in place of a read.
private struct Hatch: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 4
            }
            context.stroke(path, with: .color(Theme.fg3.opacity(0.45)), lineWidth: 1)
        }
        .frame(width: 44, height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }
}

/// A row's right-hand columns: class glyph, size pips and the readiness ring; hatched, with "unread", when heed
/// has not read the item. Dimmed when the read is stale.
struct BrowseReadColumns: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        let state = model.browseReadState(item)
        HStack(spacing: 10) {
            if let read = state.read {
                let stale = if case .stale = state { true } else { false }
                Image(systemName: read.kind.symbol).font(.system(size: 12.5)).foregroundStyle(read.kind.tint)
                    .frame(width: 18).opacity(stale ? 0.5 : 1).help(read.kind.title)
                ReadPips(size: read.size, dimmed: stale)
                if item.kind == .issue {
                    ReadyRing(read: read, dimmed: stale).frame(width: 46, alignment: .leading)
                } else {
                    Color.clear.frame(width: 46, height: 1)
                }
            } else {
                switch state {
                case let .reading(run):
                    ProgressView().controlSize(.mini).help(run.queued ? "queued to be read" : "reading")
                    Text(run.queued ? "queued" : "reading").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                default:
                    Hatch()
                    Text("unread").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                }
            }
        }
        .frame(width: 128, alignment: .trailing)
    }
}

/// The verb heed suggests, in the row's second line, in its colour.
struct BrowseVerbHint: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        if let run = model.browse.runs.current(for: item.id) {
            // A run is live on it: its verb, with a dot that pulses while it works.
            HStack(spacing: 5) {
                if run.phase.holdsSlot { PulseDot(color: run.effectiveVerb.tint) } else {
                    Image(systemName: run.effectiveVerb.symbol).font(.system(size: 10.5))
                }
                Text(run.phase == .needsClone ? run.verb.title : "\(run.verb.title) · \(run.phase.text)")
                    .font(Theme.ui(12, weight: .semibold))
            }
            .foregroundStyle(run.effectiveVerb.tint).fixedSize()
        } else if let advice = model.browseVerbs(item).recommended {
            let stale = if case .stale = model.browseReadState(item) { true } else { false }
            HStack(spacing: 4) {
                Image(systemName: advice.verb.symbol).font(.system(size: 10.5))
                Text(advice.verb.title).font(Theme.ui(12, weight: .semibold))
            }
            .foregroundStyle(advice.verb.tint)
            .opacity(stale ? 0.55 : 1)
            .fixedSize()
            .help(advice.reason)
        }
    }
}

// MARK: The reader's card

/// "heed's read" in the reader: class, size, readiness, the TL;DR, possible duplicates, and always its state (queued,
/// reading, up to date, stale, failed, off), as the catch-up card has.
struct BrowseReadCard: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        let state = model.browseReadState(item)
        let read = state.read
        let stale = if case .stale = state { true } else { false }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkle").font(.system(size: 11))
                    Text("HEED'S READ").font(Theme.mono(11, weight: .bold)).tracking(0.8)
                }
                .foregroundStyle(Theme.busy)
                Spacer(minLength: 12)
            }
            .help("Local to heed on this Mac. Never written to GitHub.")
            if let read {
                facts(read, stale: stale)
                Text(verbatim: read.tldr).prose(13.5).foregroundStyle(stale ? Theme.fg2 : Theme.fg)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                ForEach(read.duplicates, id: \.self) { id in duplicate(id) }
            }
            status(state)
        }
        // Flat: content in an island has no box of its own, only a hairline under it and the spacing.
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .shotRegion(.browseRead)
    }

    private func facts(_ read: BrowseRead, stale: Bool) -> some View {
        HStack(spacing: 18) {
            HStack(spacing: 6) {
                Image(systemName: read.kind.symbol).foregroundStyle(read.kind.tint)
                Text(read.kind.title).font(Theme.ui(14, weight: .semibold))
            }
            HStack(spacing: 6) {
                ReadPips(size: read.size)
                Text(read.size.title).font(Theme.ui(14, weight: .semibold))
            }
            if item.kind == .issue {
                HStack(spacing: 6) {
                    ReadyRing(read: read, number: false)
                    Text("\(read.agentReady)%").font(Theme.ui(14, weight: .semibold))
                    Text("agent-ready").font(Theme.ui(13.5)).foregroundStyle(Theme.fg2)
                }
            } else if let checks = item.checks {
                HStack(spacing: 6) {
                    Image(systemName: checks == .passing ? "checkmark" : checks == .failing ? "xmark" : "clock")
                        .foregroundStyle(checks == .passing ? Theme.done : checks == .failing ? Theme.err : Theme.block)
                    Text("CI \(checks == .passing ? "green" : checks == .failing ? "failing" : "running")")
                        .font(Theme.ui(14, weight: .semibold))
                }
            }
        }
        .opacity(stale ? 0.55 : 1)
    }

    /// "Possibly the same as #2701 (closed, anchors on rename)": from titles, found on this Mac, not by the model.
    @ViewBuilder private func duplicate(_ id: String) -> some View {
        if let other = model.browse.items.first(where: { $0.id == id }) {
            HStack(spacing: 8) {
                Image(systemName: "square.on.square").font(.system(size: 11)).foregroundStyle(Theme.block)
                Text("Possibly the same as").font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                Text(verbatim: "#\(other.number)").font(Theme.ui(13)).foregroundStyle(Theme.busy)
                Text(verbatim: "(\(other.state.rawValue), \(other.title.display.lowercased()))")
                    .font(Theme.ui(13)).foregroundStyle(Theme.fg2).lineLimit(1)
            }
        }
    }

    private func status(_ state: BrowseReadState) -> some View {
        HStack(spacing: 8) {
            Text(state.chip).font(Theme.ui(11.5)).foregroundStyle(tint(state))
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(tint(state).opacity(0.14))).fixedSize()
            Text(state.line(item: item, now: Clock.now)).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(2)
            switch state {
            case .upToDate, .stale:
                action("↻ read again")
            case .failed:
                action("↻ again")
                action(":log", invocation: CommandInvocation(name: "view.log"), key: false)
            case .unread:
                action("Read it")
            case let .off(reason):
                let words = reason.command.split(separator: " ").map(String.init)
                action(
                    "Turn on", invocation: CommandInvocation(name: words[0], arguments: Array(words.dropFirst())),
                    key: false
                )
            case .reading:
                EmptyView()
            }
            Spacer(minLength: 0)
        }
    }

    private func action(
        _ label: String, invocation: CommandInvocation = CommandInvocation(name: "browse.read"), key: Bool = true
    ) -> some View {
        HStack(spacing: 5) {
            Text(label).font(Theme.ui(12)).foregroundStyle(Theme.fg)
            if key {
                Text(model.keyText(for: "browse.read", in: "browse")).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
            }
        }
        .fixedSize()
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.keyCapBorder))
        .clickRuns(invocation)
    }

    private func tint(_ state: BrowseReadState) -> Color {
        switch state {
        case .reading: Theme.busy
        case .upToDate: Theme.done
        case .stale: Theme.block
        case .failed: Theme.err
        case .unread, .off: Theme.fg3
        }
    }
}

// MARK: The dock

/// The foot of the reader: the item's actions as the shared `ActionsDock` (boards review3, sections 4 and 5), with the
/// tab carrying `#4937 · open`. An issue has Chat, Fix, Implement and Review and the line to say it in your own words;
/// an open pull request has Get it green, Get it merged, Review and Chat. All are the same weight, with no default.
struct BrowseItemDock: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        let verbs = model.browseVerbs(item)
        let telling = model.browse.runs.input.flatMap { $0.run == "tell:" + item.id ? $0 : nil }
        let pull = Self.isOpenPull(item, verbs)
        ActionsDock(
            tab: BrowseDock.tab(number: item.number, state: item.state.rawValue, detail: verbs.headline),
            actions: Self.actions(item, verbs),
            input: pull ? nil : DockInput(
                placeholder: "or tell it what to do…", command: "browse.tell", typing: telling?.box
            ),
            under: { _ in
                if let footer = Self.footer(item, verbs, cloned: model.browseIsCloned(item.repo)) {
                    Text(footer).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        )
        .shotRegion(.browseWork)
    }

    private static func isOpenPull(_ item: BrowseItem, _ verbs: BrowseVerbs) -> Bool {
        item.kind == .pull && item.state == .open && verbs.merge != nil
    }

    private static func actions(_ item: BrowseItem, _ verbs: BrowseVerbs) -> [DockAction] {
        isOpenPull(item, verbs) ? BrowseDock.pullActions(verbs) : BrowseDock.issueActions(verbs)
    }

    /// Only what blocks: a clone comes first.
    private static func footer(_ item: BrowseItem, _ verbs: BrowseVerbs, cloned: Bool) -> String? {
        guard !isOpenPull(item, verbs), item.kind == .issue, !cloned else { return nil }
        return "\(item.repo.slug) is not on this Mac: a clone comes first."
    }

    /// The height the dock takes, for a layout that must reserve it (an offscreen render).
    @MainActor static func height(of item: BrowseItem, model: AppModel) -> CGFloat {
        let verbs = model.browseVerbs(item)
        let footer = footer(item, verbs, cloned: model.browseIsCloned(item.repo))
        let body = ActionsDockLayout.height(
            plan: ActionsDockLayout.plan(actions(item, verbs)), input: !isOpenPull(item, verbs),
            extra: footer == nil ? 0 : 32
        )
        return CGFloat(body + ActionsDockLayout.tabHeight - 1)
    }
}

// MARK: Checks

/// A pull request's checks in the reader: one quiet line for what passed, then only what failed or still runs, and a
/// helper at work on it as one line with the working glyph (not a box).
struct BrowseChecksSection: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem
    @State private var showPassed = false

    var body: some View {
        let ref = PullRef(repo: item.repo, number: item.number)
        let detail = model.pullDetails[ref.description]
        let summary = detail?.checks ?? model.github.pull(ref)?.checks
        let checks = summary.map(BrowseChecks.init)
        let helper = model.helpers.live(on: ref)
        if (checks?.isEmpty == false) || helper != nil {
            VStack(alignment: .leading, spacing: 10) {
                if let checks, !checks.isEmpty {
                    HStack {
                        Text("Checks").font(Theme.ui(14, weight: .semibold))
                        Spacer(minLength: 8)
                        if let count = checks.notPassing {
                            Text(count).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                    }
                    if let passed = checks.passedLine { passedLine(passed, names: detail?.passedChecks ?? []) }
                    ForEach(checks.rows) { row in
                        HStack(spacing: 8) {
                            if row.kind == .failed {
                                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Theme.err)
                                    .frame(width: 14)
                            } else {
                                DockWorkingGlyph(size: 11).frame(width: 14)
                            }
                            Text(row.name).font(Theme.ui(13))
                                .foregroundStyle(row.kind == .failed ? Theme.err : Theme.busy)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(row.word).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                    }
                }
                if let helper {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        HStack(spacing: 8) {
                            DockWorkingGlyph(size: 11).frame(width: 14)
                            Text(BrowseChecks.helperLine(
                                kind: helper.kind, seconds: (ShotMode.active ? Clock.now : context.date)
                                    .timeIntervalSince(helper.startedAt)
                            ))
                            .font(Theme.ui(12.5)).foregroundStyle(Theme.busy).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    .help("A helper is on this pull request")
                    .axID("browse-helper-line")
                }
            }
            .padding(.top, 14)
            .overlay(alignment: .top) { Theme.hairline2.frame(height: 1) }
            .shotRegion(.browseChecks)
        }
    }

    private func passedLine(_ text: String, names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.done)
                    .frame(width: 14)
                Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                Spacer(minLength: 8)
                if !names.isEmpty {
                    Image(systemName: showPassed ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                }
            }
            .contentShape(Rectangle())
            .tap { if !names.isEmpty { showPassed.toggle() } }
            if showPassed {
                ForEach(names, id: \.self) { name in
                    Text(name).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).padding(.leading, 22).lineLimit(1)
                }
            }
        }
    }
}
