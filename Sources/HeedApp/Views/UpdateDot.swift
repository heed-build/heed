import HeedCore
import SwiftUI

/// The update notice, calm: a 6 pt accent dot and the word `update` in the quiet text colour (design-r2/toolbar-run,
/// U2).
/// Hover raises the word to the primary colour and the tooltip says what it is. Installing pulses the dot and says
/// `updating`; a failure says `update failed` in the failure colour. A click runs `update.check`: Sparkle's standard
/// window, which installs (or says why it failed and tries again). It is the only accent in the bar.
struct UpdateDot: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var dim = false
    let state: UpdateState
    /// The word beside the dot; without it (the narrow bar, a squeezed one) the dot stands alone.
    let withWord: Bool

    var body: some View {
        if state.isShown {
            HStack(spacing: 6) {
                Circle().fill(state.isFailure ? Theme.err : Theme.accent).frame(width: 6, height: 6)
                    .opacity(state.pulses && dim ? 0.3 : 1)
                if withWord, let label = state.label {
                    Text(label).foregroundStyle(state.isFailure ? Theme.err : (hovering ? Theme.fg : Theme.fg3))
                }
            }
            // The hand, and no wash: the word rising to the primary colour is the hover.
            .tap(hover: false, enabled: state.clickCommand != nil) {
                if let command = state.clickCommand { model.perform(CommandInvocation(name: command)) }
            }
            .accessibilityAddTraits(.isButton)
            .onHover { hovering = $0 }
            .help(state.tooltip ?? "")
            .accessibilityLabel(state.spoken ?? "")
            .axID("status-update")
            .lineLimit(1)
            .fixedSize()
            // Reduced motion (and a shot) stops the movement; the dot stays.
            .onChange(of: state.pulses, initial: true) { _, pulses in pulse(pulses) }
        }
    }

    private func pulse(_ on: Bool) {
        guard on, !reduceMotion, !ShotMode.active else {
            dim = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
    }
}
