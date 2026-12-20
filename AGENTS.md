# ClipboardX — guide for coding agents

macOS menu-bar clipboard history (⇧⌘V popup, emoji tab, auto-paste). SwiftPM
only, no Xcode project. Swift 6 toolchain in Swift 5 language mode. macOS 15+.

## Commands

| Goal | Command |
| --- | --- |
| Build + run every test | `make check` |
| Run some tests | `make check FILTER=HistoryStore` — a regex over suite, test and target names |
| Check the app really launches | `make smoke` — starts the dev copy, checks the popup and Settings windows appear (they flash on screen) |
| Run the app by hand | `make dev OPEN_FLAGS=-g` (`-g`: do not take focus), then `make dev-stop` |
| Start the dev copy from empty history | `make dev-reset` |
| Prove a release reaches installed copies | `make update-rehearsal` (add `FROM=v1.1.0` for a released version) |
| Count real pastes into TextEdit / Terminal | `make paste-test` — needs the user to grant the dev copy Accessibility |
| Read the app's log | see skill `verify-app` (`make dev-logs` streams forever) |

Use `make check`, not `swift build` / `swift test`: it prints one line on
success and only the failing diagnostics otherwise, with the path of the full
log. The raw commands print hundreds of lines. To run several suites, quote an
alternation: `make check FILTER='HistoryFilter|SearchFolding'`.

A change is done when `make check` prints `OK`. If you touched how the app
starts or shows windows — `ClipboardXApp.swift`, `HistoryPanelController.swift`,
`MenuBarController.swift`, `SettingsWindowController.swift`, `Scripts/build-app.sh`
— also run `make smoke`. If you touched the updater, the Sparkle version or
the release scripts — `UpdateController.swift`, `Package.resolved`,
`Scripts/ci-generate-appcast.sh` — also run `make update-rehearsal`.

## Never touch the user's installed app

The maintainer runs an installed ClipboardX all day. Its app, preferences and
history are off limits unless the user asks in so many words:

- Do not run `make install`, `make run`, `make stop`, `make reset-data` or
  `make reset-permissions`.
- Do not `pkill ClipboardX`, and do not read, edit or delete
  `~/Library/Application Support/ClipboardX` or the
  `com.ceyhununlu.clipboardx` defaults domain.

`make dev` builds **ClipboardX Dev**: separate bundle id
(`com.ceyhununlu.clipboardx.dev`), preferences, history folder and shortcuts
(⌃⇧⌘V opens history, ⌃⌥⌘V pastes as plain text), no auto-updater. Everything
`dev-*` and `make smoke` only ever touches that copy.

## Layout

| Path | Holds | Rule |
| --- | --- | --- |
| `Sources/ClipboardCore` | Model, storage, search, settings | No AppKit |
| `Sources/ClipboardPlatform` | Pasteboard, hotkeys, Accessibility, paste, login item, popup placement | AppKit allowed, no SwiftUI views |
| `Sources/ClipboardUI` | Popup, menu bar, Settings, wiring (`ClipboardXApp.swift`) | Keep views thin |
| `Sources/ClipboardX` | `main.swift` only | |
| `Tests/<Target>Tests` | One test target each for Core, Platform and UI | Swift Testing (`@Test`, `#expect`), not XCTest |
| `Scripts/` | Build, packaging, release, `check.sh`, `smoke.sh` | |

Where to look first:

| Task | File |
| --- | --- |
| What gets recorded from the clipboard | `ClipboardPlatform/SystemPasteboard.swift` |
| History rules (dedup, capacity, pinning) | `ClipboardCore/HistoryStore.swift` |
| Search matching and ranking | `ClipboardCore/HistoryFilter.swift`, `SearchFolding.swift` |
| Emoji list and emoji search | `ClipboardCore/EmojiCatalog.swift` (from `// MARK: - Flags`), `ClipboardUI/EmojiPickerModel.swift` |
| A preference | `ClipboardCore/AppSettings.swift` → skill `add-setting` |
| A key in the popup | `ClipboardUI/HistoryPanelController.swift` → skill `add-shortcut` |
| Focus after the popup closes | rule: `ClipboardUI/PanelPolicies.swift`; which event gives which reason: `HistoryPanelController.installDismissObservers` |
| "Open at login" | `ClipboardPlatform/LoginItemManager.swift`, sync rule in `ClipboardUI/PanelPolicies.swift` |
| Pasting into the previous app | `ClipboardPlatform/Paster.swift`, `ActivationWaiter.swift` |
| Updates (Sparkle) | `ClipboardUI/UpdateController.swift`, `IdleRunner.swift`, `Scripts/ci-generate-appcast.sh` |
| Debug-only test hooks | `ClipboardUI/DebugScenarios.swift`, `#if DEBUG` blocks in `ClipboardXApp.swift` |
| Where the popup appears | `ClipboardPlatform/CaretLocator.swift`, `PanelPlacer.swift` |
| App startup and wiring | `ClipboardUI/ClipboardXApp.swift` |

`ClipboardCore/EmojiCatalog.swift` starts with ~130 lines of emoji literals.
Do not read the whole file; the logic begins at `// MARK: - Flags`.

## Working rules

- **Test first.** Reproduce a bug with a failing test in the matching test
  target, then fix it. Logic that needs a window or a keyboard to exercise
  belongs in a plain type that does not (see `PanelPolicies.swift`,
  `HistoryPanelTypingFallback.swift`); `PanelKeyRoutingTests` shows how to feed
  the popup synthesized key events.
- **Main actor.** Storage, settings and UI types are `@MainActor`; test suites
  that touch them are too.
- **Tests never use the real clipboard, defaults or login items.** Use a
  private `NSPasteboard(name:)` and the in-memory stores — `InMemoryKeyValueStore`,
  `InMemoryBlobStore`, `InMemoryHistoryIndexStore` are public types in
  `ClipboardCore`, so every test target can use them. Other fakes and
  helpers belong to a single test target (for Core:
  `Tests/ClipboardCoreTests/TestSupport.swift`) or a single test file, and
  cannot be shared across targets. To find a suite name for `FILTER`:
  `grep -rh '@Suite' Tests`.
- **Never log what the user copied** — not the text, not a preview, not a
  prefix. Log its kind and its length instead. Logging lives in `ClipboardUI`
  (`AppLog.swift`); `ClipboardCore` and `ClipboardPlatform` do not log, they
  return values and errors for the UI layer to report — to log something that
  happens inside them, make it visible in what they return and log it from
  `ClipboardXApp`. Interpolated strings are redacted unless marked
  `privacy: .public`; mark only non-sensitive ones.
- **`history.json` is user data.** A new *optional* field is fine as it is:
  old files decode with it missing. A required field, or a change in what an
  existing field means, needs a migration and a bump of
  `HistoryIndex.currentSchemaVersion`; a file from a newer version is
  quarantined (`history.json.corrupt`), not overwritten, and the payloads it
  names move with it (`blobs.corrupt`) so garbage collection cannot delete
  them.
- **A popup shortcut is documented wherever users look for it:** always in
  Settings › Shortcuts (`SettingsView`) and the `README.md` table; in the popup
  footer (`HistoryListView`) only when it earns one of the few slots there
  (skill `add-shortcut` says when).
- **Releases are not yours to cut.** Release Please turns Conventional Commit
  messages (`fix:`, `feat:`, `docs:`, `test:`, `ci:`, `chore:`) into a Release
  PR; the maintainer merging that PR creates the tag and CI publishes the
  build. So: write Conventional Commits, and never tag, never merge the Release
  PR, never edit `CHANGELOG.md` or `.release-please-manifest.json`. Work on a
  branch; `main` is protected.
- Never commit certificates, keys or `.env` files.

## Task guides

Step-by-step recipes live in `.claude/skills/<name>/SKILL.md` (plain Markdown,
readable by any agent):

- `add-setting` — add a preference end to end
- `add-shortcut` — add or change a key in the popup
- `verify-app` — check behaviour in the running app, and what cannot be checked
