import Foundation

/// The timing of the WORKING glyph ("Rows typed"): three short bars that draw left to right one after another, the
/// last with a cursor block at its end, then reset. Pure functions of the clock, so the drawing is a function of a
/// time and tests can pin every phase. The view draws what `frame` says; it keeps no state of its own.
///
/// WORKING is an agent doing work. LOADING (the app waiting on a system) keeps the ring, WAITING is a still lit dot.
public enum WorkingGlyph {
    /// One loop, in seconds.
    public static let loop: TimeInterval = 2.4
    /// How long after the bar before it a bar starts.
    public static let stagger: TimeInterval = 0.5
    public static let bars = 3
    /// The share of the loop a bar spends drawing, holding and fading (the rest of 1 is the fade out).
    static let drawEnd = 0.40
    static let holdEnd = 0.85
    /// What a bar's width is in reduced motion: the content is still there, only its movement stops.
    public static let reducedFill = 0.8
    /// The frame shots draw (the shot renderer is static): all three bars visible, the last still being typed.
    public static let shotTime: TimeInterval = 1.7

    /// One bar at one moment: how much of its length is drawn and how opaque it is.
    public struct Bar: Equatable, Sendable {
        public var fill: Double
        public var opacity: Double
    }

    /// The glyph at one moment. `cursor` is the opacity of the block at the end of the last bar.
    public struct Frame: Equatable, Sendable {
        public var bars: [Bar]
        public var cursor: Double { bars[bars.count - 1].opacity }
    }

    /// Where bar `index` is in its own loop, 0 up to 1, at `time` (seconds on any clock).
    public static func phase(of index: Int, at time: TimeInterval) -> Double {
        let local = (time - Double(index) * stagger).truncatingRemainder(dividingBy: loop)
        return (local < 0 ? local + loop : local) / loop
    }

    /// A bar at `phase`: draws linearly to full, holds, then fades out and starts again from nothing.
    public static func bar(atPhase phase: Double) -> Bar {
        if phase < drawEnd { return Bar(fill: phase / drawEnd, opacity: 1) }
        if phase < holdEnd { return Bar(fill: 1, opacity: 1) }
        return Bar(fill: 1, opacity: max(0, 1 - (phase - holdEnd) / (1 - holdEnd)))
    }

    /// The glyph at `time`. Reduced motion is the still frame, whatever the time.
    public static func frame(at time: TimeInterval, reducedMotion: Bool = false) -> Frame {
        if reducedMotion { return still }
        return Frame(bars: (0 ..< bars).map { bar(atPhase: phase(of: $0, at: time)) })
    }

    /// The static frame: the three bars at about 80 %, the cursor shown.
    public static let still = Frame(bars: Array(repeating: Bar(fill: reducedFill, opacity: 1), count: bars))
}
