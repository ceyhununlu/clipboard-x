import AppKit
import ClipboardCore
import ClipboardPlatform
import Combine
import SwiftUI

/// The application: owns every long-lived object and wires them together.
@MainActor
public final class ClipboardXApp: NSObject, NSApplicationDelegate {
    private static var shared: ClipboardXApp?

    /// Entry point. The process starts on the main thread, so the hop to the
    /// main actor is a formality the compiler needs spelled out.
    public nonisolated static func launch() {
        MainActor.assumeIsolated { start() }
    }

    private static func start() {
        let application = NSApplication.shared
        let delegate = ClipboardXApp()
        shared = delegate
        application.delegate = delegate
        // Accessory: menu bar only, no Dock icon, no app menu.
        application.setActivationPolicy(launchActivationPolicy)
        application.run()
    }

    /// Always `.accessory`, except for a debug build started with
    /// `-showsInDock YES`. UI-automation tools can only see and drive apps
    /// that have a Dock icon, so this is how the dev copy is made reachable
    /// for click-through testing. Never available in a release build.
    private static var launchActivationPolicy: NSApplication.ActivationPolicy {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "showsInDock") { return .regular }
        #endif
        return .accessory
    }

    private let settings: AppSettings
    private let permission = AccessibilityPermission()
    private let pasteboard = SystemPasteboard()
    private let tracker = FrontmostAppTracker()
    /// The app to hand focus back to when Settings closes; see `WindowFocusPolicy`.
    private let settingsOrigin = FrontmostAppTracker()
    private let hotkeys = GlobalHotkeyManager()
    private let caretLocator = CaretLocator()
    private let loginItems = LoginItemManager()
    private let bridge = SettingsBridge()

    private var store: HistoryStore!
    private var monitor: ClipboardMonitor!
    private var paster: Paster!
    private var panelModel: HistoryPanelModel!
    private var panelSession: PanelSessionModel!
    private var panel: HistoryPanelController!
    private var menuBar: MenuBarController!
    private var settingsWindow: SettingsWindowController!
    private var paths: AppPaths!
    private var updater: UpdateController?

    private var cancellables: Set<AnyCancellable> = []
    /// The "Open at login" preference as of the last settings pass; `nil`
    /// until the first one. See `LoginItemSync`.
    private var syncedLaunchAtLogin: Bool?
    /// True once every long-lived object exists; guards callbacks that can
    /// arrive before launch finished or after it failed.
    private var isReady = false

    #if DEBUG
    private var debugScenario: PasteStressScenario?
    private var debugDeliveryObserver: ((PasteOutcome) -> Void)?
    #endif

    override init() {
        self.settings = AppSettings()
        super.init()
    }

    // MARK: - Lifecycle

    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard !terminateIfAlreadyRunning() else { return }

        do {
            try buildStorage()
        } catch {
            presentFatalStorageError(error)
            return
        }

        installMainMenu()
        buildInterface()
        buildClipboardPipeline()
        observeSettings()
        applySettings()
        checkPermission()
        startUpdaterIfBundled()
        isReady = true
        openHistoryIfRequestedAtLaunch()
        #if DEBUG
        startDebugScenarioIfRequested()
        #endif

        AppLog.app.info("ClipboardX \(AppInfo.version, privacy: .public) started with \(self.store.items.count) items")
    }

    /// `open ClipboardX.app --args -showHistoryOnLaunch YES` opens the popup
    /// straight away. A global hotkey cannot be pressed by UI automation that
    /// drives a single app, so this is how scripted and agent-driven checks
    /// reach the popup. Only ever read from launch arguments; never stored.
    private func openHistoryIfRequestedAtLaunch() {
        guard UserDefaults.standard.bool(forKey: "showHistoryOnLaunch") else { return }
        DispatchQueue.main.async { [weak self] in self?.openHistory() }
    }

    private func startUpdaterIfBundled() {
        // Sparkle needs a real app bundle + feed URL from Info.plist.
        guard AppInfo.isBundled, AppInfo.hasUpdateFeed else { return }
        // An update relaunches the app; only do that while nothing is in use.
        let updater = UpdateController(isIdle: { [weak self] in
            guard let self else { return true }
            return !self.panel.isVisible && !self.settingsWindow.isVisible
        })
        self.updater = updater
        menuBar.onCheckForUpdates = { [weak updater] in
            updater?.checkForUpdates(nil)
        }
        menuBar.canCheckForUpdates = true
    }

    /// Opening the app again while it runs (Finder, Spotlight, `open -a`) shows
    /// Settings. With the menu bar icon hidden this is the only way back in.
    public func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows flag: Bool
    ) -> Bool {
        if isReady { openSettings() }
        return false
    }

    public func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
        hotkeys.unregisterAll()
        permission.stopMonitoring()
        store?.flush()
    }

    /// Only one instance may run: two pasteboard monitors would fight over the
    /// same history file.
    private func terminateIfAlreadyRunning() -> Bool {
        guard let identifier = Bundle.main.bundleIdentifier, AppInfo.isBundled else { return false }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { $0 != .current }
        guard !others.isEmpty else { return false }
        AppLog.app.notice("Another ClipboardX instance is running; activating it and exiting")
        others.first?.activate()
        NSApp.terminate(nil)
        return true
    }

    // MARK: - Construction

    /// An accessory app shows no menu bar, but AppKit still delivers ⌘X, ⌘C,
    /// ⌘V, ⌘A and ⌘Z to text fields through the main menu's key equivalents.
    /// Without an Edit menu those shortcuts are dead in the search field and
    /// in Settings; ⌘W and ⌘M likewise need a Window menu.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        // AppKit treats the first item as the application menu.
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        mainMenu.addItem(appItem)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = edit
        mainMenu.addItem(editItem)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(
            withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"
        )
        let windowItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        windowItem.submenu = window
        mainMenu.addItem(windowItem)

        #if DEBUG
        mainMenu.addItem(makeDebugMenuItem())
        #endif

        NSApp.mainMenu = mainMenu
    }

    #if DEBUG
    /// Entry points for UI automation, which can invoke an app's menu items
    /// but cannot press a global hotkey or click a status item. Debug builds
    /// only; each item runs exactly what the hotkey or status menu runs.
    private func makeDebugMenuItem() -> NSMenuItem {
        let menu = NSMenu(title: "Debug")
        for (title, action) in [
            ("Open History", #selector(debugOpenHistory)),
            ("Paste Latest as Plain Text", #selector(debugPastePlainText)),
            ("Open Settings", #selector(debugOpenSettings)),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        let item = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    @objc private func debugOpenHistory() { openHistory() }
    @objc private func debugPastePlainText() { pasteMostRecentAsPlainText() }
    @objc private func debugOpenSettings() { openSettings() }

    /// `-debugScenario popup|plainHotkey` runs `PasteStressScenario` shortly
    /// after launch. See `Scripts/paste-test.sh` for the other arguments.
    private func startDebugScenarioIfRequested() {
        let defaults = UserDefaults.standard
        guard let mode = defaults.string(forKey: "debugScenario").flatMap(PasteStressScenario.Mode.init(rawValue:))
        else { return }
        if let route = defaults.string(forKey: "debugPasteRoute").flatMap(PasteKeystrokeRoute.init(rawValue:)) {
            paster.route = route
        }
        let iterations = defaults.integer(forKey: "debugIterations")
        let scenario = PasteStressScenario(
            config: .init(
                mode: mode,
                iterations: iterations > 0 ? iterations : 20,
                targetBundleID: defaults.string(forKey: "debugTargetBundle") ?? "com.apple.TextEdit",
                route: paster.route.rawValue,
                resultURL: paths.supportDirectory.appendingPathComponent("paste-stress.json")
            ),
            hooks: .init(
                openHistory: { [weak self] in self?.openHistory() },
                pastePlainText: { [weak self] in self?.pasteMostRecentAsPlainText() },
                isPopupVisible: { [weak self] in self?.panel.isVisible ?? false },
                dismissPopup: { [weak self] in self?.panel.dismiss(reason: .handingOff) },
                popupWindowNumber: { [weak self] in self?.panel.windowNumber ?? 0 },
                visibleTitles: { [weak self] in self?.panelModel.visibleItems.map(\.previewText) ?? [] },
                capturedBundleID: { [weak self] in self?.tracker.capturedApp?.bundleIdentifier },
                acknowledgePasteboardWrite: { [weak self] in self?.monitor.acknowledgeSelfWrite() }
            )
        )
        debugScenario = scenario
        debugDeliveryObserver = { [weak scenario] outcome in scenario?.deliveryFinished(outcome) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { scenario.start() }
    }
    #endif

    private func buildStorage() throws {
        paths = try AppPaths.standard(directoryName: AppInfo.storageDirectoryName)
        let index = try FileHistoryIndexStore(url: paths.indexURL, payloadDirectory: paths.blobsDirectory)
        let blobs = try FileBlobStore(directory: paths.blobsDirectory)
        store = HistoryStore(index: index, blobs: blobs, maxItems: settings.maxItems)
        store.load()
        if let issue = store.loadIssue {
            AppLog.app.error(
                "History file could not be used (\(String(describing: issue), privacy: .public)); set aside with its payloads, starting empty"
            )
        }
        let removed = store.removeBrokenItems()
        if removed > 0 {
            AppLog.app.notice("Dropped \(removed) items whose payload files were missing")
        }
    }

    private func buildClipboardPipeline() {
        var waiter: ActivationWaiter?
        #if DEBUG
        // `-debugSettleDelay 0.1` lets the paste test try other settle times.
        let settleDelay = UserDefaults.standard.double(forKey: "debugSettleDelay")
        if settleDelay > 0 {
            waiter = ActivationWaiter(timing: .init(settleDelay: settleDelay))
        }
        #endif
        paster = Paster(pasteboard: pasteboard, permission: permission, tracker: tracker, waiter: waiter)
        monitor = ClipboardMonitor(source: pasteboard) { [weak self] content in
            self?.record(content)
        }
        // A copy the monitor has not polled yet is recorded before we overwrite
        // the pasteboard, and our own write is not recorded as a new copy.
        paster.attach(monitor)
        paster.onPermissionMissing = { [weak self] in
            self?.explainMissingPermissionIfNew()
        }
        monitor.start()
    }

    private func buildInterface() {
        panelModel = HistoryPanelModel(store: store)
        panelSession = PanelSessionModel(history: panelModel)
        panel = HistoryPanelController(session: panelSession)
        panel.onChooseClipboard = { [weak self] item, plainTextOnly in
            self?.deliver(item, plainTextOnly: plainTextOnly)
        }
        panel.onChooseEmoji = { [weak self] emoji in
            self?.deliverEmoji(emoji)
        }
        panel.onDismiss = { [weak self] reason in
            self?.restoreFocus(after: reason)
        }

        menuBar = MenuBarController(store: store, settings: settings, permission: permission)
        menuBar.onOpenHistory = { [weak self] in self?.openHistory() }
        menuBar.onOpenSettings = { [weak self] in self?.openSettings() }
        menuBar.onMenuWillOpen = { [weak self] in
            guard let self else { return }
            self.syncHistory()
            // While the popup is up we are the frontmost app, so capturing now
            // would replace the real paste target with nothing.
            if !self.panel.isVisible { self.tracker.capture() }
        }
        menuBar.onChoose = { [weak self] item in
            guard let self else { return }
            self.panel.dismiss(reason: .handingOff)
            self.deliver(item, plainTextOnly: false)
        }
        menuBar.onClearHistory = { [weak self] in self?.confirmClearHistory() }
        menuBar.onFixPermission = { [weak self] in self?.explainPermission() }
        menuBar.onQuit = { NSApp.terminate(nil) }

        bridge.revealStorage = { [weak self] in
            guard let self else { return }
            NSWorkspace.shared.activateFileViewerSelecting([self.paths.indexURL])
        }
        bridge.clearHistory = { [weak self] keepingPinned in
            self?.store.clear(keepingPinned: keepingPinned)
            self?.bridge.storageBytes = self?.store.storageBytes ?? 0
            ThumbnailCache.shared.removeAll()
        }
        bridge.refreshStorage = { [weak self] in
            self?.bridge.storageBytes = self?.store.storageBytes ?? 0
        }
        bridge.resetSettings = { [weak self] in self?.settings.resetToDefaults() }
        bridge.quit = { NSApp.terminate(nil) }

        let settings = settings
        let store = store!
        let permission = permission
        let bridge = bridge
        settingsWindow = SettingsWindowController {
            SettingsView(settings: settings, store: store, permission: permission, bridge: bridge)
        }
        settingsWindow.onClose = { [weak self] in
            guard let self else { return }
            self.returnFocus(to: self.settingsOrigin)
        }
        bridge.follow(store)
    }

    private func observeSettings() {
        // `objectWillChange` fires before the new value is readable, so the work
        // is deferred by one run-loop turn and then applied idempotently.
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applySettings() }
            .store(in: &cancellables)

        permission.$isTrusted
            .removeDuplicates()
            .sink { [weak self] isTrusted in
                AppLog.permissions.info("Accessibility trusted: \(isTrusted)")
                // Once macOS reports a live grant, allow a future revoke to
                // prompt again and stop treating a stale Settings row as "done".
                if isTrusted {
                    self?.settings.dismissedAccessibilityPrompt = false
                }
            }
            .store(in: &cancellables)
    }

    private func applySettings() {
        store.maxItems = settings.maxItems
        pasteboard.capturesImages = settings.captureImages
        menuBar.setVisible(settings.showsMenuBarIcon)
        menuBar.refreshTooltip()
        applyAppearance()
        applyHotkeys()
        applyLoginItem()
        bridge.storageBytes = store.storageBytes
    }

    private func applyAppearance() {
        switch settings.appearance {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Hotkeys

    private func applyHotkeys() {
        var desired: [HotkeySlot: KeyCombo] = [.openHistory: settings.openHistoryHotkey]
        if settings.isPastePlainTextEnabled {
            desired[.pastePlainText] = settings.pastePlainTextHotkey
        }

        // All at once rather than slot by slot: a shortcut moving from one
        // action to the other must not be blocked by its own previous owner.
        let before = hotkeys.registeredCombos
        let failures = hotkeys.apply(desired) { [weak self] slot in self?.hotkeyPressed(slot) }

        for slot in HotkeySlot.allCases {
            if let error = failures[slot], let combo = desired[slot] {
                let message = error.localizedDescription
                // A failed shortcut is retried on every settings pass; say so once.
                if bridge.error(for: slot) != message {
                    AppLog.hotkeys.error("Could not register \(combo.displayString, privacy: .public): \(message, privacy: .public)")
                }
                bridge.setError(message, for: slot)
            } else {
                // Also for a disabled shortcut: it has no error.
                bridge.setError(nil, for: slot)
                if let combo = hotkeys.registeredCombos[slot], before[slot] != combo {
                    AppLog.hotkeys.info("Registered \(combo.displayString, privacy: .public) for \(slot.rawValue, privacy: .public)")
                }
            }
        }
    }

    private func hotkeyPressed(_ slot: HotkeySlot) {
        guard !forwardToShortcutRecorder(slot) else { return }
        switch slot {
        case .openHistory: openHistory()
        case .pastePlainText: pasteMostRecentAsPlainText()
        }
    }

    /// A registered hotkey never reaches the key window: the system routes it
    /// here instead. When the user is recording a shortcut in Settings, the
    /// press is meant for the recorder, so it gets the combination and the
    /// hotkey's own action is skipped. Decided from live state on every press,
    /// so nothing can be left "suspended".
    private func forwardToShortcutRecorder(_ slot: HotkeySlot) -> Bool {
        guard let recorder = NSApp.keyWindow?.firstResponder as? ShortcutRecorderView,
              recorder.isRecording,
              let combo = hotkeys.registeredCombos[slot]
        else { return false }
        recorder.record(combo)
        return true
    }

    // MARK: - Login item

    private func applyLoginItem() {
        bridge.isLoginItemAvailable = loginItems.isAvailable
        guard loginItems.isAvailable else {
            bridge.loginItemStatus = loginItems.statusDescription
            return
        }

        if syncedLaunchAtLogin == nil {
            // Once per launch: heal a double registration left by an older
            // version, which fell back to a LaunchAgent too eagerly.
            loginItems.removeRedundantAgent()
        }

        switch LoginItemSync.action(
            desired: settings.launchAtLogin,
            lastSynced: syncedLaunchAtLogin,
            systemEnabled: loginItems.isEnabled
        ) {
        case .none:
            break
        case .adoptSystemState(let enabled):
            // Changed in System Settings (or before launch): show what is true.
            settings.launchAtLogin = enabled
            bridge.loginItemError = nil
        case .apply(let enabled):
            do {
                try loginItems.setEnabled(enabled)
                bridge.loginItemError = nil
            } catch {
                bridge.loginItemError = error.localizedDescription
                AppLog.app.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
                // Put the toggle back rather than leave it claiming a state the
                // system refused, which would also retry on every settings pass.
                settings.launchAtLogin = loginItems.isEnabled
            }
        }
        syncedLaunchAtLogin = settings.launchAtLogin
        bridge.loginItemStatus = loginItems.statusDescription
    }

    // MARK: - Clipboard flow

    private func record(_ content: ClipboardContent) {
        guard settings.captureImages || content.kind != .image else { return }
        guard let item = store.insert(content) else { return }
        AppLog.clipboard.debug("Recorded \(item.kind.rawValue, privacy: .public) item, \(item.byteCount) bytes")
    }

    /// Brings the history up to date with the pasteboard right now.
    ///
    /// The monitor looks at the pasteboard a few times a second. Whatever the
    /// user does straight after copying — opening the popup, the status menu —
    /// must not be shown a list that is one copy behind: the newest row would
    /// then be the previous copy, and Return would paste that instead.
    private func syncHistory() {
        monitor.poll()
    }

    private func openHistory() {
        // While the panel is up we are the frontmost app, so capturing here
        // would erase the real target; closing hands focus back through
        // `onDismiss` instead.
        if panel.isVisible {
            panel.dismiss()
            return
        }
        tracker.capture()
        syncHistory()
        // Everything between the shortcut and `show` is time in which the
        // user's next keys still go to the other app, so it is measured.
        let clock = ContinuousClock()
        var location = CaretLocation.unavailable
        let elapsed = clock.measure {
            location = caretLocator.locate(processIdentifier: tracker.capturedApp?.processIdentifier)
        }
        let milliseconds = Int(elapsed.components.attoseconds / 1_000_000_000_000_000)
            + Int(elapsed.components.seconds) * 1_000
        AppLog.panel.info(
            "Opening at \(String(describing: location), privacy: .public), located in \(milliseconds) ms"
        )
        panel.show(anchor: location.anchor)
    }

    private func deliver(_ item: ClipboardItem, plainTextOnly: Bool) {
        guard let content = panelModel.content(for: item) else {
            NSSound.beep()
            tracker.reactivate()
            tracker.clear()
            return
        }
        paster.deliver(
            content,
            plainTextOnly: plainTextOnly,
            autoPaste: settings.autoPaste
        ) { [weak self] outcome in
            self?.deliveryFinished(outcome, what: "item")
        }
    }

    private func deliverEmoji(_ emoji: String) {
        paster.deliverText(emoji, autoPaste: settings.autoPaste) { [weak self] outcome in
            self?.deliveryFinished(outcome, what: "emoji")
        }
    }

    /// Logs how a delivery ended — never what was delivered — and forgets the
    /// paste target.
    private func deliveryFinished(_ outcome: PasteOutcome, what: String) {
        AppLog.clipboard.info(
            "Delivered \(what, privacy: .public): \(String(describing: outcome), privacy: .public)"
        )
        tracker.clear()
        #if DEBUG
        debugDeliveryObserver?(outcome)
        #endif
    }

    /// The "paste as plain text" shortcut: pastes what is on the clipboard
    /// now, without its formatting.
    ///
    /// It goes by the clipboard, not by the newest history row. The two
    /// differ after an older row was picked from the popup, after a copy that
    /// is deliberately not recorded (a password manager's), and in the moment
    /// before the monitor has seen a copy; pasting the history row then would
    /// paste something other than what ⌘V pastes. Only an empty clipboard —
    /// after a restart, say — falls back to the newest history item.
    private func pasteMostRecentAsPlainText() {
        if panel.isVisible {
            // Keep the target captured when the panel opened; we are frontmost now.
            panel.dismiss(reason: .handingOff)
        } else {
            tracker.capture()
        }
        let delivered = paster.deliverPasteboardAsPlainText(autoPaste: settings.autoPaste) { [weak self] outcome in
            self?.deliveryFinished(outcome, what: "clipboard as plain text")
        }
        guard !delivered else { return }

        guard let item = store.items.first else {
            NSSound.beep()
            tracker.reactivate()
            tracker.clear()
            return
        }
        deliver(item, plainTextOnly: true)
    }

    // MARK: - Commands

    private func openSettings() {
        bridge.storageBytes = store.storageBytes
        // Pick up a login item switched on or off in System Settings meanwhile.
        applyLoginItem()
        // Remember where the user came from, unless Settings is already up
        // and we are the frontmost app ourselves.
        if !settingsWindow.isVisible { settingsOrigin.capture() }
        settingsWindow.show()
    }

    // MARK: - Focus

    /// Hands keyboard focus back after the popup closes, unless the user has
    /// already taken it somewhere else. See `PanelFocusPolicy`.
    private func restoreFocus(after reason: PanelDismissReason) {
        switch PanelFocusPolicy.action(for: reason) {
        case .reactivateNow:
            tracker.reactivate()
            tracker.clear()
        case .leaveFocusAlone:
            tracker.clear()
        case .reactivateIfStillActive:
            // A click in another app activates it without our help. Only when
            // the click landed on something that takes no focus (the menu bar,
            // the Dock) are we left active with nothing to show.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, !self.panel.isVisible else { return }
                if NSApp.isActive, NSApp.keyWindow == nil {
                    self.tracker.reactivate()
                }
                self.tracker.clear()
            }
        }
    }

    /// Gives keyboard focus back to `origin` after one of our windows or
    /// alerts has gone away, when `WindowFocusPolicy` says so.
    private func returnFocus(to origin: FrontmostAppTracker) {
        let shouldReturn = WindowFocusPolicy.shouldReturnFocus(
            appIsActive: NSApp.isActive,
            hasOtherVisibleWindow: panel.isVisible || settingsWindow.isVisible
        )
        if shouldReturn { origin.reactivate() }
        origin.clear()
    }

    /// Shows the Accessibility explanation. Choosing "Open System Settings"
    /// sends the user there; "Not Now" returns them to where they were.
    private func explainPermission() {
        let origin = FrontmostAppTracker()
        origin.capture()
        NSApp.activate()
        let openedSettings = permission.presentExplanation()
        if !openedSettings { returnFocus(to: origin) }
    }

    /// Auto-paste was asked for without an Accessibility grant. Explain once —
    /// sharing the launch prompt's "already told" flag — instead of putting up
    /// a modal alert on every paste.
    private func explainMissingPermissionIfNew() {
        guard !settings.dismissedAccessibilityPrompt else { return }
        settings.dismissedAccessibilityPrompt = true
        // After the current delivery has finished unwinding.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.permission.refresh()
            guard !self.permission.isTrusted else { return }
            self.explainPermission()
        }
    }

    private func confirmClearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = store.pinnedCount > 0
            ? "Pinned items are kept. This cannot be undone."
            : "This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        let origin = FrontmostAppTracker()
        origin.capture()
        NSApp.activate()
        let confirmed = alert.runModal() == .alertFirstButtonReturn
        returnFocus(to: origin)
        guard confirmed else { return }
        store.clear(keepingPinned: true)
        ThumbnailCache.shared.removeAll()
        bridge.storageBytes = store.storageBytes
    }

    private func checkPermission() {
        permission.startMonitoring()
        // Re-read immediately: TCC can lag a moment after launch, and a stale
        // "enabled" row in System Settings does not mean AXIsProcessTrusted().
        permission.refresh()
        guard !permission.isTrusted, !settings.dismissedAccessibilityPrompt else { return }

        // Let the menu bar item appear first so the alert has visible context.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.permission.refresh()
            guard !self.permission.isTrusted, !self.settings.dismissedAccessibilityPrompt else { return }
            self.explainPermission()
            // Whether they chose Settings or Not Now, do not reappear on every
            // launch — the menu bar item still offers a way back.
            self.settings.dismissedAccessibilityPrompt = true
        }
    }

    private func presentFatalStorageError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "ClipboardX cannot access its storage"
        alert.informativeText = """
            \(error.localizedDescription)

            Check that ~/Library/Application Support is writable, then reopen ClipboardX.
            """
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Quit")
        NSApp.activate()
        alert.runModal()
        NSApp.terminate(nil)
    }
}
