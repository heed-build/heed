import Foundation

/// How much memory a terminal pane may hold, as the Ghostty config lines heed writes for its panes. Every pane is its
/// own libghostty surface with its own scrollback and Kitty image store, and surfaces of sessions that are not on
/// screen stay alive, so the defaults (50 MB of scrollback and 320 MB of images per screen, per pane) multiply with the
/// number of sessions. Heed sets them explicitly, after the user's own Ghostty config is read, so what a pane may
/// cost does not depend on a file heed does not control.
///
/// Ghostty reads these when a surface is created: a change reaches new panes only, not the ones already open.
public enum TerminalLimits {
    /// Scrollback per pane, in uncompressed bytes. At about 1.2 KB a row (142 columns) this is roughly 13,000 rows;
    /// zmx keeps its own, separate history, which is what a pane replays after a relaunch.
    public static let scrollbackBytes = 16_000_000
    /// Idle scrollback is compressed (to about 10 to 30 percent). Ghostty's default, pinned here.
    public static let scrollbackCompression = true
    /// Kitty graphics per screen (the primary and the alternate screen each get this much).
    public static let imageStorageBytes = 64_000_000

    /// The config lines.
    public static var ghosttyConfig: String {
        """
        scrollback-limit-bytes = \(scrollbackBytes)
        scrollback-compression = \(scrollbackCompression)
        image-storage-limit = \(imageStorageBytes)
        """
    }
}
