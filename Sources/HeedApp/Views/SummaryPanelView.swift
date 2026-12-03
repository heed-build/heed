import HeedCore
import SwiftUI

/// The inspector's Summary: what first, then why, the components it affects as chips, and how behind "Show how". An
/// entry written before the structured summary shows its old summary until it is rewritten. The Mindmap campaign
/// stays as the line under it (in `Inspector`).
struct SummaryPanelView: View {
    @Environment(AppModel.self) private var model
    let session: Session
    @State private var showHow = false

    private var panel: SummaryPanel {
        SummaryPanel.of(
            session: session, entry: model.ledger.entries[session.id],
            versions: model.ledger.versionList(of: session.id),
            shown: model.ledger.inspectorShown[session.id]
        )
    }

    var body: some View {
        let panel = panel
        VStack(alignment: .leading, spacing: 0) {
            if panel.isStructured {
                if let what = panel.what { row("What", emphasis: true) { text(what, size: 13.5, weight: .medium) } }
                if let why = panel.why { row("Why") { text(why) } }
                if !panel.affects.isEmpty {
                    row("Affects") {
                        VStack(alignment: .leading, spacing: 6) {
                            FlowLayout(spacing: 6, lineSpacing: 6) {
                                ForEach(panel.affects, id: \.self) { CalmChip(text: $0) }
                            }
                            if let repos = panel.inRepos {
                                Text("in \(repos)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                            }
                        }
                    }
                }
                if let how = panel.how {
                    row("How") {
                        if showHow {
                            text(how)
                        } else {
                            HStack(spacing: 4) {
                                Text("Show how").font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Theme.busy)
                            }
                        }
                    }
                    .tap { showHow.toggle() }
                    .help(showHow ? "Hide how" : "Show how it was done")
                }
            } else if let legacy = panel.legacy {
                text(legacy).textSelection(.enabled)
            } else {
                Text("Nothing to say yet: a summary shows once its agent has finished a turn.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: session.id) { await model.ledger.ensureVersions(session.id) }
    }

    private func text(_ value: String, size: CGFloat = 12.5, weight: Font.Weight = .regular) -> Text {
        Text(value).font(Theme.ui(size, weight: weight)).foregroundStyle(Theme.fg)
    }

    private func row(
        _ label: String, emphasis: Bool = false, @ViewBuilder _ content: () -> some View
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label).font(Theme.ui(11.5, weight: .medium)).foregroundStyle(emphasis ? Theme.fg2 : Theme.fg3)
                .frame(width: 44, alignment: .leading).padding(.top, 2)
            content().fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
    }
}

/// `‹ v3 · PR merged ›` in the Summary's header: steps the ledger's versions; shown from two.
struct SummaryStepper: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let panel = SummaryPanel.of(
            session: session, entry: model.ledger.entries[session.id],
            versions: model.ledger.versionList(of: session.id),
            shown: model.ledger.inspectorShown[session.id]
        )
        if panel.showsStepper, let label = panel.versionLabel {
            HStack(spacing: 6) {
                step("chevron.left", enabled: panel.hasOlder, by: -1)
                Text(label).font(Theme.ui(11.5, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised2))
                step("chevron.right", enabled: panel.hasNewer, by: 1)
            }
        }
    }

    private func step(_ symbol: String, enabled: Bool, by delta: Int) -> some View {
        Image(systemName: symbol).font(.system(size: 10, weight: .medium))
            .foregroundStyle(enabled ? Theme.fg2 : Theme.fg4)
            .frame(width: 18, height: 20)
            .contentShape(Rectangle())
            .tap { if enabled { model.ledger.stepInspector(session.id, by: delta) } }
    }
}
