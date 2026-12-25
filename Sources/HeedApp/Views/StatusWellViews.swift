import HeedCore
import SwiftUI

// The status bar's right column: the diff well and the right rail's summary.

extension NoticeStyle {
    /// A message's dot: grey for info, amber for a warning, red for an error.
    static func dot(_ severity: NoticeSeverity) -> Color {
        switch severity {
        case .info: Theme.fg3
        case .warn: Theme.block
        case .error: Theme.err
        }
    }
}

/// The diff in its sunken well: a git-diff glyph, the proportion bar, `+12.4k −980`, a file glyph and its count; no
/// words. With nothing changed the well and its colours go and only the glyph stays. A click opens the diff (`gd`).
struct StatusDiffWell: View {
    @Environment(AppModel.self) private var model
    let diff: StatusElements.Diff
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        let well = DiffWell(diff)
        Group {
            if well.isZero {
                Image(systemName: "plus.forwardslash.minus").font(.system(size: 11)).foregroundStyle(Theme.fg4)
                    .frame(height: 24)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "plus.forwardslash.minus").font(.system(size: 11)).foregroundStyle(Theme.fg2)
                    if !dropped.contains(.diffBar) { bar(well) }
                    HStack(spacing: 6) {
                        Text(well.addedText).foregroundStyle(Theme.done)
                        Text(well.removedText).foregroundStyle(Theme.err)
                    }
                    .font(Theme.ui(12, weight: .medium).monospacedDigit())
                    if !dropped.contains(.diffFiles) {
                        HStack(spacing: 3) {
                            Image(systemName: "doc").font(.system(size: 10))
                            Text(well.filesText).font(Theme.ui(11.5).monospacedDigit())
                        }
                        .foregroundStyle(Theme.fg2)
                    }
                }
                .padding(.horizontal, 9).frame(height: 24)
                .background { Sunken(radius: 7) }
            }
        }
        .fixedSize()
        .clickRuns(CommandInvocation(name: "overlay.diff"))
        .help("\(well.spoken) (\(model.keyText(for: "overlay.diff")))")
        .accessibilityLabel(well.spoken)
        .axID("status-diff")
    }

    private func bar(_ well: DiffWell) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                Capsule().fill(Theme.done).frame(width: max(2, geometry.size.width * well.addedShare - 0.5))
                Capsule().fill(Theme.err)
            }
        }
        .frame(width: 44, height: 4)
    }
}

/// The right rail's summary in its sunken well, where the bar keeps one: a PR glyph with its check state, the review,
/// the
/// ports and the loose ends, each with its number, no words. Beside a strip it is the PR and the loose ends alone;
/// where no
/// form of the rail is on screen it is all of them. A click opens what the strip's glyph would: the flyout, or with no
/// strip
/// the popout and the lists the keys open.
struct StatusRailWell: View {
    @Environment(AppModel.self) private var model
    let summary: RailBarSummary
    let form: RailForm
    let dropped: Set<StatusBarLadder.Step>

    var body: some View {
        let facts = summary.facts
        HStack(spacing: 10) {
            ForEach(summary.items, id: \.self) { item in
                if !(item == .review && dropped.contains(.railReview)),
                   !(item == .ports && dropped.contains(.railPorts))
                {
                    glyph(item, facts: facts)
                }
            }
        }
        .padding(.horizontal, 8).frame(height: 24)
        .background { Sunken(radius: 7) }
        .fixedSize()
        .axID("status-rail-summary")
    }

    @ViewBuilder private func glyph(_ item: RailBarSummary.Item, facts: RailFacts) -> some View {
        let words = Self.words(item, facts: facts)
        HStack(spacing: 4) {
            switch item {
            case .pull:
                Image(systemName: "arrow.triangle.pull").font(.system(size: 11)).foregroundStyle(Theme.fg2)
                    .overlay(alignment: .topTrailing) {
                        if let tone = facts.pull?.dot {
                            Circle().fill(InspectorStrip.dotColour(tone)).frame(width: 6, height: 6).offset(x: 3, y: -2)
                        }
                    }
                    .padding(.trailing, 4)
                if facts.pullCount > 1 {
                    Text("\(facts.pullCount)").font(Theme.ui(12).monospacedDigit()).foregroundStyle(Theme.fg2)
                }
            case .review:
                Image(systemName: "text.bubble").font(.system(size: 11)).foregroundStyle(Theme.block)
            case .ports:
                Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 11)).foregroundStyle(Theme.fg2)
                Text("\(facts.ports)").font(Theme.ui(12).monospacedDigit()).foregroundStyle(Theme.fg2)
            case .looseEnds:
                Image(systemName: "flag").font(.system(size: 11)).foregroundStyle(Theme.block)
                Text("\(facts.looseEnds)").font(Theme.ui(12).monospacedDigit()).foregroundStyle(Theme.block)
            }
        }
        .contentShape(Rectangle())
        .clickRuns(invocation(item))
        .help(words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }

    private func invocation(_ item: RailBarSummary.Item) -> CommandInvocation {
        if form == .strip {
            let kind: RailStripItem.Kind = item == .ports ? .ports : item == .looseEnds ? .looseEnds : .pulls
            return CommandInvocation(name: "rail.flyout", arguments: [kind.rawValue])
        }
        switch item {
        case .pull, .review: return CommandInvocation(name: "rail.pulls")
        case .ports: return CommandInvocation(name: "rail.ports")
        case .looseEnds: return CommandInvocation(name: "helpers.loose")
        }
    }

    static func words(_ item: RailBarSummary.Item, facts: RailFacts) -> String {
        switch item {
        case .pull: facts.pullWords.map { "Pull requests: \($0)" } ?? "Pull request"
        case .review: "Changes requested on a pull request"
        case .ports: facts.ports == 1 ? "1 port listening from this session" : "\(facts.ports) ports listening from this session"
        case .looseEnds: facts.looseEnds == 1 ? "1 loose end left" : "\(facts.looseEnds) loose ends left"
        }
    }
}
