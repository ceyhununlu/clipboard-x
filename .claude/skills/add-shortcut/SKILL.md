---
name: add-shortcut
description: Add or change a keyboard shortcut inside the ClipboardX history popup (the clipboard list or the emoji tab), such as a new ⌘-key action or different arrow-key behaviour. Not for the global hotkeys that open the popup.
---

# Add or change a popup shortcut

Keys pressed while the popup is open go through one function:
`HistoryPanelController.handleKeyDown(_:)` in
`Sources/ClipboardUI/HistoryPanelController.swift`. It returns `true` when the
popup consumed the key and `false` to let it reach the search field.

1. **Test first** — `Tests/ClipboardUITests/PanelKeyRoutingTests.swift`. Its
   `key(_:characters:modifiers:)` helper builds a real `NSEvent`; assert on the
   model (`rig.session.history`, `rig.session.emoji`, `rig.store`) or on the
   `onChoose…` callbacks.

2. **Put the behaviour in the model**, not the controller:
   `HistoryPanelModel` (clipboard list) or `EmojiPickerModel` (emoji grid),
   with its own test in `HistoryPanelModelTests` / `EmojiPickerTests`.

3. **Route the key** in `handleClipboard` or `handleEmoji` (or in
   `handleKeyDown` itself for a key that works in both tabs).
   - Match on `event.keyCode`, never on the typed character: characters depend
     on the keyboard layout. Use the `VirtualKey` constant
     (`ClipboardCore/KeyCombo.swift`) when one exists — Escape, Return, Delete,
     Tab, Space, the arrows. Otherwise add the code to the private `KeyCodes`
     enum at the bottom of the key-handling section, not to `VirtualKey`.
     Digits come from `VirtualKey.digit(for:)`. A letter shortcut is
     therefore tied to that key's position on a QWERTY keyboard, as ⌘P
     already is; mention it in your report rather than working around it.
   - Leave the early `isComposingText` return first: while an input method is
     composing, every key belongs to it.
   - Return `false` for anything the search field should handle (typing, ←/→
     in the clipboard tab, ⌘C/⌘V/⌘A, which the Edit menu supplies).

4. **Update the places users read shortcuts:**
   - always: Settings › Shortcuts › "Inside the popup" — `SettingsView.swift`;
   - always: the "How to use" table in `README.md`;
   - rarely: the popup footer — `footer` in
     `Sources/ClipboardUI/HistoryListView.swift`. It is full, so a new hint
     must replace a less important one, and only for an action users would not
     find otherwise. When in doubt leave it alone and say so in your report.

5. **`make check`.**

Already taken: ↑ ↓ PageUp PageDown Return ⌥Return Escape ⌘1–⌘9 ⌘P ⌘⌫ ⌘W ⌃1 ⌃2,
and ← → in the emoji tab. Anything else is free — but a key the search field
needs (letters, ← → in the clipboard tab, ⌘A ⌘C ⌘V ⌘X ⌘Z) must keep passing
through.

The global hotkeys (⇧⌘V, ⌥⌘V) are a different mechanism: `KeyCombo` defaults,
`AppSettings`, `GlobalHotkeyManager` and `applyHotkeys()` in `ClipboardXApp`.
