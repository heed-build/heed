import Foundation
import HeedCore
import SwiftUI

/// `zen.toggle`, `zen.quiet`, `window.pin` and the terminal's text step. The rules are in `HeedCore/Zen`; the window
/// itself is `ZenWindowShim`.
extension AppModel {
    func performZen(_ command: CommandInvocation) {
        switch command.name {
        case "zen.toggle": toggleZenFrame()
        case "window.pin": togglePin()
        case "zen.quiet": toggleQuiet()
        case "zen.appearance": cycleZenAppearance()
        case "terminal.larger": chooseStep(zen.step.bigger)
        case "terminal.smaller": chooseStep(zen.step.smaller)
        case "terminal.reset":
            zen.choose(nil)
            applyTerminalStep()
            flash = "terminal text \(Int(zen.step.points)) pt"
        default: break
        }
    }

    private func toggleZenFrame() {
        guard let current = ZenWindowShim.frame, let visible = ZenWindowShim.visible else {
            flash = "zen: no window to dock"
            return
        }
        let wasPinned = zen.window.pinned
        let move = zen.window.toggle(current: current, visible: visible)
        ZenWindowShim.setFrame(move.frame, animated: true)
        if zen.window.pinned != wasPinned { ZenWindowShim.setPinned(zen.window.pinned) }
        syncGlass()
        flash = move.message
    }

    private func togglePin() {
        zen.window.togglePin()
        ZenWindowShim.setPinned(zen.window.pinned)
        flash = zen.window.pinned ? "window pinned above other apps" : "window unpinned"
        syncGlass()
    }

    private func toggleQuiet() {
        zen.quiet.toggle()
        applyZenField()
        syncGlass()
        if !isFixture { flash = zen.quiet ? "Zen: zQ leaves" : "Zen off" }
    }

    /// The scheme Zen forces while it is on, nil when it follows the window or is off.
    var zenScheme: ColorScheme? { zen.quiet ? ColorScheme(zenAppearance) : nil }

    /// `zen.appearance`: auto, dark, light, in turn. Saved to config.toml, which applies it.
    private func cycleZenAppearance() {
        let next = zenAppearance.next
        if isFixture {
            zenAppearance = next
            applyZenField()
        } else {
            setConfig(["zen", "appearance"], .string(next.rawValue))
        }
        flash = "Zen field: \(next.rawValue)"
    }

    /// Zen's terminal has no edge: its background is the window's flat field while Zen is on, and heed's own again
    /// after. Only heed's overlay changes; the person's Ghostty config is never touched.
    func applyZenField() {
        // The scheme first, so the terminals reload once with the palette the field belongs to.
        AppearanceControl.setZen(zen.quiet ? zenAppearance : .auto)
        TerminalSurfaces.shared.setZenField(zen.quiet)
        applyTerminalStep()
    }

    private func chooseStep(_ step: TerminalStep) {
        zen.choose(step)
        applyTerminalStep()
        flash = "terminal text \(Int(step.points)) pt"
    }

    /// Gives every terminal the size the step names. A fixture run leaves the terminals as drawn unless quiet is on.
    func applyTerminalStep() {
        guard !isFixture || zen.quiet || zen.chosenStep != nil else { return }
        TerminalSurfaces.shared.setFontSize(zen.step.points)
    }

    /// The window's glass follows its pin, its rung and quiet: solid whenever they say so.
    func syncGlass() {
        FrostedState.shared.setLayoutSolid(!zen.layout.glassAllowed(pinned: zen.window.pinned))
    }

    /// What asks for the person right now, for the dock and the title strip's glyph.
    var needsFacts: NeedsFacts {
        NeedsFacts(
            blocked: blockedCount, asking: askingCount, goalAsks: needsYouAsks.count,
            pullAsks: 0
        )
    }

    /// The measured window size: the ladder's rung, and what follows from a change of it.
    func windowMeasured(_ size: CGSize) {
        let before = zen.shape
        zen.measured(size)
        guard zen.shape != before else { return }
        syncGlass()
    }

    /// Whether the status strip must show although the window is narrow or quiet: the mode is not NORMAL, or a message,
    /// a dialog or a filter owns the line (what `StatusBar` draws instead of the card's two hints).
    var statusNeedsLine: Bool {
        flash != nil || confirmation != nil || filtering || overlay == .approvals || askSelected != nil
            || importPicker != nil || agentImport != nil || pathImport != nil || hostRootsChooser != nil
            || howWeWork.sheet != nil
            || notices.current(now: noticeClock, blocked: false) != nil
    }

    /// ⎋ on the Mini card: the window shrinks to a strip, keeping its top left; again: the frame comes back.
    func toggleMiniPill() {
        guard let frame = ZenWindowShim.frame else { return }
        if let before = zen.beforePill, MiniForm.form(height: frame.height) == .pill {
            zen.beforePill = nil
            ZenWindowShim.setFrame(before, animated: true)
        } else if MiniForm.form(height: frame.height) == .card {
            zen.beforePill = frame
            ZenWindowShim.setFrame(ZenWindowState.pill(from: frame), animated: true)
        }
    }

    /// The Mini card's one item: the first session that needs you (blocked before asking), else nothing.
    var miniItem: Session? {
        sessions.first { $0.state.state == .blocked } ?? sessions.first { $0.state.state == .asking }
    }
}
