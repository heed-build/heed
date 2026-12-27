import AppKit
import HeedCore
import Sparkle

/// Heed updating itself, through Sparkle: once a day it reads the appcast on heed's latest GitHub release, and offers
/// (or with `[updates] install = "auto"`, downloads and installs on quit) a newer version. Sparkle installs only an
/// archive signed with the key whose public half is `SUPublicEDKey`, on top of Apple's notarization.
@MainActor
final class Updater {
    static let shared = Updater()

    private var controller: SPUStandardUpdaterController?
    private let delegate = UpdaterDelegate()

    /// Where the updater says what happened (`UpdateState.Event`): the model turns it into the status bar's dot.
    var report: (@MainActor (UpdateState.Event) -> Void)? {
        get { delegate.report }
        set { delegate.report = newValue }
    }

    /// Running: a release build with a public key, outside every fake run (fixtures, shots, the tutor check).
    var isRunning: Bool { controller != nil }

    static var allowed: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        let key = info["SUPublicEDKey"] as? String ?? ""
        return !version.isEmpty && !version.contains("-dev") && !key.isEmpty
            && Bundle.main.bundlePath.hasSuffix(".app") && !ShotRunner.requested && !TutorCheck.requested
    }

    /// Starts the updater the first time (when allowed), and applies `[updates]` every time the config changes. Setting
    /// the choices here is what keeps Sparkle from asking "check automatically?" on the second launch: the config says.
    func apply(_ settings: UpdateSettings) {
        guard Self.allowed else { return }
        let controller = controller ?? SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: delegate, userDriverDelegate: delegate
        )
        let updater = controller.updater
        updater.automaticallyChecksForUpdates = settings.check
        updater.automaticallyDownloadsUpdates = settings.install == .auto
        if self.controller == nil {
            self.controller = controller
            controller.startUpdater()
        }
    }

    /// `update.check` (`:update`, Heed > Check for Updates…): look now, and say so even when there is nothing new.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}

/// Gentle reminders: a scheduled check that finds an update does not open Sparkle's window. It reports the version, and
/// the status bar draws a dot (`UpdateState`); a click (or Heed > Check for Updates…, which is always a window) asks
/// Sparkle for its standard update window, which installs. Never taken: focus.
///
/// Sparkle calls these on the main thread.
@MainActor
final class UpdaterDelegate: NSObject, @preconcurrency SPUUpdaterDelegate,
    @preconcurrency SPUStandardUserDriverDelegate
{
    var report: (@MainActor (UpdateState.Event) -> Void)?

    private func send(_ event: UpdateState.Event) { report?(event) }

    // MARK: SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// A scheduled update is the dot's to show, never a window that appears by itself.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _: SUAppcastItem, andInImmediateFocus _: Bool
    ) -> Bool {
        false
    }

    // MARK: SPUUpdaterDelegate

    func updater(_: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        send(.found(version: item.displayVersionString))
    }

    func updaterDidNotFindUpdate(_: SPUUpdater) { send(.upToDate) }

    func updater(
        _: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate _: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        switch choice {
        case .install: send(.installStarted)
        case .skip: send(.skipped)
        case .dismiss: send(.dismissed)
        @unknown default: break
        }
    }

    func updater(_: SPUUpdater, willInstallUpdate _: SUAppcastItem) { send(.installStarted) }

    func updater(_: SPUUpdater, failedToDownloadUpdate _: SUAppcastItem, error: Error) {
        send(.failed(reason: error.localizedDescription))
    }

    func updater(_: SPUUpdater, didAbortWithError error: Error) {
        send(.failed(reason: error.localizedDescription))
    }
}
