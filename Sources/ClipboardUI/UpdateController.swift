import AppKit
import Sparkle

/// Owns the Sparkle updater for background checks and “Check for Updates…”.
///
/// Sparkle downloads a new version in the background but, left alone, only
/// installs it when the app quits. A menu bar app is rarely quit, so it would
/// sit on a downloaded update until the next restart. This controller takes
/// over that last step: once an update is ready it installs it and relaunches
/// as soon as nothing of ours is on screen.
@MainActor
final class UpdateController: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController!
    private let relauncher: IdleRunner

    /// - Parameter isIdle: Whether relaunching now would go unnoticed.
    init(isIdle: @escaping @MainActor () -> Bool) {
        relauncher = IdleRunner(isIdle: isIdle)
        super.init()
        // startingUpdater: true begins periodic checks after launch.
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
    }

    /// Menu / Settings entry point.
    @objc func checkForUpdates(_ sender: Any?) {
        controller.checkForUpdates(sender)
    }

    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    // MARK: - SPUUpdaterDelegate

    /// Sparkle has downloaded and verified an update and would now wait for the
    /// app to quit. Returning `true` hands us the handler that installs it and
    /// relaunches without any dialog.
    func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        AppLog.app.notice(
            "Update \(item.displayVersionString, privacy: .public) is ready; installing when idle"
        )
        relauncher.run(whenIdle: immediateInstallHandler)
        return true
    }
}
