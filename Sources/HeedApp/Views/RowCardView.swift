import HeedCore
import SwiftUI

// The card a resting hover on a session row opens (board `tree-v3`): beside the rail, over the shell, level with the
// row, never over the list. HeedCore decides its content and when it shows (`RowCard`, `RowCardPolicy`).

/// Where the shown row is, so the card can sit level with it.
struct RowCardAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// A session row's hover hook: a resting pointer asks for its card, and the row whose card shows publishes where it is.
/// A modifier of its own, so a change of the shown card redraws this and not the row.
struct RowCardHover: ViewModifier {
    @Environment(AppModel.self) private var model
    let id: String

    func body(content: Content) -> some View {
        content
            .onHover { inside in model.rowCardHover(inside ? id : nil) }
            .anchorPreference(key: RowCardAnchorKey.self, value: .bounds) { model.rowCardShown == id ? $0 : nil }
    }
}

extension View {
    func rowCardHover(_ id: String) -> some View { modifier(RowCardHover(id: id)) }
}

/// The layer in the main window that draws the card.
struct RowCardLayer: View {
    @Environment(AppModel.self) private var model
    let anchor: Anchor<CGRect>?

    var body: some View {
        if let anchor, let card = model.rowCard() {
            GeometryReader { proxy in
                let rect = proxy[anchor]
                let low = rect.midY > proxy.size.height * 0.6
                let height = proxy.size.height
                // Level with the row: its top near the row's top, or its bottom near the row's bottom when low.
                VStack(spacing: 0) {
                    if low { Spacer(minLength: 0) }
                    RowCardView(card: card, along: rect.height / 2 + 6, fromFarEnd: low)
                        .padding(.top, low ? 0 : max(rect.minY - 6, 8))
                        .padding(.bottom, low ? max(height - rect.maxY - 6, 8) : 0)
                    if !low { Spacer(minLength: 0) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, rect.maxX + PopoverNotch.size / 2 + 8)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

struct RowCardView: View {
    @Environment(AppModel.self) private var model
    let card: RowCard
    /// The notch's distance from the card's top end, or its bottom end when `fromFarEnd`: level with the row.
    let along: CGFloat
    var fromFarEnd = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let ask = card.ask { askBox(ask) }
            VStack(alignment: .leading, spacing: 1) {
                if let doing = card.doing {
                    line("Doing") {
                        (Text(doing).foregroundColor(Theme.fg2)
                            + Text(card.doingAge.map { " · \($0)" } ?? "").foregroundColor(Theme.fg3))
                            .lineLimit(1)
                    }
                }
                if let summary = card.summary {
                    line("Summary") { Text(summary).foregroundStyle(Theme.fg).lineLimit(3) }
                }
                if !card.prompt.isEmpty {
                    line("Prompt") { prompt }
                }
                if let repo = card.repo {
                    line("Repos") {
                        HStack(spacing: 4) {
                            Text(repo).foregroundStyle(Theme.fg2)
                            if card.moreRepos > 0 { Text("+\(card.moreRepos)").foregroundStyle(Theme.fg3) }
                        }
                    }
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 6)
            if !card.pulls.isEmpty {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 3)
                ForEach(Array(card.pulls.enumerated()), id: \.element.id) { _, pip in pullRow(pip) }
            }
            footer
        }
        .padding(6)
        .frame(width: 400, alignment: .leading)
        .popoverBox(radius: 14, notch: .leading, along: along, fromFarEnd: fromFarEnd)
        .shotRegion(.railPopover)
        .axID("row-card")
    }

    private var header: some View {
        HStack(spacing: 10) {
            StateGlyph(state: card.state)
            Text(card.title).font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if let id = card.shortID { SessionIDChip(id: id) }
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
    }

    /// What the agent asks, in a violet-tinted box as on the board: information only, a click goes to the session.
    private func askBox(_ ask: RowCard.Ask) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ask.label).font(Theme.ui(12, weight: .semibold)).foregroundStyle(Theme.ask)
            switch ask.kind {
            case .permission:
                Text(ask.text).font(Theme.mono(12.5)).foregroundStyle(Theme.fg).lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.bg))
            case .question:
                Text(ask.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.ask.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.ask.opacity(0.35)))
        .padding(.horizontal, 4).padding(.bottom, 6)
    }

    private func line(_ name: String, @ViewBuilder _ value: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1).fixedSize().frame(
                width: 62,
                alignment: .leading
            )
            value().font(Theme.ui(12.5)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    /// The prompt wrapped, its links as chips (not clickable: the card is for looking, the pointer leaves it).
    private var prompt: some View {
        FlowLayout(spacing: 4, lineSpacing: 2) {
            ForEach(Array(card.prompt.enumerated()), id: \.offset) { _, token in
                switch token {
                case let .text(text):
                    ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
                        Text(word).foregroundStyle(Theme.fg2)
                    }
                default:
                    Text(token.plain).font(Theme.ui(11)).foregroundStyle(Theme.fg2)
                        .padding(.horizontal, 6).frame(height: 18)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.raised))
                }
            }
        }
        .frame(height: 3 * 19, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .clipped()
    }

    private func pullRow(_ pip: PullGlance.Pip) -> some View {
        HStack(spacing: 8) {
            PullStateGlyph(state: pip.state, size: 12).frame(width: 16)
            Text(verbatim: "#\(pip.ref.number)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).fixedSize()
            Text(pip.title).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            ChecksBar(checks: pip.checks)
            if pip.comments > 0 { CommentCount(number: pip.comments, amber: pip.changesRequested, size: 11.5) }
            if pip.working {
                Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Theme.busy).frame(width: 24)
            }
        }
        .padding(.horizontal, 8).frame(height: 34)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            ForEach(Array(RowCard.keys.dropLast().enumerated()), id: \.offset) { _, entry in
                key(entry.command, entry.word)
            }
            Spacer(minLength: 0)
            if let last = RowCard.keys.last { key(last.command, last.word) }
        }
        .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
    }

    private func key(_ command: String, _ word: String) -> some View {
        HStack(spacing: 5) {
            KeyCap(text: model.keyText(for: command, in: "sessions"), always: true)
            Text(word)
        }
    }
}
