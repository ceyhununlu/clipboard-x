#if DEBUG
import AppKit
import ApplicationServices
import ClipboardCore
import ClipboardPlatform

/// Drives the real "open the popup → move → Return → paste" pipeline over and
/// over and records how each delivery ended, so paste reliability is measured
/// rather than guessed. Debug builds only; started by `Scripts/paste-test.sh`.
///
/// Key presses are posted into this app's own event queue, so they travel the
/// same path as a real keyboard: the popup's key monitor, the search field,
/// the choice, the hand-back of focus and the synthesized ⌘V.
///
/// Safety: every iteration first checks that the intended target app is
/// frontmost and aborts otherwise, so test text can never be pasted into
/// whatever the user happens to switch to. The user's clipboard is put back
/// when the run ends.
@MainActor
final class PasteStressScenario {
    enum Mode: String {
        /// Open the popup, pick a row with the keyboard, press Return.
        case popup
        /// The "paste latest as plain text" shortcut, which shows no popup.
        case plainHotkey
    }

    struct Config {
        var mode: Mode
        var iterations: Int
        var targetBundleID: String
        var route: String
        var resultURL: URL
        /// Pause after each delivery so the target can finish pasting.
        var gap: TimeInterval = 0.45
    }

    /// The app's own entry points, exactly as the hotkeys call them.
    struct Hooks {
        var openHistory: @MainActor () -> Void
        var pastePlainText: @MainActor () -> Void
        var isPopupVisible: @MainActor () -> Bool
        var dismissPopup: @MainActor () -> Void
        var popupWindowNumber: @MainActor () -> Int
        var visibleTitles: @MainActor () -> [String]
        var capturedBundleID: @MainActor () -> String?
        var acknowledgePasteboardWrite: @MainActor () -> Void
    }

    private struct Step: Codable {
        let index: Int
        let row: Int
        let expected: String
        let outcome: String
        let milliseconds: Int
    }

    private struct Report: Codable {
        let mode: String
        let route: String
        let target: String
        let steps: [Step]
        let aborted: String?
        /// Test tokens found in the target's focused text, in order; `nil`
        /// when the target does not expose its text.
        let targetTokens: [String]?
    }

    /// How long after the popup opens the keys are pressed: both before and
    /// after the search field has taken focus.
    private static let focusDelays: [TimeInterval] = [0.03, 0.12, 0.25, 0.4]
    private static let rows = 5
    private static let tokenPattern = "P[0-9];"

    private let config: Config
    private let hooks: Hooks
    private var steps: [Step] = []
    private var pending: (index: Int, row: Int, expected: String, started: Date)?
    private var savedPasteboard: [[NSPasteboard.PasteboardType: Data]] = []

    init(config: Config, hooks: Hooks) {
        self.config = config
        self.hooks = hooks
    }

    func start() {
        savedPasteboard = Self.snapshotPasteboard()
        iterate(0)
    }

    /// Called by the app when a delivery completes.
    func deliveryFinished(_ outcome: PasteOutcome) {
        guard let pending else { return }
        self.pending = nil
        record(pending, outcome: String(describing: outcome))
        after(config.gap) { [weak self] in self?.iterate(pending.index + 1) }
    }

    // MARK: - Iterations

    private func iterate(_ index: Int) {
        guard index < config.iterations else { return finish(aborted: nil) }
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == config.targetBundleID else {
            return finish(aborted: "target app was not frontmost before step \(index)")
        }

        switch config.mode {
        case .plainHotkey:
            // The shortcut pastes what is on the clipboard, so each step first
            // copies its token the way an app would: with formatting to strip.
            let titles = hooks.visibleTitles()
            let row = titles.isEmpty ? 0 : index % min(Self.rows, titles.count)
            let expected = titles.indices.contains(row) ? titles[row] : ""
            Self.copyStyled(expected)
            begin(index: index, row: row, expected: expected)
            hooks.pastePlainText()

        case .popup:
            hooks.openHistory()
            guard hooks.isPopupVisible(), hooks.capturedBundleID() == config.targetBundleID else {
                hooks.dismissPopup()
                return finish(aborted: "popup did not capture the target app at step \(index)")
            }
            let titles = hooks.visibleTitles()
            let row = index % min(Self.rows, max(titles.count, 1))
            let expected = titles.indices.contains(row) ? titles[row] : ""
            after(Self.focusDelays[index % Self.focusDelays.count]) { [weak self] in
                guard let self else { return }
                self.begin(index: index, row: row, expected: expected)
                for _ in 0..<row {
                    self.press(keyCode: VirtualKey.arrowDown, characters: "\u{F701}", flags: [.numericPad, .function])
                }
                self.press(keyCode: VirtualKey.returnKey, characters: "\r")
            }
        }
    }

    private func begin(index: Int, row: Int, expected: String) {
        let started = Date()
        pending = (index, row, expected, started)
        // A delivery that never reports back is itself a finding.
        after(4) { [weak self] in
            guard let self, let pending = self.pending, pending.started == started else { return }
            self.pending = nil
            self.record(pending, outcome: "noDeliveryReported")
            self.hooks.dismissPopup()
            self.after(self.config.gap) { [weak self] in self?.iterate(pending.index + 1) }
        }
    }

    private func record(_ pending: (index: Int, row: Int, expected: String, started: Date), outcome: String) {
        steps.append(
            Step(
                index: pending.index,
                row: pending.row,
                expected: pending.expected,
                outcome: outcome,
                milliseconds: Int(Date().timeIntervalSince(pending.started) * 1_000)
            )
        )
    }

    private func finish(aborted: String?) {
        let report = Report(
            mode: config.mode.rawValue,
            route: config.route,
            target: config.targetBundleID,
            steps: steps,
            aborted: aborted,
            targetTokens: Self.tokens(inFocusedTextOf: config.targetBundleID)
        )
        Self.restorePasteboard(savedPasteboard)
        hooks.acknowledgePasteboardWrite()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(report).write(to: config.resultURL, options: .atomic)
        AppLog.app.notice(
            "Paste stress finished: \(self.steps.count) steps, aborted: \(aborted ?? "no", privacy: .public)"
        )
    }

    // MARK: - Helpers

    private func after(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated { work() }
        }
    }

    /// Posts a key press into this app's event queue.
    private func press(keyCode: UInt16, characters: String, flags: NSEvent.ModifierFlags = []) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type,
                location: .zero,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: hooks.popupWindowNumber(),
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            ) else { continue }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// Reads the target's focused text through Accessibility and keeps only
    /// the test tokens, so nothing else on the user's screen ends up on disk.
    private static func tokens(inFocusedTextOf bundleID: String) -> [String]? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
            return nil
        }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            application, kAXFocusedUIElementAttribute as CFString, &focused
        ) == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            focused as! AXUIElement, kAXValueAttribute as CFString, &value
        ) == .success, let text = value as? String else { return nil }

        guard let regex = try? NSRegularExpression(pattern: tokenPattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    /// Puts `text` on the clipboard as rich text plus its plain form.
    private static func copyStyled(_ text: String) {
        let styled = NSAttributedString(string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let rtf = styled.rtf(from: NSRange(location: 0, length: styled.length), documentAttributes: [:]) {
            pasteboard.setData(rtf, forType: .rtf)
        }
        pasteboard.setString(text, forType: .string)
    }

    private static func snapshotPasteboard() -> [[NSPasteboard.PasteboardType: Data]] {
        (NSPasteboard.general.pasteboardItems ?? []).map { item in
            var entry: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                entry[type] = item.data(forType: type)
            }
            return entry
        }
    }

    private static func restorePasteboard(_ snapshot: [[NSPasteboard.PasteboardType: Data]]) {
        guard !snapshot.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(
            snapshot.map { entry in
                let item = NSPasteboardItem()
                for (type, data) in entry { item.setData(data, forType: type) }
                return item
            }
        )
    }
}
#endif
