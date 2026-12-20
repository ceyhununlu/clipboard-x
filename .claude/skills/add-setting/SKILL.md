---
name: add-setting
description: Add, rename or remove a user preference in ClipboardX (a toggle, slider or picker in Settings backed by AppSettings). Use when a task says "add a setting", "add an option", "make X configurable" or changes what a preference does.
---

# Add a setting

A preference touches five places. Missing one produces a setting that looks
right in the UI but does not persist, does not reset, or does nothing.

Example: a Boolean `playsSound`, default `false`.

1. **Test first** — `Tests/ClipboardCoreTests/AppSettingsTests.swift`. Cover
   the default, a round trip through a second `AppSettings` on the same
   `InMemoryKeyValueStore`, and `resetToDefaults()`. Run
   `make check FILTER=AppSettings` and see it fail (it will not compile yet)
   before writing step 2.

2. **`Sources/ClipboardCore/AppSettings.swift`** — four edits:
   - a constant in `private enum Key`, spelled exactly like the property:
     `static let playsSound = "playsSound"`. The string is the on-disk name
     and the launch-argument name, so never rename one that has shipped
     (which is why the older `isPastePlainTextEnabled` keeps its key
     `pastePlainTextEnabled`);
   - the property:
     ```swift
     @Published public var playsSound: Bool = false {
         didSet { write(playsSound, Key.playsSound) }
     }
     ```
   - the load in `init`: `playsSound = readBool(Key.playsSound) ?? false`
     (`readBool` / `readInt` for Bool / Int, so launch arguments and
     `defaults write` strings work; `read` for anything else);
   - a line in `resetToDefaults()`.

3. **`Sources/ClipboardUI/SettingsView.swift`** — add the control to the right
   tab, bound with `$settings.playsSound`. Follow the neighbours: a `Toggle`,
   plus a `.callout` secondary `Text` when the effect is not obvious.

4. **Make it take effect.** Every settings change calls `applySettings()` in
   `Sources/ClipboardUI/ClipboardXApp.swift`. If another object must be told,
   push the value there (as `pasteboard.capturesImages` is). If the value is
   only read at the moment of use (as `settings.autoPaste` is in `deliver`),
   read it there and leave `applySettings()` alone.

5. **`make check`**, then `make smoke` if you touched `ClipboardXApp.swift`.

No README change is needed for an ordinary toggle: the README documents
shortcuts and data storage, not individual settings. `CHANGELOG.md` is
generated; do not edit it.

Not every value belongs in Settings: state the app keeps for itself (such as
`dismissedAccessibilityPrompt`) follows steps 1–2 only, and is left out of
`resetToDefaults()` when resetting it would be wrong — say why in a comment.
