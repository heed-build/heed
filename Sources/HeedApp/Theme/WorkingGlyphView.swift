import HeedCore
import SwiftUI

/// The WORKING glyph, "Rows typed": three bars drawn left to right one after another, the last with a cursor block.
/// WORKING is an agent doing work; the ring (`ProgressView`) stays for LOADING, once per pane, and WAITING is a still
/// dot. Driven by the render clock like the spinner it replaced, so it costs nothing while the window is hidden; the
/// timing is `WorkingGlyph` in HeedCore. Shots draw it at one fixed phase, and reduced motion draws the still frame.
struct WorkingGlyphView: View {
    /// The `StateGlyph` size: 12 draws the 14 pt wide glyph of a row's glyph column.
    var size: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool { ShotMode.active || reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
            let time = ShotMode.active ? WorkingGlyph.shotTime : context.date.timeIntervalSinceReferenceDate
            WorkingGlyphShape(frame: WorkingGlyph.frame(at: time, reducedMotion: reduceMotion && !ShotMode.active))
        }
        .frame(width: size * 14 / 12, height: size * 12.5 / 12)
        .accessibilityHidden(true)
    }
}

private struct WorkingGlyphShape: View {
    let frame: WorkingGlyph.Frame
    private static let hues = [Theme.done, Theme.busy, Theme.ask]

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 14
            let height = 2.5 * unit
            let gap = 2.5 * unit
            for (index, bar) in frame.bars.enumerated() {
                let y = CGFloat(index) * (height + gap)
                let width = size.width * bar.fill
                context.opacity = bar.opacity
                if width > 0 {
                    context.fill(
                        Path(roundedRect: CGRect(x: 0, y: y, width: width, height: height), cornerRadius: height / 2),
                        with: .color(Self.hues[index % Self.hues.count])
                    )
                }
                if index == frame.bars.count - 1 {
                    // The cursor: a block at the end of the last bar.
                    let block = CGRect(
                        x: max(0, width - 2 * unit),
                        y: y - 0.5 * unit,
                        width: 2 * unit,
                        height: height + unit
                    )
                    context.fill(Path(block), with: .color(Theme.fg))
                }
            }
        }
    }
}
