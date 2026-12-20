#!/bin/bash
#
# Runtime smoke test: builds and launches the side-by-side dev copy and checks
# that it really starts, shows the history popup, and shows Settings when the
# app is opened a second time. Unit tests cannot catch a crash at launch or a
# window that never appears; this can.
#
# Needs no Accessibility or Screen Recording permission: it only looks at the
# window list and the unified log. It never touches an installed ClipboardX,
# its preferences or its history.
#
# Side effect: the popup and the Settings window appear on screen for a few
# seconds. Run it after changing launch, window or popup code — not on every
# edit (use `make check` for that).
#
# Usage: Scripts/smoke.sh     (or: make smoke)
# Exit status: 0 when every check passes, 1 otherwise.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEV_NAME="ClipboardX Dev"
DEV_APP="$ROOT/build/$DEV_NAME.app"
SUBSYSTEM="com.ceyhununlu.clipboardx.dev"
BUILD_LOG="$(mktemp -t clipboardx-smoke)"

stop_dev() { pkill -x "$DEV_NAME" 2>/dev/null || true; }

fail() {
  echo "SMOKE FAILED — $1"
  shift
  for line in "$@"; do echo "  $line"; done
  stop_dev
  exit 1
}

# Lines like "layer=101 size=420x532" for every on-screen window of the dev copy.
dev_windows() {
  osascript -l JavaScript - "$DEV_NAME" <<'JXA' 2>/dev/null
ObjC.import('CoreGraphics');
function run(argv) {
  const all = ObjC.deepUnwrap(ObjC.castRefToObject(
    $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0)));
  return all
    .filter(w => w.kCGWindowOwnerName === argv[0])
    .map(w => `layer=${w.kCGWindowLayer} size=${Math.round(w.kCGWindowBounds.Width)}x${Math.round(w.kCGWindowBounds.Height)}`)
    .join("\n");
}
JXA
}

# Polls until a window matching the pattern shows up (5 s at most).
wait_for_window() {
  local pattern="$1"
  for _ in $(seq 1 25); do
    if dev_windows | grep -qE "$pattern"; then return 0; fi
    sleep 0.2
  done
  return 1
}

if ! DEV=1 "$ROOT/Scripts/build-app.sh" >"$BUILD_LOG" 2>&1; then
  fail "the dev build failed" "$(tail -n 5 "$BUILD_LOG")" "full log: $BUILD_LOG"
fi
rm -f "$BUILD_LOG"

stop_dev
sleep 0.5
START="$(date '+%Y-%m-%d %H:%M:%S')"

# -g keeps the launch in the background. The arguments are read for this run
# only and never saved: open the popup immediately, and skip the first-run
# Accessibility alert, which is modal and would otherwise cover everything.
open -g "$DEV_APP" --args -showHistoryOnLaunch YES -dismissedAccessibilityPrompt YES \
  || fail "could not launch $DEV_APP"

# The popup is a 420-point-wide panel above normal windows.
wait_for_window 'layer=[1-9][0-9]* size=420x' \
  || fail "the history popup never appeared" "windows seen: $(dev_windows | tr '\n' ' ')"
POPUP="$(dev_windows | grep -E 'size=420x' | head -1)"

pgrep -x "$DEV_NAME" >/dev/null || fail "the app exited right after launch"

# Opening a running app again must bring up Settings (the only way back in
# when the menu bar icon is hidden).
open -g "$DEV_APP" || fail "could not reopen $DEV_APP"
wait_for_window 'layer=0 size=520x' \
  || fail "Settings did not open when the app was opened again" "windows seen: $(dev_windows | tr '\n' ' ')"

pgrep -x "$DEV_NAME" >/dev/null || fail "the app crashed while opening Settings"

STARTED="$(/usr/bin/log show --start "$START" --info --style compact \
  --predicate "subsystem == \"$SUBSYSTEM\" AND category == \"app\"" 2>/dev/null \
  | grep -c 'started with' || true)"
[[ "${STARTED:-0}" -ge 1 ]] || fail "no startup line in the log (subsystem $SUBSYSTEM)"

stop_dev
echo "OK — dev copy launched, popup shown (${POPUP}), Settings opens on reopen"
