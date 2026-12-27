import Foundation

/// Where an update to heed stands, as the status bar says it: a quiet dot and a word, not a window that opens by
/// itself. Pure: the updater (Sparkle, in the app) reports what happened as an `Event`, `applying` is the whole state
/// machine, and the labels and tooltips are decided here so a test can pin them.
///
/// The dot is the one item in the bar that needs an action, so the ladder keeps it longest (`StatusBarLadder.Step.
/// updateDot` is the last step; its word, `updateText`, is the first to go).
public enum UpdateState: Equatable, Sendable {
    /// Nothing to show.
    case idle
    /// A newer version was found (by a scheduled check) and nothing has been asked of the person yet.
    case available(version: String)
    /// The person chose to install, or the update is downloading or being installed.
    case installing(version: String)
    /// The update could not be downloaded or installed.
    case failed(version: String, reason: String)

    /// What the updater reports.
    public enum Event: Equatable, Sendable {
        /// A check found this version.
        case found(version: String)
        /// The person chose Install, or an automatic download started.
        case installStarted
        /// The person closed the update window without installing (Remind Me Later): the update is still there.
        case dismissed
        /// The person skipped this version.
        case skipped
        /// A check ended with nothing newer.
        case upToDate
        /// Downloading, unpacking or installing failed.
        case failed(reason: String)
    }

    /// The version this state is about.
    public var version: String? {
        switch self {
        case .idle: nil
        case let .available(version), let .installing(version), let .failed(version, _): version
        }
    }

    public func applying(_ event: Event) -> UpdateState {
        switch (self, event) {
        case let (.installing(version), .found(found)) where version == found:
            // The same update found again while it installs (a check during the download): nothing changes.
            self
        case let (_, .found(version)): .available(version: version)
        case (.idle, _): .idle
        case let (.available(version), .installStarted), let (.failed(version, _), .installStarted),
             let (.installing(version), .installStarted):
            .installing(version: version)
        case let (.installing(version), .dismissed), let (.failed(version, _), .dismissed): .available(version: version)
        case (.available, .dismissed): self
        case (_, .skipped), (_, .upToDate): .idle
        // Only an update the person (or an automatic install) started can fail: a look that fails while one is merely
        // waiting (offline at the daily check) leaves the dot as it is, and with nothing pending there is nothing to
        // say.
        case let (.installing(version), .failed(reason)), let (.failed(version, _), .failed(reason)):
            .failed(version: version, reason: reason)
        case (.available, .failed): self
        }
    }

    /// The word beside the dot; nil when nothing shows.
    public var label: String? {
        switch self {
        case .idle: nil
        case .available: "update"
        case .installing: "updating"
        case .failed: "update failed"
        }
    }

    /// The tooltip, which says what the dot is and what a click does.
    public var tooltip: String? {
        switch self {
        case .idle: nil
        case let .available(version): "Heed \(version) is ready to install · click to update"
        case let .installing(version): "Installing Heed \(version)…"
        case let .failed(_, reason): "The update failed: \(reason) · click to try again"
        }
    }

    /// The dot pulses while installing; reduced motion stops the movement and leaves the dot.
    public var pulses: Bool {
        if case .installing = self { true } else { false }
    }

    public var isFailure: Bool {
        if case .failed = self { true } else { false }
    }

    public var isShown: Bool { self != .idle }

    /// What a click runs: the standard Sparkle window for the pending update (`update.check`), which installs, or
    /// shows why it failed and tries again. Nothing while it is installing: the work is under way.
    public var clickCommand: String? {
        switch self {
        case .idle, .installing: nil
        case .available, .failed: "update.check"
        }
    }

    /// The spoken label.
    public var spoken: String? {
        switch self {
        case .idle: nil
        case let .available(version): "Update available: Heed \(version)"
        case .installing: "Updating Heed"
        case .failed: "The update failed"
        }
    }

    /// The fixture's states (`HEED_FIXTURE_UPDATE=available|installing|failed`) for the shots.
    public static func fixture(_ name: String) -> UpdateState {
        switch name {
        case "available": .available(version: "0.54.27")
        case "installing": .installing(version: "0.54.27")
        case "failed": .failed(version: "0.54.27", reason: "the download did not finish")
        default: .idle
        }
    }
}
