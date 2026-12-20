import AppKit
import ApplicationServices
import ClipboardCore
import CoreGraphics
import Foundation

/// What became of a delivery once the item was on the pasteboard.
///
/// A plain "did it paste" flag hides the difference between "the user has
/// auto-paste off" and "the target app never came forward"; the distinction is
/// what makes a missed paste diagnosable from the log.
public enum PasteOutcome: Equatable, Sendable {
    /// ⌘V was sent after the target app was seen frontmost.
    case pasted
    /// ⌘V was sent to the target app, but it was never seen frontmost in time,
    /// so the keystroke may not have landed.
    case postedUnconfirmed
    /// The item was only copied; no keystroke was sent.
    case copiedOnly(Reason)

    public enum Reason: Equatable, Sendable {
        case autoPasteOff
        case accessibilityNotGranted
        /// No app was captured to paste into, and ClipboardX itself is frontmost.
        case noTargetApp
        /// The system refused to create the key event.
        case eventUnavailable
    }

    /// True only when the paste is known to have been sent to a focused target.
    public var didPaste: Bool { self == .pasted }
}

/// Where a synthesized ⌘V is sent.
public enum PasteKeystrokeRoute: String, Sendable {
    /// Addressed to the target app's process: it cannot land in another app.
    case targetProcess
    /// Posted into the login session like a real key press, so it reaches
    /// whatever holds keyboard focus. Only ever used once the target app has
    /// been confirmed frontmost.
    case session
}

/// Delivers a history item to the app the user was working in.
///
/// The pasteboard write always happens; synthesizing paste needs Accessibility.
/// Without a grant the item is still on the clipboard for a manual ⌘V.
///
/// Delivery is deliberately single-shot: one pasteboard write, then at most
/// one ⌘V into the captured app once it is confirmed frontmost. Inserting text
/// through the Accessibility API is avoided on purpose: setting
/// `kAXSelectedText` has no observable outcome (`.success` only means the
/// target accepted the message, and a timed-out request may still be carried
/// out later), so any fallback layered on top of it can end up writing the
/// item twice — or, when the setter silently no-ops, not at all.
@MainActor
public final class Paster {
    /// Some apps (Emacs, Microsoft Remote Desktop) only honour ⌘ on a
    /// synthesized keystroke when a device-specific Command bit is set too.
    private static let leftCommandDeviceFlag = CGEventFlags(rawValue: 0x0000_0008)

    private let pasteboard: SystemPasteboard
    private let permission: AccessibilityPermission
    private let tracker: FrontmostAppTracker
    private let waiter: ActivationWaiter

    /// Called just before the app writes to the pasteboard, while it still
    /// holds what the user last copied. The monitor only looks at the
    /// pasteboard every few hundred milliseconds; a copy made since its last
    /// look would otherwise be overwritten here and then, because our own
    /// write is marked as seen, never recorded at all.
    public var onWillWritePasteboard: (() -> Void)?

    /// Called immediately after the app writes to the pasteboard, so the monitor
    /// can discount its own write instead of re-recording the item.
    public var onPasteboardWrite: (() -> Void)?

    /// How the keystroke is sent once the target app is confirmed frontmost.
    /// A target that never came forward is always addressed by process.
    public var route: PasteKeystrokeRoute = .targetProcess

    /// Called when auto-paste was asked for but Accessibility is not granted.
    /// The item is on the pasteboard by then; whether and how often to explain
    /// that to the user is the app's decision, not something to do on every
    /// paste from inside the delivery path.
    public var onPermissionMissing: (() -> Void)?

    public init(
        pasteboard: SystemPasteboard,
        permission: AccessibilityPermission,
        tracker: FrontmostAppTracker,
        waiter: ActivationWaiter? = nil
    ) {
        self.pasteboard = pasteboard
        self.permission = permission
        self.tracker = tracker
        // Resolved here rather than as a default argument: default-argument
        // expressions are nonisolated and cannot call the main-actor initializer.
        self.waiter = waiter ?? ActivationWaiter()
    }

    /// Keeps `monitor`'s record truthful across this object's own writes: a
    /// copy the monitor has not seen yet is recorded before a delivery
    /// overwrites it, and the delivery itself is not recorded as a new copy.
    public func attach(_ monitor: ClipboardMonitor) {
        onWillWritePasteboard = { [weak monitor] in monitor?.poll() }
        onPasteboardWrite = { [weak monitor] in monitor?.acknowledgeSelfWrite() }
    }

    /// Puts `content` on the pasteboard and optionally pastes it for the user.
    public func deliver(
        _ content: ClipboardContent,
        plainTextOnly: Bool,
        autoPaste: Bool,
        completion: (@MainActor (PasteOutcome) -> Void)?
    ) {
        onWillWritePasteboard?()
        if !(plainTextOnly && pasteboard.writePlainText(content)) {
            pasteboard.write(content)
        }
        finishDelivery(autoPaste: autoPaste, completion: completion)
    }

    /// Pastes a plain string (emoji / text snippets from the picker).
    public func deliverText(
        _ string: String,
        autoPaste: Bool,
        completion: (@MainActor (PasteOutcome) -> Void)?
    ) {
        onWillWritePasteboard?()
        pasteboard.write(.text(string))
        finishDelivery(autoPaste: autoPaste, completion: completion)
    }

    /// Pastes what is on the pasteboard right now, reduced to plain text:
    /// the "paste as plain text" shortcut. Content without text (an image) is
    /// pasted as it is.
    ///
    /// Returns false, having changed and pasted nothing, when the pasteboard
    /// is empty; the caller can then fall back to an item from the history.
    @discardableResult
    public func deliverPasteboardAsPlainText(
        autoPaste: Bool,
        completion: (@MainActor (PasteOutcome) -> Void)?
    ) -> Bool {
        onWillWritePasteboard?()
        guard pasteboard.rewriteAsPlainText() != .empty else { return false }
        finishDelivery(autoPaste: autoPaste, completion: completion)
        return true
    }

    private func finishDelivery(
        autoPaste: Bool,
        completion: (@MainActor (PasteOutcome) -> Void)?
    ) {
        onPasteboardWrite?()

        permission.refresh()
        let isTrusted = AXIsProcessTrusted()
        let target = tracker.capturedApp

        // Hand activation back first in every case, so the user is returned to
        // their app even when we end up not pasting.
        tracker.reactivate()

        guard autoPaste else {
            completion?(.copiedOnly(.autoPasteOff))
            return
        }
        guard isTrusted else {
            completion?(.copiedOnly(.accessibilityNotGranted))
            onPermissionMissing?()
            return
        }

        guard let target, !target.isTerminated else {
            // Nothing was captured, so there is no app to wait for. If we are not
            // the active app the frontmost one is the user's; otherwise a
            // session-wide ⌘V would only reach ourselves.
            if NSApp.isActive {
                completion?(.copiedOnly(.noTargetApp))
            } else {
                completion?(synthesizeCommandV(into: nil) ? .pasted : .copiedOnly(.eventUnavailable))
            }
            return
        }

        let pid = target.processIdentifier
        waiter.wait(
            isActive: { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid },
            retryActivation: { [tracker] in _ = tracker.reactivate() },
            completion: { [weak self] activated in
                guard let self else {
                    completion?(.copiedOnly(.eventUnavailable))
                    return
                }
                // Post even when the switch was not observed in time, but then
                // only to the target's own process: that cannot reach any other
                // app, and a target that came forward late still gets it.
                // The session route reaches whatever is frontmost, so it is
                // only taken if the target still is at this very moment, not
                // merely when the wait ended.
                let isStillFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
                let usesSession = activated && isStillFrontmost && self.route == .session
                let posted = self.synthesizeCommandV(into: usesSession ? nil : pid)
                guard posted else {
                    completion?(.copiedOnly(.eventUnavailable))
                    return
                }
                completion?(activated ? .pasted : .postedUnconfirmed)
            }
        )
    }

    /// Posts ⌘V to the target process when known, otherwise to the session.
    @discardableResult
    public func synthesizeCommandV() -> Bool {
        synthesizeCommandV(into: nil)
    }

    @discardableResult
    public func synthesizeCommandV(into targetPID: pid_t?) -> Bool {
        guard AXIsProcessTrusted(),
              let source = CGEventSource(stateID: .combinedSessionState)
        else { return false }

        source.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitLocalKeyboardEvents],
            state: .eventSuppressionStateSuppressionInterval
        )

        let key = CGKeyCode(VirtualKey.v)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return false }

        let flags: CGEventFlags = [.maskCommand, Self.leftCommandDeviceFlag]
        keyDown.flags = flags
        keyUp.flags = flags

        if let targetPID, targetPID > 0 {
            keyDown.postToPid(targetPID)
            keyUp.postToPid(targetPID)
        } else {
            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)
        }
        return true
    }
}
