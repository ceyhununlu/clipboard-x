import AppKit
import ClipboardCore
import Foundation
import Testing

@testable import ClipboardUI

@Suite("ShortcutRecorderView")
@MainActor
struct ShortcutRecorderViewTests {
    private func mouseDown() throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )
        )
    }

    @Test("a combination handed over while recording is stored and ends the recording")
    func handedOverComboIsRecorded() throws {
        let view = ShortcutRecorderView()
        var changes: [KeyCombo] = []
        view.onChange = { changes.append($0) }
        view.mouseDown(with: try mouseDown())
        #expect(view.isRecording)

        // What the app does when an already-registered hotkey fires mid-recording.
        #expect(view.record(.pastePlainTextDefault))

        #expect(changes == [.pastePlainTextDefault])
        #expect(view.combo == .pastePlainTextDefault)
        #expect(!view.isRecording)
    }

    @Test("nothing is recorded unless the view is recording")
    func ignoredWhenNotRecording() {
        let view = ShortcutRecorderView()
        var changes = 0
        view.onChange = { _ in changes += 1 }

        #expect(!view.record(.pastePlainTextDefault))

        #expect(changes == 0)
        #expect(view.combo == .openHistoryDefault)
    }

    @Test("a combination without Command, Control or Option keeps the recorder waiting")
    func invalidComboKeepsRecording() throws {
        let view = ShortcutRecorderView()
        view.mouseDown(with: try mouseDown())

        #expect(!view.record(KeyCombo(keyCode: VirtualKey.v, modifiers: [.shift])))

        #expect(view.isRecording)
        #expect(view.combo == .openHistoryDefault)
    }

    @Test("losing focus cancels the recording")
    func resigningFirstResponderStopsRecording() throws {
        let view = ShortcutRecorderView()
        view.mouseDown(with: try mouseDown())
        #expect(view.isRecording)

        _ = view.resignFirstResponder()

        #expect(!view.isRecording)
    }

    @Test("assistive technology sees a button and can start recording by pressing it")
    func accessibilityPressStartsRecording() {
        let view = ShortcutRecorderView()

        #expect(view.isAccessibilityElement())
        #expect(view.accessibilityRole() == .button)
        #expect(view.accessibilityLabel()?.contains(KeyCombo.openHistoryDefault.displayString) == true)
        #expect(view.accessibilityPerformPress())
        #expect(view.isRecording)
    }
}

