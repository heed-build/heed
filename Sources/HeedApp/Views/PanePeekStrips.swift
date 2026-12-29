import HeedCore
import SwiftUI

/// What the shots say of the panes out of sight: the ones with new output (there is no terminal to read in a shot).
@MainActor
enum ShotPeek {
    static var output: Set<String> = []
    /// Only the shots about folding fold: every other shot keeps the split it always showed, whatever its width, so a
    /// docs image changes only when its own subject does.
    static var folds = false
    /// A pane's transcript for one shot, in place of the fixture's (by pane id).
    static var transcripts: [String: String] = [:]

    static func reset() {
        output = []
        folds = false
        transcripts = [:]
    }
}

/// The panes a narrow tab holds back (`PanePresentation`), a strip each under the pane that fills the area: its
/// number and name, its last line of output, a dot when something happened there since it went out of sight (purple
/// when its agent asks), and the key that brings it back. A click does the same. The layout is untouched; the strips
/// are only how the hidden panes show.
struct PanePeekStrips: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zenFlat) private var zenFlat
    let peeked: [PaneSpec]
    let tab: PaneTab
    /// The sides of the section the panes reach (the strips are its foot, so the bottom corners are theirs).
    let edges: PaneEdges

    var body: some View {
        let shape = PaneShape(edges: edges.intersection([.bottom, .leading, .trailing]))
        VStack(spacing: 0) {
            ForEach(Array(peeked.enumerated()), id: \.element.id) { _, pane in
                PanePeekRow(pane: pane, tab: tab)
            }
        }
        .padding(.horizontal, CGFloat(PaneChrome.inset(flat: zenFlat)))
        .clipShape(shape)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1).opacity(zenFlat ? 0 : 1) }
        .frame(height: CGFloat(Double(peeked.count) * PanePresentation.stripHeight))
    }
}

private struct PanePeekRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zenFlat) private var zenFlat
    let pane: PaneSpec
    let tab: PaneTab
    @State private var hovered = false
    /// The screen's last line, and a fingerprint of the screen when this strip appeared and now.
    @State private var line = ""
    @State private var baseline: Int?
    @State private var latest = 0

    private var number: Int { (tab.tree.panes.firstIndex(of: pane) ?? 0) + 1 }

    private var strip: PeekStrip {
        PeekStrip(number: number, name: pane.title, line: text, signal: signal)
    }

    private var asks: Bool {
        pane.role == .agent && model.currentSession?.state.state == .asking
    }

    private var signal: PeekStrip.Signal {
        if asks { return .asks }
        if ShotMode.active { return ShotPeek.output.contains(pane.id) ? .output : .none }
        return baseline.map { $0 != latest } == true ? .output : .none
    }

    /// The agent's question while it asks; the plan's progress for the plan; otherwise the pane's last line.
    private var text: String {
        if asks, let session = model.currentSession {
            return SessionRowText.phrase(.init(
                state: session.state.state, activity: session.activity, reason: session.state.reason
            ))?.text ?? line
        }
        if pane.role == .plan {
            guard let plan = model.currentPlan else { return "" }
            let current = plan.steps.first { $0.state != .done }?.title
            return "\(plan.doneCount)/\(plan.steps.count)" + (current.map { " · \($0)" } ?? "")
        }
        return ShotMode.active ? shotLine : line
    }

    /// A shot has no terminal to read: the fixture's transcript, at once (no poll has run when it is drawn).
    private var shotLine: String {
        PeekStrip.lastLine(of: Fixtures.transcripts[pane.id] ?? Fixtures.prompt(for: pane))
    }

    private var accent: Color { signal == .asks ? Theme.ask : Theme.fg2 }

    private var key: String? {
        guard let direction = tab.tree.direction(from: tab.focused, to: pane.id) else { return nil }
        return model.keyText(for: "pane.\(direction)")
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)").font(Theme.mono(10.5, weight: .semibold)).foregroundStyle(Theme.fg3)
            glyph
            Text(pane.title).font(Theme.mono(12, weight: .semibold)).foregroundStyle(Theme.fg)
            if signal == .asks { Text("asks").foregroundStyle(Theme.ask) }
            Text(text).foregroundStyle(accent).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if signal != .none {
                Circle().fill(signal == .asks ? Theme.ask : Theme.busy).frame(width: 6, height: 6)
            }
            if let key { KeyCap(text: key, always: true) }
        }
        .font(Theme.mono(11.5))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: CGFloat(PanePresentation.stripHeight) - 8)
        .heedSelected(hovered, radius: radius)
        .contentShape(Rectangle())
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
        .onHover { hovered = $0 }
        .tap(radius: radius, hover: false) { model.clickedPane(pane.id) }
        .overlay(alignment: .topLeading) {
            if let hint = model.hintLabel(for: .pane(pane.id)) { HintBadge(label: hint).padding(4) }
        }
        .help("Show \(pane.title)" + (key.map { " · \($0)" } ?? ""))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(strip.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.clickedPane(pane.id) }
        .task(id: pane.id) { await watch() }
    }

    /// Concentric with the section's corner: the strip's inset (4) inside it.
    private var radius: CGFloat { min(max(Theme.Radius.section - 4, 4), 11) }

    @ViewBuilder private var glyph: some View {
        switch pane.role {
        case .agent:
            if let session = model.currentSession {
                StateGlyph(state: session.state.state, guessed: session.state.source == .guessed, size: 11)
            }
        case .helper: StateGlyph(state: model.runStates[pane.id] ?? .idle, size: 11)
        case .plan: Image(systemName: "checklist").font(.system(size: 10.5)).foregroundStyle(Theme.fg3)
        case .shell, .task: Text(">_").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
        }
    }

    /// Reads the pane's screen while the strip is up: a line a second is plenty for something out of sight. The
    /// first read is what "new output" is measured from.
    private func watch() async {
        guard !ShotMode.active else { return }
        baseline = nil
        while !Task.isCancelled {
            if let screen = TerminalSurfaces.shared.visibleText(paneID: pane.id) {
                line = PeekStrip.lastLine(of: screen)
                latest = screen.hashValue
                if baseline == nil { baseline = latest }
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
