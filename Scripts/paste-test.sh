#!/bin/bash
#
# Paste reliability test: makes the dev copy open its popup, pick an item with
# the keyboard and paste it, many times in a row, into a real target app, then
# compares what was supposed to be pasted with what actually arrived. A double
# paste or a missing paste shows up as a count that does not match.
#
# Usage:
#   Scripts/paste-test.sh [target] [mode] [route] [iterations]
#     target      textedit (default) | terminal
#     mode        popup (default)    | plainHotkey   ("paste latest as plain text")
#     route       targetProcess (default) | session  (how ⌘V is sent)
#     iterations  default 20
#
# Requirements:
#   - "ClipboardX Dev" must already be built (`make dev`) and must hold
#     Accessibility permission (System Settings › Privacy & Security ›
#     Accessibility). The dev copy is ad-hoc signed, so EVERY rebuild
#     invalidates that permission; this script therefore never rebuilds.
#
# What it does to your screen: brings the target app to the front, and for
# roughly a second per iteration flashes the popup and pastes a short token
# ("P0;" … "P4;"). Leave the keyboard and mouse alone while it runs. Before
# every step the dev copy checks that the target app is still in front and
# stops the run if it is not, so the remaining pastes cannot go elsewhere.
#
# It replaces the dev copy's history with the five test items. Your clipboard
# is put back when the run finishes; if the run is cut short (no result in
# time), the clipboard is left holding the last test token. It never touches
# an installed ClipboardX — though an installed copy will, as usual, record
# the test tokens it sees on the clipboard.
#
# Exit status: 0 when every paste arrived exactly once, 1 otherwise.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-textedit}"
MODE="${2:-popup}"
ROUTE="${3:-targetProcess}"
ITERATIONS="${4:-20}"

DEV_NAME="ClipboardX Dev"
DEV_APP="$ROOT/build/$DEV_NAME.app"
SUPPORT="$HOME/Library/Application Support/$DEV_NAME"
RESULT="$SUPPORT/paste-stress.json"
WORK="$(mktemp -d -t clipboardx-paste-test)"

fail() { echo "PASTE TEST FAILED — $1"; exit 1; }

[[ -d "$DEV_APP" ]] || fail "missing $DEV_APP — run 'make dev' first, then grant it Accessibility"

case "$TARGET" in
  textedit) TARGET_BUNDLE="com.apple.TextEdit" ;;
  terminal) TARGET_BUNDLE="com.apple.Terminal" ;;
  *) fail "unknown target '$TARGET' (textedit | terminal)" ;;
esac

pkill -x "$DEV_NAME" 2>/dev/null || true
sleep 0.5

# Five known items, newest first. A trailing ';' instead of a newline: if a
# paste ever landed in the wrong place it would sit there harmlessly instead
# of being run or sent.
python3 - "$SUPPORT" <<'PY'
import datetime, hashlib, json, pathlib, sys, uuid
root = pathlib.Path(sys.argv[1]); blobs = root / "blobs"; blobs.mkdir(parents=True, exist_ok=True)
now = datetime.datetime.now(datetime.timezone.utc); items = []
for n in range(5):
    text = f"P{n};"; data = text.encode()
    name = hashlib.sha256(b"blob" + data).hexdigest() + ".txt"
    (blobs / name).write_bytes(data)
    items.append({"id": str(uuid.uuid4()).upper(),
                  "createdAt": (now - datetime.timedelta(minutes=n + 1)).strftime("%Y-%m-%dT%H:%M:%SZ"),
                  "kind": "text", "isPinned": False,
                  "fingerprint": hashlib.sha256(b"text" + data).hexdigest(),
                  "previewText": text, "searchText": text.lower(), "byteCount": len(data), "textBlob": name})
(root / "history.json").write_text(json.dumps({"schemaVersion": 1, "items": items}))
PY
rm -f "$RESULT"

# Bring up a fresh, empty place to paste into.
ARRIVED=""
case "$TARGET" in
  textedit)
    : >"$WORK/paste-target.txt"
    open -a TextEdit "$WORK/paste-target.txt" || fail "could not open TextEdit"
    ;;
  terminal)
    # A window that runs `cat`, not a shell: pasted text is written to a file
    # and can never be executed. -icanon delivers bytes without waiting for Return.
    ARRIVED="$WORK/terminal-received.txt"
    cat >"$WORK/paste-target.command" <<EOF
#!/bin/bash
clear
echo "ClipboardX paste test — this window only records what is pasted into it."
stty -icanon
echo \$\$ >"$WORK/target.pid"
exec cat >"$ARRIVED"
EOF
    chmod +x "$WORK/paste-target.command"
    : >"$ARRIVED"
    open -a Terminal "$WORK/paste-target.command" || fail "could not open Terminal"
    ;;
esac
sleep 2

open -g "$DEV_APP" --args \
  -debugScenario "$MODE" -debugIterations "$ITERATIONS" \
  -debugTargetBundle "$TARGET_BUNDLE" -debugPasteRoute "$ROUTE" \
  -dismissedAccessibilityPrompt YES || fail "could not launch the dev copy"

# About a second per iteration, plus start-up; give it generous room.
for _ in $(seq 1 $((ITERATIONS * 3 + 20))); do
  [[ -f "$RESULT" ]] && break
  sleep 1
done
[[ -f "$RESULT" ]] || { pkill -x "$DEV_NAME" 2>/dev/null; fail "the dev copy produced no result (is it still running? does it have Accessibility?)"; }
sleep 0.5
pkill -x "$DEV_NAME" 2>/dev/null || true

# The Terminal target is a `cat` this script started; stop exactly that process.
if [[ -n "$ARRIVED" && -f "$WORK/target.pid" ]]; then
  kill "$(cat "$WORK/target.pid")" 2>/dev/null || true
fi

python3 - "$RESULT" "$ARRIVED" <<'PY'
import collections, json, re, sys
report = json.load(open(sys.argv[1]))
steps = report["steps"]
expected = [s["expected"] for s in steps]
outcomes = collections.Counter(s["outcome"] for s in steps)
if sys.argv[2]:
    arrived = re.findall(r"P[0-9];", open(sys.argv[2], errors="replace").read())
    source = "bytes received by the Terminal window"
else:
    arrived = report.get("targetTokens")
    source = "text found in the target's focused field"

print(f"target={report['target']} mode={report['mode']} route={report['route']} steps={len(steps)}")
print("outcomes: " + ", ".join(f"{k} x{v}" for k, v in sorted(outcomes.items())))
times = sorted(s["milliseconds"] for s in steps)
if times:
    print(f"time from Return to keystroke: median {times[len(times)//2]} ms, max {times[-1]} ms")
ok = True
if report.get("aborted"):
    print("ABORTED: " + report["aborted"]); ok = False
if arrived is None:
    print("could not read what arrived in the target"); ok = False
else:
    print(f"expected {len(expected)} pastes, {len(arrived)} arrived ({source})")
    if arrived != expected:
        ok = False
        # Walk both sequences to say what went wrong, not just that it did.
        i = j = 0; doubles = missing = 0
        while i < len(expected) or j < len(arrived):
            if i < len(expected) and j < len(arrived) and expected[i] == arrived[j]:
                i += 1; j += 1
            elif j < len(arrived) and i > 0 and arrived[j] == expected[i - 1]:
                doubles += 1; print(f"  step {i - 1}: {arrived[j]} arrived twice"); j += 1
            elif i < len(expected):
                missing += 1; print(f"  step {i}: {expected[i]} never arrived (outcome: {steps[i]['outcome']})"); i += 1
            else:
                print(f"  unexpected extra {arrived[j]}"); j += 1
        print(f"double pastes: {doubles}, missing pastes: {missing}")
if any(k != "pasted" for k in outcomes):
    ok = False
print("PASTE TEST OK — every paste arrived exactly once" if ok else "PASTE TEST FAILED")
sys.exit(0 if ok else 1)
PY
