---
name: verify-app
description: Check a ClipboardX change in the running app rather than only in unit tests — launch it safely, open the popup or Settings, read its logs, confirm windows appear. Use after changing launch, window, popup, menu or paste code, or when asked to run, try or smoke-test the app.
---

# Verify in the running app

Always use the dev copy. It has its own bundle id, preferences, history and
shortcuts, so it can run beside the user's installed ClipboardX. Never launch,
quit or reset the installed app (see AGENTS.md).

## One command

```bash
make smoke
```

Builds the dev copy, launches it, and checks that the popup appears, that
opening the app a second time shows Settings, and that it logged a clean
start. Prints one `OK` line or `SMOKE FAILED — reason`. It needs no macOS
permissions. The popup and Settings flash on screen for a few seconds.

Windows are recognised by size and level (popup: 420 wide, above normal
windows; Settings: 520 wide), not by what they draw.

## By hand

| Want | Command |
| --- | --- |
| Launch | `make dev OPEN_FLAGS=-g` (`-g` = do not steal focus) |
| Launch with the popup open | `make dev OPEN_FLAGS=-g ARGS="-showHistoryOnLaunch YES -dismissedAccessibilityPrompt YES"` |
| Open Settings | run `open -g "build/ClipboardX Dev.app"` while it is running |
| Override a preference for one run | add `-<key> <value>` to `ARGS`, e.g. `-autoPaste NO`. The keys are the strings in `private enum Key` at the top of `AppSettings.swift` — the property names (`autoPaste`, `captureImages`, `maxItems`, `showsMenuBarIcon`, …), with one exception: `pastePlainTextEnabled`. Shortcuts cannot be set this way |
| Logs | `/usr/bin/log show --last 2m --info --debug --style compact --predicate 'subsystem == "com.ceyhununlu.clipboardx.dev"'`. (`make dev-logs` streams until interrupted — for a person at a terminal, not for an agent.) |
| Stop | `make dev-stop` |
| Start from empty history and default preferences | `make dev-reset` |

Without `-dismissedAccessibilityPrompt YES` a first launch shows a modal
Accessibility alert that covers the popup and waits for a click.

What the log shows after a launch (category in brackets):

- `[app] ClipboardX <version> started with <n> items` — startup finished
- `[hotkeys] Registered ⌃⇧⌘V for openHistory` — one line per global shortcut;
  `Could not register …` when one failed
- `[permissions] Accessibility trusted: true|false` — whether auto-paste can work

In zsh, write `/usr/bin/log`: plain `log` is a shell builtin.

History for the dev copy is in `~/Library/Application Support/ClipboardX Dev/`
(`history.json` plus `blobs/`). To see rows in the popup, copy some text while
the dev copy runs — it records the real clipboard.

## Driving the UI with real clicks and keys

UI-automation tools only see apps that have a Dock icon, and the popup
cannot be opened by a tool that drives one app (it needs a global hotkey).
Two debug-build-only aids cover that:

- `-showsInDock YES` in `ARGS` gives the dev copy a Dock icon and a visible
  menu bar, so it can be granted to and driven by the automation tool.
- A **Debug** menu (Open History, Paste Latest as Plain Text, Open Settings)
  runs exactly what the hotkeys and the status menu run.

The popup closes whenever the dev copy stops being the active app, which a
background automation tool causes after each menu press. To keep it open,
launch with `-showHistoryOnLaunch YES` and `OPEN_FLAGS=-g`, then send keys to
the popup window.

Choosing an item writes to the real clipboard and pastes into whichever app
was frontmost. Do that only into a test document you opened yourself.

## Paste reliability

```bash
make paste-test                      # popup → pick → paste, 20 times, into TextEdit
make paste-test TARGET=terminal      # into a Terminal window that only records input
make paste-test MODE=plainHotkey     # the "paste latest as plain text" shortcut
make paste-test ROUTE=session N=40   # the other keystroke route, 40 times
```

Runs `PasteStressScenario` (debug builds): the dev copy opens its popup, picks
a row with key events posted into its own queue, and pastes; the script then
compares what should have arrived with what did. It reports double and missing
pastes by step.

It needs the dev copy to hold Accessibility permission, which only the user
can give, and which **every rebuild invalidates** (the dev copy is ad-hoc
signed). So: finish your code changes, `make dev`, ask the user to enable
"ClipboardX Dev" under System Settings › Privacy & Security › Accessibility,
then run the tests without rebuilding. The script never rebuilds.

While it runs it takes over the screen (the target app comes forward and the
popup flashes about once a second). Before every step it checks that the
target is still in front and stops the run otherwise. It replaces the dev
copy's history with five test items, and puts the clipboard back when the run
finishes (a run cut short leaves the last test token on it).

## Update rehearsal

```bash
make update-rehearsal                # this working tree updating itself
make update-rehearsal FROM=v1.1.0    # a released version updating to this tree
```

Builds a throwaway app with its own bundle id, installs an old version in a
temp folder, publishes a new one through a feed served from this machine with
the real `ci-generate-appcast.sh`, and waits for the installed copy to become
the new version. Needs no permissions and no interaction; a menu bar icon
appears for a few seconds. It cannot exercise Developer ID signing,
notarization or GitHub hosting — say so when you report.

## What this cannot show

- **Key presses and clicks without screen-control access.** Only the user can
  approve that access. Without it, cover keyboard behaviour with
  `PanelKeyRoutingTests` (synthesized key events) and ask the user to press
  the keys — do not report a keyboard interaction as verified in the real app
  when only the unit test ran.
- **Auto-paste without an Accessibility grant.** Only the user can grant it,
  and a rebuild invalidates it (see "Paste reliability"). With a local Apple
  Development certificate, `IDENTITY=auto DEV=1 Scripts/build-app.sh` gives a
  signature that survives rebuilds. Do not try to grant it yourself.
- **Login item.** Toggling "Open at login" would register a real login item —
  leave it alone.
- **The real release pipeline.** Signing secrets, notarization and the
  published feed exist only in GitHub Actions.

Say plainly in your report which of these you could not verify.
