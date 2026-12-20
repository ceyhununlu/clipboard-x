import AppKit
import ClipboardCore
import Foundation
import Testing

@testable import ClipboardUI

/// Drives `HistoryPanelController.handleKeyDown` with synthesized key events,
/// the same objects the popup's key monitor receives from a real keyboard.
@Suite("History panel key routing")
@MainActor
struct PanelKeyRoutingTests {
    private struct Rig {
        let store: HistoryStore
        let session: PanelSessionModel
        let controller: HistoryPanelController
    }

    private func makeRig(items: [String] = ["first", "second", "third"]) -> Rig {
        let store = HistoryStore(index: InMemoryHistoryIndexStore(), blobs: InMemoryBlobStore())
        // Inserted oldest-first so the list reads in the order given.
        for text in items.reversed() { store.insert(.text(text)) }
        let session = PanelSessionModel(history: HistoryPanelModel(store: store))
        return Rig(store: store, session: session, controller: HistoryPanelController(session: session))
    }

    private func key(
        _ keyCode: UInt16,
        characters: String = "",
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            )
        )
    }

    // MARK: - Emoji tab

    @Test("in the emoji tab plain left and right arrows move through the grid")
    func emojiArrowsMoveTheSelection() throws {
        let rig = makeRig()
        rig.session.mode = .emoji

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.arrowRight)))
        #expect(rig.controller.handleKeyDown(try key(VirtualKey.arrowRight)))
        #expect(rig.session.emoji.selectedIndex == 2)

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.arrowLeft)))
        #expect(rig.session.emoji.selectedIndex == 1)

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.arrowDown)))
        #expect(rig.session.emoji.selectedIndex == 1 + EmojiPickerModel.columns)
    }

    @Test("in the emoji tab arrows with a modifier are left to the search field")
    func emojiModifiedArrowsEditText() throws {
        let rig = makeRig()
        rig.session.mode = .emoji

        #expect(!rig.controller.handleKeyDown(try key(VirtualKey.arrowRight, modifiers: .shift)))
        #expect(!rig.controller.handleKeyDown(try key(VirtualKey.arrowLeft, modifiers: .option)))
        #expect(rig.session.emoji.selectedIndex == 0)
    }

    @Test("return in the emoji tab chooses the highlighted emoji")
    func emojiReturnChooses() throws {
        let rig = makeRig()
        rig.session.mode = .emoji
        var chosen: String?
        rig.controller.onChooseEmoji = { chosen = $0 }

        _ = rig.controller.handleKeyDown(try key(VirtualKey.arrowRight))
        #expect(rig.controller.handleKeyDown(try key(VirtualKey.returnKey, characters: "\r")))

        #expect(chosen == rig.session.emoji.visibleEmoji[1])
    }

    // MARK: - Clipboard tab

    @Test("in the clipboard tab left and right arrows belong to the search field")
    func clipboardHorizontalArrowsPassThrough() throws {
        let rig = makeRig()
        // What a real keyboard sends: arrow keys carry private-use "function
        // key" characters (NSLeftArrowFunctionKey, NSRightArrowFunctionKey).
        #expect(!rig.controller.handleKeyDown(try key(VirtualKey.arrowLeft, characters: "\u{F702}")))
        #expect(!rig.controller.handleKeyDown(try key(VirtualKey.arrowRight, characters: "\u{F703}")))
        // They must never leak into the search text, even before the field has focus.
        #expect(rig.session.history.query.isEmpty)
        #expect(rig.session.history.visibleItems.count == 3)
    }

    @Test("function keys never type invisible characters into the search")
    func functionKeysDoNotReachTheQuery() throws {
        let rig = makeRig()
        // Home, End, forward delete and F5, with the characters AppKit reports.
        for (keyCode, character) in [(115, "\u{F729}"), (119, "\u{F72B}"), (117, "\u{F728}"), (96, "\u{F708}")] {
            _ = rig.controller.handleKeyDown(try key(UInt16(keyCode), characters: character))
        }
        #expect(rig.session.history.query.isEmpty)

        rig.session.mode = .emoji
        _ = rig.controller.handleKeyDown(try key(115, characters: "\u{F729}"))
        #expect(rig.session.emoji.query.isEmpty)
    }

    @Test("up and down move the selection and return chooses it")
    func clipboardNavigationAndChoice() throws {
        let rig = makeRig()
        var chosen: (text: String, plain: Bool)?
        rig.controller.onChooseClipboard = { item, plain in chosen = (item.previewText, plain) }

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.arrowDown)))
        #expect(rig.session.history.selectedIndex == 1)
        #expect(rig.controller.handleKeyDown(try key(VirtualKey.returnKey, characters: "\r")))

        #expect(chosen?.text == "second")
        #expect(chosen?.plain == false)
    }

    @Test("option-return chooses the item as plain text")
    func optionReturnIsPlainText() throws {
        let rig = makeRig()
        var plain: Bool?
        rig.controller.onChooseClipboard = { _, isPlain in plain = isPlain }

        _ = rig.controller.handleKeyDown(try key(VirtualKey.returnKey, characters: "\r", modifiers: .option))

        #expect(plain == true)
    }

    @Test("command-digit picks a row by key position, even when the key types punctuation")
    func commandDigitUsesKeyPosition() throws {
        let rig = makeRig()
        var chosen: String?
        rig.controller.onChooseClipboard = { item, _ in chosen = item.previewText }

        // On French AZERTY the "2" key (key code 19) types "é" without Shift.
        #expect(rig.controller.handleKeyDown(try key(19, characters: "é", modifiers: .command)))

        #expect(chosen == "second")
    }

    @Test("command-digit beyond the list is swallowed without choosing anything")
    func commandDigitBeyondTheList() throws {
        let rig = makeRig()
        var chosen: String?
        rig.controller.onChooseClipboard = { item, _ in chosen = item.previewText }

        #expect(rig.controller.handleKeyDown(try key(25, characters: "9", modifiers: .command)))

        #expect(chosen == nil)
    }

    @Test("command-P pins and command-delete removes the selected item")
    func pinAndDeleteShortcuts() throws {
        let rig = makeRig()

        #expect(rig.controller.handleKeyDown(try key(35, characters: "p", modifiers: .command)))
        #expect(rig.store.items.first?.isPinned == true)

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.delete, modifiers: .command)))
        #expect(rig.store.items.map(\.previewText) == ["second", "third"])
    }

    @Test("escape clears a search before it closes the popup")
    func escapeClearsTheQueryFirst() throws {
        let rig = makeRig()
        rig.session.history.query = "sec"

        #expect(rig.controller.handleKeyDown(try key(VirtualKey.escape)))

        #expect(rig.session.history.query.isEmpty)
    }

    // MARK: - Tabs

    @Test("control-1 and control-2 switch tabs by key position")
    func controlDigitSwitchesTabs() throws {
        let rig = makeRig()

        #expect(rig.controller.handleKeyDown(try key(19, characters: "é", modifiers: .control)))
        #expect(rig.session.mode == .emoji)

        #expect(rig.controller.handleKeyDown(try key(18, characters: "&", modifiers: .control)))
        #expect(rig.session.mode == .clipboard)
    }

    @Test("typing before the search field has focus still reaches the query")
    func typingFallbackFeedsTheQuery() throws {
        let rig = makeRig()

        // "h" appears only in "third".
        #expect(rig.controller.handleKeyDown(try key(4, characters: "h")))

        #expect(rig.session.history.query == "h")
        #expect(rig.session.history.visibleItems.map(\.previewText) == ["third"])
    }
}
