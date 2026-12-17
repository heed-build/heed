import HeedCore
import SwiftUI

/// What an empty list says, centred where its rows would be: what fills it, and the next step as buttons that run a
/// command, each with the key it is on.
struct EmptyState: View {
    @Environment(AppModel.self) private var model

    struct Action {
        let label: String
        let command: CommandInvocation
        /// The key shown; nil shows the command's key as bound (`:name` when it is on none).
        var key: String?

        init(_ label: String, _ name: String, arguments: [String] = [], key: String? = nil) {
            self.label = label
            command = CommandInvocation(name: name, arguments: arguments)
            self.key = key
        }
    }

    let title: String
    var detail: String?
    var actions: [Action] = []
    /// A quieter last line that runs a command too: the tutor.
    var pointer: Action?
    var pointerText: String?

    var body: some View {
        // One shared centre line: the heading, the sentence, the primary action and the quiet link all centre on it.
        VStack(alignment: .center, spacing: 12) {
            Text(title).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
            if let detail {
                Text(detail).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .center, spacing: 8) {
                ForEach(Array(actions.enumerated()), id: \.element.label) { index, action in
                    if index == 0 { primary(action) } else { row(action, text: action.label, tint: Theme.fg2) }
                }
                if let pointer, let pointerText { link(pointer, text: pointerText).padding(.top, 6) }
            }
            .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The one primary action: a button with its key.
    private func primary(_ action: Action) -> some View {
        let key = action.key ?? model.keyLabel(for: action.command.name)
        return Button { model.perform(action.command) } label: {
            HStack(spacing: 8) {
                Text(action.label)
                if let key { KeyCap(text: key) }
            }
        }
        .buttonStyle(CalmButtonStyle(kind: .primary))
        .axID("empty-primary")
    }

    /// The tutor pointer: quiet text with the part that runs in the link's colour, and its key.
    private func link(_ action: Action, text: String) -> some View {
        let key = action.key ?? model.keyLabel(for: action.command.name)
        return HStack(spacing: 6) {
            (Text(text + " ").foregroundStyle(Theme.fg3) + Text(action.label.lowercased())
                .foregroundStyle(Theme.filter))
                .font(Theme.ui(13))
            if let key { KeyCap(text: key) }
        }
        .contentShape(Rectangle())
        .clickRuns(action.command)
    }

    /// A key and what it does, as the design board draws them; a click runs it as the key would (`KeyHint`).
    private func row(_ action: Action, text: String, tint: Color) -> some View {
        KeyHint(
            action.command.name, action.command.arguments, key: action.key, spacing: 10, label: text, color: tint,
            font: Theme.ui(13)
        )
    }
}
