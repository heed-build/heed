import AppKit
import HeedCore
import SwiftUI

// A session row's second line and its two popovers (boards row-pr-states, row-pr-popovers, repos-pop-states and
// prompt-cases): the open PRs as pips or counts with no words, the other repos as a pill of overlapping tiles, and what
// each opens. HeedCore decides the states, the order and the chips (`PullGlance`, `RepoGlance`, `PromptExcerpt`).

private extension PullGlance.State {
    var symbol: String {
        switch self {
        case .failing: "xmark.circle"
        case .running: "record.circle"
        case .ready: "arrow.triangle.merge"
        case .waiting: "checkmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .failing: Theme.err
        case .running: Theme.busy
        case .ready: Theme.done
        case .waiting: Theme.fg3
        }
    }
}

private extension PullGlance.Kind {
    var symbol: String {
        switch self {
        case .running: "record.circle"
        case .failing: "xmark.circle"
        case .comments: "bubble.left"
        case .ready: "arrow.triangle.merge"
        }
    }

    var tint: Color {
        switch self {
        case .running: Theme.busy
        case .failing: Theme.err
        case .comments: Theme.fg3
        case .ready: Theme.done
        }
    }
}

/// A PR's state glyph, with a small bolt when heed is working on it.
struct PullStateGlyph: View {
    let state: PullGlance.State
    var working = false
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: state.symbol).font(.system(size: size)).foregroundStyle(state.tint)
            .overlay(alignment: .topTrailing) {
                if working {
                    Image(systemName: "bolt.fill").font(.system(size: size * 0.6)).foregroundStyle(Theme.busy)
                        .offset(x: size * 0.5, y: -size * 0.3)
                }
            }
            .padding(.trailing, working ? size * 0.4 : 0)
    }
}

/// `💬 3`: the open threads, amber when changes were requested.
struct CommentCount: View {
    let number: Int
    var amber = false
    var size: CGFloat = 10.5

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "bubble.left").font(.system(size: size - 1))
            Text("\(number)").font(Theme.mono(size))
        }
        .foregroundStyle(amber ? Theme.block : Theme.fg3)
    }
}

// MARK: The row

/// The row's PRs at a glance: a pip each for up to three, counts by state from four. A click opens the popover.
struct PullStrip: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let strip: PullGlance.Strip
    /// Dense rows: the glyphs alone, no comment counts.
    var bare = false

    var body: some View {
        HStack(spacing: bare ? 5 : 7) {
            switch strip {
            case .empty: EmptyView()
            case let .pips(pips):
                ForEach(pips) { pip in
                    HStack(spacing: 3) {
                        PullStateGlyph(state: pip.state, working: pip.working, size: 11)
                        if pip.comments > 0, !bare { CommentCount(number: pip.comments, amber: pip.changesRequested) }
                    }
                }
            case let .counts(counts):
                ForEach(counts.filter { !bare || $0.kind != .comments }) { count in
                    if count.kind == .comments {
                        CommentCount(number: count.number, amber: count.amber)
                    } else {
                        HStack(spacing: 3) {
                            Image(systemName: count.kind.symbol).font(.system(size: 11))
                                .foregroundStyle(count.kind.tint)
                            Text("\(count.number)").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                        }
                    }
                }
            }
        }
        .fixedSize()
        .padding(.horizontal, 3).padding(.vertical, 1)
        .tap(radius: 5) { model.openGlance(session, pulls: true) }
        .help(PullGlance.hover(strip))
        .anchorPreference(key: RailAnchorKey.self, value: .bounds) { model.railPopover == .glancePulls(session.id)
            ? ["glance": $0] : [:]
        }
        .axID("row-prs-\(session.id)")
    }
}

/// The other repos as a pill of overlapping tiles and their count; hover names them, a click opens the popover.
struct RepoPill: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let extra = Array(session.involvedRepos.dropFirst())
        let shown = Array(extra.prefix(RepoGlance.tiles))
        HStack(spacing: 5) {
            HStack(spacing: -4) {
                ForEach(Array(shown.enumerated()), id: \.element) { index, repo in
                    OrgTile(org: repo.org, color: repo.color, size: 14)
                        .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(Theme.bg2, lineWidth: 1.5))
                        .zIndex(Double(shown.count - index))
                }
            }
            Text("+\(extra.count)").font(Theme.mono(10.5)).foregroundStyle(Theme.fg2)
        }
        .fixedSize()
        .padding(.leading, 3).padding(.trailing, 6).padding(.vertical, 2)
        .background(Capsule().fill(Theme.onFill(0.07)))
        .tap(radius: 9) { model.openGlance(session, pulls: false) }
        .help(RepoGlance.names(extra))
        .anchorPreference(key: RailAnchorKey.self, value: .bounds) { model.railPopover == .glanceRepos(session.id)
            ? ["glance": $0] : [:]
        }
        .axID("row-repos-\(session.id)")
    }
}

// MARK: The popovers

private extension View {
    func glanceSurface(width: CGFloat, notch: Edge?) -> some View {
        padding(10)
            .frame(width: width, alignment: .leading)
            .popoverBox(radius: 12, notch: notch, along: 26)
            .shotRegion(.railPopover)
    }
}

/// A state chip with its number; the shown one is lifted.
private struct GlanceChipView: View {
    let title: String
    var symbol: String?
    var tint: Color = Theme.fg2
    let number: Int
    let selected: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(tint) }
            if !title.isEmpty { Text(title).font(Theme.ui(12, weight: selected ? .semibold : .regular)) }
            Text("\(number)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
        .foregroundStyle(selected ? Theme.fg : Theme.fg2)
        .padding(.horizontal, 9).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Theme.selected : Theme.raised
                .opacity(0.6)))
        .tap(radius: 7, action)
    }
}

/// How many rows show before the list scrolls under a fade.
private let glanceRows = 7

/// The PR popover: a row each, and for many, chips that filter, most urgent first, a fade and Open all in Browse.
struct GlancePullsPopover: View {
    @Environment(AppModel.self) private var model
    let session: Session
    /// Where it points at its strip or pill: its top edge when it sits below, its bottom edge above.
    var notch: Edge?

    var body: some View {
        let all = model.glancePips(of: session)
        let rows = model.glancePullRows(of: session)
        let many = PullGlance.strip(all).isCounts
        VStack(alignment: .leading, spacing: 8) {
            if many {
                HStack(spacing: 6) {
                    ForEach(PullGlance.chips(all)) { chip in
                        GlanceChipView(
                            title: chip.filter == .all ? "All" : "", symbol: Self.symbol(chip.filter),
                            tint: Self.tint(chip.filter), number: chip.number,
                            selected: chip.filter == model.glance.pullChip
                        ) {
                            model.glance.pullChip = chip.filter
                            model.glance.cursor = 0
                        }
                    }
                }
            }
            VStack(spacing: 2) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, pip in
                    row(pip, selected: index == model.glance.cursor)
                }
            }
            .frame(height: CGFloat(min(rows.count, glanceRows)) * 36 - 2, alignment: .top)
            .clipped()
            .mask(alignment: .top) {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.85),
                        .init(color: rows.count > glanceRows ? .clear : .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            if many {
                HStack {
                    Text(rows.count > glanceRows ? "\(rows.count - glanceRows) more" : "")
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    Spacer()
                    Text("Open all in Browse").font(Theme.ui(12)).foregroundStyle(Theme.busy)
                        .tap { model.showInBrowse(all.first?.ref.repo) }
                }
                .padding(.horizontal, 4)
            }
        }
        .glanceSurface(width: many ? 440 : 400, notch: notch)
        .axID("row-prs-popover")
    }

    private static func symbol(_ filter: PullGlance.Filter) -> String? {
        if case let .kind(kind) = filter { kind.symbol } else { nil }
    }

    private static func tint(_ filter: PullGlance.Filter) -> Color {
        if case let .kind(kind) = filter { kind.tint } else { Theme.fg2 }
    }

    private func row(_ pip: PullGlance.Pip, selected: Bool) -> some View {
        HStack(spacing: 8) {
            PullStateGlyph(state: pip.state, size: 12).frame(width: 16)
            Text(verbatim: "#\(pip.ref.number)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).fixedSize()
            Text(pip.title).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            ChecksBar(checks: pip.checks)
            if pip.comments > 0 {
                CommentCount(number: pip.comments, amber: pip.changesRequested, size: 11.5)
            }
            if selected, let symbol = model.glanceActionGlyph(on: pip.ref) {
                Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(Theme.busy)
                    .frame(width: 24, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.busy.opacity(0.14)))
                    .tap(radius: 6) {
                        if let command = model.glanceAction(on: pip.ref) { model.perform(command) }
                    }
                    .help("Run what its card's button runs")
            } else if pip.working {
                Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Theme.busy).frame(width: 24)
            }
        }
        .padding(.horizontal, 8).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.raised : .clear))
        .tap(radius: 8, hover: false) {
            model.glance.cursor = model.glancePullRows(of: session).firstIndex { $0.id == pip.id } ?? 0
            model.perform(CommandInvocation(name: "glance.open"))
        }
        .help(pip.hover)
    }
}

/// A short bar for a PR's checks: a dash each, green, red and blue.
struct ChecksBar: View {
    let checks: CheckSummary

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(PullGlance.bar(checks).enumerated()), id: \.offset) { _, segment in
                Capsule().fill(Self.color(segment)).frame(width: 9, height: 3)
            }
        }
        .padding(.horizontal, 4)
    }

    private static func color(_ segment: PullGlance.Segment) -> Color {
        switch segment {
        case .passed: Theme.done
        case .failed: Theme.err
        case .pending: Theme.busy
        }
    }
}

private extension PullGlance.Strip {
    var isCounts: Bool { if case .counts = self { true } else { false } }
}

/// The repos popover: the prompt the session was given on one line, then a row per extra repo and its state; a filter
/// with state chips from eight, a fade and Open all in Browse.
struct GlanceReposPopover: View {
    @Environment(AppModel.self) private var model
    let session: Session
    /// Where it points at its strip or pill: its top edge when it sits below, its bottom edge above.
    var notch: Edge?

    var body: some View {
        let all = model.glanceRepoRows(of: session)
        let rows = model.glanceShownRepos(of: session)
        let large = RepoGlance.size(of: all.count) == .large
        VStack(alignment: .leading, spacing: 8) {
            if !session.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                PromptQuote(prompt: session.prompt)
                    .padding(.horizontal, 6).padding(.top, 2)
                Divider().overlay(Theme.hairline)
            }
            if large {
                HStack(spacing: 6) {
                    filterField
                    ForEach(RepoGlance.Filter.allCases, id: \.self) { filter in
                        GlanceChipView(
                            title: filter.title, number: RepoGlance.count(filter, in: all),
                            selected: filter == model.glance.repoChip
                        ) {
                            model.glance.repoChip = filter
                            model.glance.cursor = 0
                        }
                    }
                }
            }
            VStack(spacing: 2) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    self.row(row, selected: index == model.glance.cursor)
                }
            }
            .frame(height: CGFloat(min(rows.count, glanceRows)) * 36 - 2, alignment: .top)
            .clipped()
            .mask(alignment: .top) {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.85),
                        .init(color: rows.count > glanceRows ? .clear : .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            if large {
                HStack {
                    Text(rows.count > glanceRows ? "\(rows.count - glanceRows) more" : "")
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    Spacer()
                    Text("Open all in Browse").font(Theme.ui(12)).foregroundStyle(Theme.busy)
                        .tap { model.showInBrowse(nil) }
                }
                .padding(.horizontal, 4)
            }
        }
        .glanceSurface(width: 430, notch: notch)
        .axID("row-repos-popover")
    }

    private var filterField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(Theme.fg3)
            Text(model.glance.filter.text.isEmpty ? "\(model.glanceRepoRows(of: session).count)" : model.glance.filter
                .text)
                .font(Theme.ui(12)).foregroundStyle(model.glance.filter.text.isEmpty ? Theme.fg3 : Theme.fg)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .strokeBorder(model.glance.typing ? Theme.busy : .clear))
        .tap(radius: 7) { model.glance.typing = true }
        .frame(maxWidth: .infinity)
    }

    private func row(_ row: RepoGlance.Row, selected: Bool) -> some View {
        HStack(spacing: 8) {
            OrgTile(org: row.repo.org, color: row.repo.color, size: 16)
            Text(row.repo.name).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            switch row.status {
            case let .pull(_, state, _):
                PullStateGlyph(state: state, size: 11)
                Text(row.word).font(Theme.ui(12)).foregroundStyle(state.tint)
            case .dirty:
                Circle().fill(Theme.block).frame(width: 6, height: 6)
                Text(row.word).font(Theme.ui(12)).foregroundStyle(Theme.block)
            case .ahead:
                Text(row.word).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            case .clean:
                Text(row.word).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.horizontal, 8).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.raised : .clear))
        .tap(radius: 8, hover: false) {
            model.glance.cursor = model.glanceShownRepos(of: session).firstIndex { $0.id == row.id } ?? 0
            model.perform(CommandInvocation(name: "glance.open"))
        }
        .help(row.repo.slug)
    }
}

// MARK: A quoted prompt

/// A prompt on one line, its links as chips: `#88 docs-toolkit` for a GitHub issue or PR (with the title when it is all
/// there is and heed knows it), host and path end for another site, `+N` for the links past two. A chip opens its
/// page; hover shows the address without its query.
struct PromptQuote: View {
    @Environment(AppModel.self) private var model
    let prompt: String

    var body: some View {
        let tokens = PromptExcerpt.tokens(prompt)
        HStack(spacing: 6) {
            Text("\u{201C}").font(Theme.ui(14)).foregroundStyle(Theme.fg3).fixedSize()
            ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                piece(token, alone: tokens.count == 1)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }

    @ViewBuilder private func piece(_ token: PromptExcerpt.Token, alone: Bool) -> some View {
        switch token {
        case let .text(text):
            Text(text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1).truncationMode(.tail)
        case let .issue(ref, url):
            chip(
                symbol: "smallcircle.filled.circle",
                tint: Theme.done,
                lead: "#\(ref.number)",
                tail: ref.repo.name,
                url: url
            )
            if alone, let title = model.glanceTitle(for: token) {
                Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
            }
        case let .pull(ref, url):
            chip(symbol: "arrow.triangle.pull", tint: Theme.busy, lead: "#\(ref.number)", tail: ref.repo.name, url: url)
            if alone, let title = model.glanceTitle(for: token) {
                Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
            }
        case let .link(host, tail, url):
            chip(symbol: "link", tint: Theme.fg3, lead: host, tail: tail, url: url)
        case let .more(count):
            chip(symbol: "link", tint: Theme.fg3, lead: "+\(count)", tail: nil, url: nil)
        }
    }

    @ViewBuilder
    private func chip(symbol: String, tint: Color, lead: String, tail: String?, url: String?) -> some View {
        let body = HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(tint)
            Text(lead).font(Theme.ui(12)).foregroundStyle(Theme.fg)
            if let tail { Text(tail).font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
        }
        .lineLimit(1)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.raised))
        .fixedSize()
        if let url {
            body.tap(radius: 5) { model.openLink(url) }.help(url)
        } else {
            body
        }
    }
}
