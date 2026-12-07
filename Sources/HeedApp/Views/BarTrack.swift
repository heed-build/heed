import HeedCore
import SwiftUI

/// A quality bar's track with its marker, which you move: drag it, or click the track, to set the bar in half points;
/// the arrows of an adjustable control (VoiceOver, ↑ ↓) step it. Every change is `goal.bar <lens> <bar>` or
/// `goal.bar <lens> ±0.5`, so it is pinned on the goal the way the command line pins it and survives a restart. While
/// dragging the marker follows the pointer and nothing is saved until you let go.
struct BarTrack: View {
    @Environment(AppModel.self) private var model
    let lens: GoalLens
    let bar: Double
    /// How far the lens has come (0-10), drawn as the fill; nil draws the bar alone.
    var score: Double?
    var met = false
    @State private var dragging: Double?

    private static let step = 0.5

    var body: some View {
        let shown = dragging ?? bar
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.chip).frame(height: 4)
                Capsule().fill(met ? Theme.done : score == nil ? Theme.fg3.opacity(0.5) : Theme.busy)
                    .frame(width: width * min(max((score ?? shown) / 10, 0), 1), height: 4)
                Circle().fill(Theme.fg).frame(width: 12, height: 12)
                    .offset(x: max(width * shown / 10 - 6, 0))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in dragging = Self.value(at: drag.location.x, in: width) }
                    .onEnded { drag in
                        let value = Self.value(at: drag.location.x, in: width)
                        dragging = nil
                        if value != bar {
                            model.perform(CommandInvocation(
                                name: "goal.bar",
                                arguments: [lens.rawValue, Self.text(value)]
                            ))
                        }
                    }
            )
        }
        .frame(height: 16)
        .help("Drag to set the bar: \(lens.title) \(GoalBarTable.number(bar))")
        .accessibilityElement()
        .accessibilityLabel("\(lens.title) bar")
        .accessibilityValue(GoalBarTable.number(bar))
        .accessibilityAdjustableAction { direction in
            let delta = direction == .increment ? Self.step : -Self.step
            model.perform(CommandInvocation(
                name: "goal.bar", arguments: [lens.rawValue, (delta > 0 ? "+" : "-") + Self.text(abs(delta))]
            ))
        }
        .axID("bar-\(lens.rawValue)")
    }

    /// The bar the pointer at `x` of `width` means.
    static func value(at x: CGFloat, in width: CGFloat) -> Double {
        width > 0 ? GoalBarTable.bar(atFraction: Double(x / width)) : 0.5
    }

    static func text(_ value: Double) -> String { String(format: "%g", value) }
}
