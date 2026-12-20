import Foundation
import Testing

@testable import ClipboardUI

@Suite("PanelFocusPolicy")
struct PanelFocusPolicyTests {
    @Test("cancelling with Escape or the hotkey returns to the previous app at once")
    func cancelReactivates() {
        #expect(PanelFocusPolicy.action(for: .cancelled) == .reactivateNow)
    }

    @Test("switching to another app is never undone by re-activating the old one")
    func deactivationLeavesFocusAlone() {
        #expect(PanelFocusPolicy.action(for: .appDeactivated) == .leaveFocusAlone)
    }

    @Test("a click outside only returns focus if nothing else took it")
    func focusLossIsConditional() {
        #expect(PanelFocusPolicy.action(for: .focusLost) == .reactivateIfStillActive)
    }

    @Test("choosing an item leaves focus to the delivery path")
    func handOffLeavesFocusAlone() {
        #expect(PanelFocusPolicy.action(for: .handingOff) == .leaveFocusAlone)
    }
}

@Suite("WindowFocusPolicy")
struct WindowFocusPolicyTests {
    @Test("closing our last window while we are the active app hands focus back")
    func lastWindowClosedReturnsFocus() {
        #expect(WindowFocusPolicy.shouldReturnFocus(appIsActive: true, hasOtherVisibleWindow: false))
    }

    @Test("focus stays with us while another of our windows is still showing")
    func otherWindowKeepsFocus() {
        #expect(!WindowFocusPolicy.shouldReturnFocus(appIsActive: true, hasOtherVisibleWindow: true))
    }

    @Test("a user who already moved to another app is not pulled out of it")
    func inactiveAppLeavesFocusAlone() {
        #expect(!WindowFocusPolicy.shouldReturnFocus(appIsActive: false, hasOtherVisibleWindow: false))
        #expect(!WindowFocusPolicy.shouldReturnFocus(appIsActive: false, hasOtherVisibleWindow: true))
    }
}

@Suite("LoginItemSync")
struct LoginItemSyncTests {
    @Test("at launch the system's state wins over a stale preference")
    func launchAdoptsSystemState() {
        #expect(LoginItemSync.action(desired: true, lastSynced: nil, systemEnabled: false) == .adoptSystemState(false))
        #expect(LoginItemSync.action(desired: false, lastSynced: nil, systemEnabled: true) == .adoptSystemState(true))
        #expect(LoginItemSync.action(desired: true, lastSynced: nil, systemEnabled: true) == .none)
    }

    @Test("moving the toggle is applied to the system")
    func toggleIsApplied() {
        #expect(LoginItemSync.action(desired: true, lastSynced: false, systemEnabled: false) == .apply(true))
        #expect(LoginItemSync.action(desired: false, lastSynced: true, systemEnabled: true) == .apply(false))
    }

    @Test("a toggle the system already agrees with needs no work")
    func toggleAlreadySatisfied() {
        #expect(LoginItemSync.action(desired: true, lastSynced: false, systemEnabled: true) == .none)
    }

    @Test("an unrelated settings change never overrules System Settings")
    func unrelatedChangeAdoptsSystemState() {
        // The user switched the login item on in System Settings while the
        // preference still says off; another setting changing must not turn
        // it back off.
        #expect(LoginItemSync.action(desired: false, lastSynced: false, systemEnabled: true) == .adoptSystemState(true))
        #expect(LoginItemSync.action(desired: true, lastSynced: true, systemEnabled: false) == .adoptSystemState(false))
        #expect(LoginItemSync.action(desired: true, lastSynced: true, systemEnabled: true) == .none)
    }
}
