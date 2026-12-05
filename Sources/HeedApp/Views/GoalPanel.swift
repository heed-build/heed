import HeedCore
import SwiftUI

/// A titled block of a goal's data: its title and a quiet note, what it shows below, all in a well (sunken, for what
/// holds data). Goals' pages use it where Insights' pages use their own panels.
struct GoalPanel<Trailing: View, Content: View>: View {
    let title: String
    var note = ""
    /// What a click on the note runs.
    var noteRuns: CommandInvocation?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                if !note.isEmpty {
                    Text(note).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1).clickRuns(noteRuns)
                }
                Spacer(minLength: 8)
                trailing
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .well()
    }
}

extension GoalPanel where Trailing == EmptyView {
    init(title: String, note: String = "", noteRuns: CommandInvocation? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.noteRuns = noteRuns
        trailing = EmptyView()
        self.content = content()
    }
}
