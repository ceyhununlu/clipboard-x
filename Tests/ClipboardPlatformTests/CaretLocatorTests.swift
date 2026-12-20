import ApplicationServices
import CoreGraphics
import Foundation
import Testing

@testable import ClipboardPlatform

@Suite("CaretLocation")
struct CaretLocationTests {
    @Test("A caret anchors the panel below its rect")
    func caretAnchor() {
        let rect = CGRect(x: 10, y: 20, width: 1, height: 18)
        #expect(CaretLocation.caret(rect).anchor == .belowRect(rect))
    }

    @Test("A focused element anchors the panel below its frame")
    func focusedElementAnchor() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        #expect(CaretLocation.focusedElement(rect).anchor == .belowRect(rect))
    }

    @Test("The mouse anchors the panel at the pointer")
    func mouseAnchor() {
        let point = CGPoint(x: 300, y: 400)
        #expect(CaretLocation.mouse(point).anchor == .atPoint(point))
    }

    @Test("No location centers the panel")
    func unavailableAnchor() {
        #expect(CaretLocation.unavailable.anchor == .centered)
    }

    @Test("A large focused area centers the panel over it")
    func focusedAreaAnchor() {
        let rect = CGRect(x: 0, y: 0, width: 1_200, height: 800)
        #expect(CaretLocation.focusedArea(rect).anchor == .centeredIn(rect))
    }
}

@Suite("CaretLocator focused-element fallback")
@MainActor
struct CaretLocatorFallbackTests {
    @Test("A field-sized element still anchors the panel to its frame")
    func smallElementKeepsItsFrame() {
        let field = CGRect(x: 100, y: 500, width: 300, height: 24)
        #expect(
            CaretLocator.location(forFocusedElement: field, pointer: CGPoint(x: 120, y: 510))
                == .focusedElement(field)
        )
    }

    @Test("An editor-sized element with the pointer over it anchors at the pointer")
    func largeElementPrefersThePointer() {
        // A terminal or Electron editor: one element as big as the window.
        let editor = CGRect(x: 0, y: 0, width: 1_440, height: 860)
        let pointer = CGPoint(x: 700, y: 400)
        #expect(CaretLocator.location(forFocusedElement: editor, pointer: pointer) == .mouse(pointer))
    }

    @Test("An editor-sized element with the pointer elsewhere centers the panel over it")
    func largeElementWithoutPointerUsesItsMiddle() {
        let editor = CGRect(x: 0, y: 0, width: 1_440, height: 860)
        #expect(CaretLocator.location(forFocusedElement: editor, pointer: nil) == .focusedArea(editor))
        #expect(
            CaretLocator.location(forFocusedElement: editor, pointer: CGPoint(x: 2_000, y: 100))
                == .focusedArea(editor)
        )
    }
}

@Suite("CaretLocator")
@MainActor
struct CaretLocatorTests {
    @Test("Without a process to inspect it falls back to the pointer or nothing")
    func fallsBackWithoutProcess() {
        let location = CaretLocator().locate(processIdentifier: nil)

        switch location {
        case .mouse, .unavailable:
            break
        case .caret, .focusedElement, .focusedArea:
            Issue.record("no process was given, so no AX rect should be reported")
        }
    }

    @Test("An impossible process identifier never yields an AX rect")
    func rejectsInvalidProcess() {
        let location = CaretLocator().locate(processIdentifier: -1)

        switch location {
        case .mouse, .unavailable:
            break
        case .caret, .focusedElement, .focusedArea:
            Issue.record("pid -1 cannot have a focused element")
        }
    }

    @Test("Locating our own process is safe with or without permission")
    func locatingSelfDoesNotCrash() {
        let location = CaretLocator().locate(
            processIdentifier: ProcessInfo.processInfo.processIdentifier
        )

        switch location {
        case .caret(let rect), .focusedElement(let rect), .focusedArea(let rect):
            #expect(rect.height > 0)
        case .mouse(let point):
            #expect(point.x.isFinite)
            #expect(point.y.isFinite)
        case .unavailable:
            #expect(location.anchor == .centered)
        }
    }
}
