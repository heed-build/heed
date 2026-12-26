import Foundation
import HeedCore
#if HEED_GHOSTTY
    import HeedTerminal
#endif

/// Zen's state, one object on the model: what the window measured, whether Zen's flat page is on, what its frame and
/// pin
/// are, and the terminal's text step. The rules are `HeedCore/Zen`; this holds the values the views read.
@MainActor
@Observable
final class ZenState {
    /// The window's size as last measured, and its shape under the ladder's hysteresis.
    private(set) var size = CGSize(width: 1440, height: 900)
    private(set) var shape = WindowShape.full
    /// Which side of 720 the window is on, under the same play as the rungs: the right rail's strip or its drawer.
    private(set) var railBand = RailBand.wide
    /// Zen's flat page (`zen.quiet`, `zQ`): not remembered, so a relaunch is never a window in a mode.
    var quiet = false
    /// The window's frame before Zen, and the pin.
    var window = ZenWindowState()
    /// The frame before the Mini card collapsed to its pill.
    var beforePill: ZenRect?
    /// Counts the times a needs-you line should breathe once.
    private(set) var breaths = 0
    /// The terminal step the person chose; nil: the default (12 pt).
    private(set) var chosenStep: TerminalStep?
    /// The width of one terminal cell in points as a surface measured it; nil until one has (and in a fixture run).
    private(set) var measuredCell: Double?
    @ObservationIgnored let persists: Bool

    init(persists: Bool = true) {
        self.persists = persists
        // A fixture or snapshot run draws the default size, whatever this Mac chose.
        chosenStep = persists
            ? (UserDefaults.standard.object(forKey: "terminalStep") as? Int).flatMap(TerminalStep.init(rawValue:))
            : nil
        #if HEED_GHOSTTY
            if persists {
                measuredCell = GhosttyRuntime.cellWidth
                GhosttyRuntime.onCellWidthChanged = { [weak self] width in
                    Task { @MainActor in self?.measuredCell = width }
                }
            }
        #endif
    }

    /// The cell Zen sizes its terminal column from: the measured one, else the font's advance (0.6 em) at the step.
    var cell: Double { measuredCell ?? ZenColumns.assumedCell * step.scale }

    var layout: ZenLayout { ZenLayout(shape: shape, quiet: quiet) }

    var step: TerminalStep { TerminalStep.effective(chosen: chosenStep) }

    /// Called with the window's measured size on every layout pass; only a change of rung or of size moves state.
    func measured(_ new: CGSize) {
        guard new.width > 0, new.height > 0 else { return }
        let next = SizeLadder.classify(width: new.width, height: new.height, previous: shape)
        if next != shape { shape = next }
        let band = NarrowRail.band(windowWidth: new.width, previous: railBand)
        if band != railBand { railBand = band }
        if new != size { size = new }
    }

    func choose(_ step: TerminalStep?) {
        chosenStep = step
        guard persists else { return }
        if let step { UserDefaults.standard.set(step.rawValue, forKey: "terminalStep") } else {
            UserDefaults.standard.removeObject(forKey: "terminalStep")
        }
    }

    /// Something new needs the person: the amber line breathes once.
    func breathe() { breaths += 1 }
}
