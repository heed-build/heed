import HeedCore
import SwiftUI

/// While a key sequence is pending (`g`, `<C-w>`, `'`, `]`), lists every key that can follow and what it does.
struct LeaderHints: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        panel.shotRegion(.leaderHints)
    }

    @ViewBuilder private var panel: some View {
        let entries = model.engine.continuations
        if !entries.isEmpty {
            let caps = KeyCapText.of(model.engine.pending)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    KeyCap(text: (model.engine.count.map(String.init) ?? "") + caps, always: true)
                    Text(LeaderPanel.title(forPending: caps)).font(Theme.ui(13.5, weight: .semibold))
                    Spacer()
                    HStack(spacing: 6) {
                        KeyCap(text: "⎋", always: true)
                        Text("drops it").foregroundStyle(Theme.fg3)
                    }
                    .font(Theme.ui(12))
                    .tap { model.press([.escape]) }
                }
                // Three columns, read across.
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .leading), count: 3),
                    alignment: .leading, spacing: 4
                ) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                        HStack(spacing: 10) {
                            KeyCap(text: KeyCapText.of(entry.rest), always: true).frame(minWidth: 22)
                            Text(Self.describe(entry.command))
                                .font(Theme.ui(13))
                                .foregroundStyle(Theme.fg)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 26)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // A click presses the rest of the keys, so it runs exactly what they would.
                        .clickable()
                        .tap { model.press(entry.rest) }
                        .help(Clicks.help(CommandInvocation(parsing: entry.command)))
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(width: 760)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous).fill(Theme.section))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
                .strokeBorder(Theme.hairline))
            .shadow(color: .black.opacity(0.4), radius: 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// "jump to pinned session 3", "switch view: watch", or the command's summary.
    static func describe(_ line: String) -> String {
        let invocation = CommandInvocation(parsing: line)
        let summary = Commands.spec(invocation.name).map { HelpSheet.shortLabel($0.summary) } ?? invocation.name
        return invocation.arguments.isEmpty ? summary : "\(summary) \(invocation.arguments.joined(separator: " "))"
    }
}
