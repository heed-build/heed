import Foundation

/// Whether a sparkline has anything to draw: a line needs two neighbouring points, so values that are only single
/// points
/// between gaps (or one value alone) draw as dots, and the tile gives the room to its number and label instead.
public enum SparkRuns {
    public static func hasLine(_ values: [Double?]) -> Bool {
        zip(values, values.dropFirst()).contains { $0 != nil && $1 != nil }
    }
}
