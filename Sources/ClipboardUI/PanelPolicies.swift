import Foundation

/// Why the history popup is going away.
enum PanelDismissReason: Equatable, Sendable {
    /// Escape, ⌘W or the hotkey: the user is going back to what they were doing.
    case cancelled
    /// The popup lost key status or the user clicked outside it. They may have
    /// moved to another app — or clicked something that takes no focus at all.
    case focusLost
    /// Another application is already active.
    case appDeactivated
    /// An item was chosen; the caller delivers it and manages focus itself.
    case handingOff
}

/// What to do about keyboard focus once the popup has closed.
///
/// The popup makes ClipboardX the active app, so closing it must hand focus
/// back to the app the user came from — but only when they have not already
/// gone somewhere else. Re-activating the original app after the user clicked
/// or ⌘-Tabbed into a different one would yank them back out of it.
enum PanelFocusPolicy {
    enum Action: Equatable, Sendable {
        /// Return to the captured app immediately.
        case reactivateNow
        /// Wait a moment; return to the captured app only if ClipboardX is
        /// still active with nothing of its own to show.
        case reactivateIfStillActive
        /// Focus is already where the user (or the caller) wants it.
        case leaveFocusAlone
    }

    static func action(for reason: PanelDismissReason) -> Action {
        switch reason {
        case .cancelled: .reactivateNow
        case .focusLost: .reactivateIfStillActive
        case .appDeactivated, .handingOff: .leaveFocusAlone
        }
    }
}

/// What to do about keyboard focus once one of our ordinary windows — Settings,
/// an alert — has gone away.
///
/// ClipboardX is a menu bar app: when its last window closes, macOS leaves it
/// the active app with nothing to show, and the user's typing goes nowhere
/// until they click a window. Focus therefore goes back to the app they came
/// from — unless another of our windows is still up, or they have already
/// moved on to a different app themselves.
enum WindowFocusPolicy {
    static func shouldReturnFocus(appIsActive: Bool, hasOtherVisibleWindow: Bool) -> Bool {
        appIsActive && !hasOtherVisibleWindow
    }
}

/// Reconciles the "Open at login" preference with what the system reports.
///
/// The preference and the system's login item are two records of one fact, and
/// either can change without the other: the user flips the toggle, or they
/// switch the item off in System Settings. Treating the preference as the
/// truth on every settings pass would undo a change made in System Settings,
/// so the system is only overruled when the user actually moved the toggle.
enum LoginItemSync {
    enum Action: Equatable, Sendable {
        case none
        /// The user changed the toggle: make the system match.
        case apply(Bool)
        /// The system changed underneath us (or this is launch): show its state.
        case adoptSystemState(Bool)
    }

    /// - Parameters:
    ///   - desired: The preference as it stands now.
    ///   - lastSynced: The preference value after the previous pass, or `nil`
    ///     on the first pass after launch.
    ///   - systemEnabled: Whether the login item is currently active.
    static func action(desired: Bool, lastSynced: Bool?, systemEnabled: Bool) -> Action {
        guard let lastSynced else {
            return desired == systemEnabled ? .none : .adoptSystemState(systemEnabled)
        }
        if desired != lastSynced {
            return desired == systemEnabled ? .none : .apply(desired)
        }
        return desired == systemEnabled ? .none : .adoptSystemState(systemEnabled)
    }
}
