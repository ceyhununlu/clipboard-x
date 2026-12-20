#!/bin/bash
#
# Update rehearsal: proves, on this Mac, that an installed copy really finds,
# verifies, installs and runs a newer release — the whole Sparkle path, driven
# by the same scripts the release workflow uses.
#
# It builds a throwaway app ("ClipboardX UpdateTest", its own bundle id,
# preferences and history folder), installs an OLD version of it into a temp
# folder, publishes a NEW version through a feed served from this machine,
# launches the old one and waits for it to become the new one.
#
# Usage:
#   Scripts/update-rehearsal.sh            old = this working tree
#   Scripts/update-rehearsal.sh v1.1.0     old = that released tag's sources
#
# The second form answers "will the copies people already have installed pick
# up the next release?": the old app is the released code, with its released
# Sparkle version, and only its identity and feed address swapped for the
# test's.
#
# What a rehearsal cannot show: Developer ID signing, notarization and
# GitHub's hosting. Those are checked by the release workflow itself; here the
# builds are ad-hoc signed and the feed is local. The update's EdDSA signature
# — the part Sparkle refuses to install without — is real, made with a
# throwaway key by the same sign_update tool.
#
# Nothing here touches an installed ClipboardX, its preferences or history.
# Exit status: 0 when the installed test copy ends up on the new version.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FROM="${1:-current}"

NAME="ClipboardX UpdateTest"
BUNDLE_ID="com.ceyhununlu.clipboardx.updatetest"
OLD_VERSION="9.0.1"; OLD_BUILD="901"
NEW_VERSION="9.0.2"; NEW_BUILD="902"

WORK="$(mktemp -d -t clipboardx-update-rehearsal)"
INSTALLED="$WORK/installed/$NAME.app"
FEED_DIR="$WORK/feed"
HTTP_LOG="$WORK/http.log"
HTTP_PID=""
WORKTREE=""
mkdir -p "$WORK/installed" "$FEED_DIR"

log() { printf '==> %s\n' "$1"; }

# Stops only what this script started, and removes only the test copy's data.
cleanup() {
  pkill -f "$INSTALLED/Contents/MacOS/" 2>/dev/null || true
  if [[ -n "$HTTP_PID" ]]; then
    kill "$HTTP_PID" 2>/dev/null || true
    wait "$HTTP_PID" 2>/dev/null || true
  fi
  [[ -n "$WORKTREE" ]] && git -C "$ROOT" worktree remove --force "$WORKTREE" >/dev/null 2>&1 || true
  defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
  rm -rf "$HOME/Library/Application Support/$NAME" "$HOME/Library/Caches/$BUNDLE_ID" \
    "$HOME/Library/HTTPStorages/$BUNDLE_ID" 2>/dev/null || true
  if [[ "${KEEP_WORK:-0}" != "1" ]]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT

fail() {
  echo "UPDATE REHEARSAL FAILED — $1"
  shift
  for line in "$@"; do echo "  $line"; done
  [[ -f "$HTTP_LOG" ]] && { echo "  feed requests seen:"; sed 's/^/    /' "$HTTP_LOG" | grep -E 'GET|code' | tail -6; }
  exit 1
}

bundle_build() { /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$1/Contents/Info.plist" 2>/dev/null; }
is_running() { pgrep -f "$INSTALLED/Contents/MacOS/" >/dev/null; }

# --- A throwaway signing key -------------------------------------------------
# The same kind of key as the real SPARKLE_PRIVATE_KEY, generated in memory and
# never stored in the Keychain.
KEYS="$(swift - <<'SWIFT' 2>/dev/null
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
print(key.rawRepresentation.base64EncodedString())
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
)"
PRIVATE_KEY="$(sed -n 1p <<<"$KEYS")"
PUBLIC_KEY="$(sed -n 2p <<<"$KEYS")"
[[ -n "$PRIVATE_KEY" && -n "$PUBLIC_KEY" ]] || fail "could not generate a test signing key"

PORT="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
FEED_URL="http://127.0.0.1:$PORT/appcast.xml"

build_from_working_tree() {
  local version="$1" build="$2" out="$3"
  DEV=1 DEV_NAME="$NAME" DEV_BUNDLE_ID="$BUNDLE_ID" OUT_DIR="$out" \
    CONFIGURATION=release UNIVERSAL=0 VERSION="$version" BUILD_NUMBER="$build" \
    SU_FEED_URL="$FEED_URL" SU_PUBLIC_ED_KEY="$PUBLIC_KEY" \
    "$ROOT/Scripts/build-app.sh" >"$WORK/build-$build.log" 2>&1
}

# --- The new version: always this working tree --------------------------------
log "Building the new version ($NEW_VERSION, build $NEW_BUILD) from the working tree"
build_from_working_tree "$NEW_VERSION" "$NEW_BUILD" "$WORK/new" \
  || fail "the new version did not build" "$(tail -n 5 "$WORK/build-$NEW_BUILD.log")"
NEW_APP="$WORK/new/$NAME.app"

# --- The old version -----------------------------------------------------------
if [[ "$FROM" == "current" ]]; then
  log "Building the old version ($OLD_VERSION, build $OLD_BUILD) from the working tree"
  build_from_working_tree "$OLD_VERSION" "$OLD_BUILD" "$WORK/old" \
    || fail "the old version did not build" "$(tail -n 5 "$WORK/build-$OLD_BUILD.log")"
  ditto "$WORK/old/$NAME.app" "$INSTALLED"
  HOW="installs by itself while running"
else
  git -C "$ROOT" rev-parse -q --verify "refs/tags/$FROM" >/dev/null || fail "no such tag: $FROM"
  log "Building the old version from the released sources at $FROM"
  WORKTREE="$WORK/src"
  git -C "$ROOT" worktree add --detach "$WORKTREE" "$FROM" >/dev/null 2>&1 || fail "could not check out $FROM"

  # The released code keeps its history in the REAL folder. Point it at the
  # test folder at compile time, and refuse to go on unless that took effect:
  # an old build must never be able to open the user's actual history.
  sed -i '' "s/static let directoryName = \"ClipboardX\"/static let directoryName = \"$NAME\"/" \
    "$WORKTREE/Sources/ClipboardCore/AppPaths.swift"
  grep -q "directoryName = \"$NAME\"" "$WORKTREE/Sources/ClipboardCore/AppPaths.swift" \
    || fail "could not redirect the old version's storage folder; not building it"

  (cd "$WORKTREE" && UNIVERSAL=0 VERSION="$OLD_VERSION" BUILD_NUMBER="$OLD_BUILD" Scripts/build-app.sh) \
    >"$WORK/build-$OLD_BUILD.log" 2>&1 \
    || fail "the $FROM sources did not build" "$(tail -n 5 "$WORK/build-$OLD_BUILD.log")"

  ditto "$WORKTREE/build/ClipboardX.app" "$INSTALLED"
  PLIST="$INSTALLED/Contents/Info.plist"
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier $BUNDLE_ID" \
    -c "Set :CFBundleName $NAME" \
    -c "Set :CFBundleDisplayName $NAME" \
    -c "Set :SUFeedURL $FEED_URL" \
    -c "Set :SUPublicEDKey $PUBLIC_KEY" \
    -c "Add :NSAppTransportSecurity dict" \
    -c "Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true" \
    "$PLIST" >/dev/null || fail "could not give the old version its test identity"
  codesign --force --deep --sign - "$INSTALLED" >/dev/null 2>&1 || fail "could not re-sign the old version"
  HOW="installs when the app quits (released versions have no self-install)"
  # Released versions know nothing of the dev shortcuts; keep ⇧⌘V free for a
  # real installed copy.
  defaults write "$BUNDLE_ID" openHistoryHotkey -data "$(printf '%s' '{"keyCode":9,"modifiers":13}' | xxd -p | tr -d '\n')"
  defaults write "$BUNDLE_ID" pastePlainTextHotkey -data "$(printf '%s' '{"keyCode":9,"modifiers":11}' | xxd -p | tr -d '\n')"
fi
[[ "$(bundle_build "$INSTALLED")" == "$OLD_BUILD" ]] || fail "the installed test copy is not build $OLD_BUILD"
OLD_SPARKLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$INSTALLED/Contents/Frameworks/Sparkle.framework/Versions/Current/Resources/Info.plist" 2>/dev/null)"
NEW_SPARKLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$NEW_APP/Contents/Frameworks/Sparkle.framework/Versions/Current/Resources/Info.plist" 2>/dev/null)"

# --- Publish the new version exactly as the release workflow does --------------
log "Packaging and signing the update"
DMG="$FEED_DIR/ClipboardX-$NEW_VERSION-macos-universal.dmg"
mkdir -p "$WORK/stage"
ditto "$NEW_APP" "$WORK/stage/$NAME.app"
ln -s /Applications "$WORK/stage/Applications"
hdiutil create -volname "$NAME" -srcfolder "$WORK/stage" -format UDZO -ov "$DMG" >/dev/null 2>&1 \
  || fail "could not create the disk image"

SPARKLE_PRIVATE_KEY="$PRIVATE_KEY" VERSION="$NEW_VERSION" BUILD_NUMBER="$NEW_BUILD" \
  DMG_PATH="$DMG" OUT_APPCAST="$FEED_DIR/appcast.xml" APP_PATH="$NEW_APP" \
  DOWNLOAD_BASE_URL="http://127.0.0.1:$PORT" PREVIOUS_APPCAST_URL="" RUNNER_TEMP="$WORK" \
  "$ROOT/Scripts/ci-generate-appcast.sh" >"$WORK/appcast.log" 2>&1 \
  || fail "the appcast script failed" "$(tail -n 5 "$WORK/appcast.log")"

# Check the signature the way Sparkle will: against the public key in the app.
SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$FEED_DIR/appcast.xml" | head -1)"
VERIFIED="$(PUBLIC_KEY="$PUBLIC_KEY" SIGNATURE="$SIGNATURE" DMG="$DMG" swift - <<'SWIFT' 2>/dev/null
import CryptoKit
import Foundation
let env = ProcessInfo.processInfo.environment
guard let keyData = Data(base64Encoded: env["PUBLIC_KEY"] ?? ""),
      let signature = Data(base64Encoded: env["SIGNATURE"] ?? ""),
      let archive = FileManager.default.contents(atPath: env["DMG"] ?? ""),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData)
else { print("unreadable"); exit(0) }
print(key.isValidSignature(signature, for: archive) ? "valid" : "INVALID")
SWIFT
)"
[[ "$VERIFIED" == "valid" ]] || fail "the appcast's EdDSA signature does not verify against the app's public key ($VERIFIED)"

python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$FEED_DIR" >"$HTTP_LOG" 2>&1 &
HTTP_PID=$!
sleep 1
curl -fsS "$FEED_URL" >/dev/null || fail "the local feed is not reachable"

# --- Run the old version and wait for it to update ----------------------------
# An old last-check date makes Sparkle check at launch instead of in an hour.
defaults write "$BUNDLE_ID" SULastCheckTime -date "2020-01-01 00:00:00 +0000"
defaults write "$BUNDLE_ID" SUHasLaunchedBefore -bool YES
# Keep the first-run Accessibility alert from covering the screen.
defaults write "$BUNDLE_ID" dismissedAccessibilityPrompt -bool YES

log "Launching the installed copy (build $OLD_BUILD, Sparkle $OLD_SPARKLE) and waiting for it to update"
START=$SECONDS
open -g "$INSTALLED" || fail "could not launch the installed test copy"

wait_for() { # wait_for <seconds> <command...>
  local limit="$1"; shift
  for _ in $(seq 1 "$limit"); do "$@" && return 0; sleep 1; done
  return 1
}
feed_fetched() { grep -q 'GET /appcast.xml' "$HTTP_LOG"; }
dmg_fetched() { grep -q "GET /$(basename "$DMG")" "$HTTP_LOG"; }
updated_on_disk() { [[ "$(bundle_build "$INSTALLED")" == "$NEW_BUILD" ]]; }

wait_for 60 feed_fetched || fail "the app never asked for the feed"
wait_for 60 dmg_fetched || fail "the app read the feed but never downloaded the update"

if [[ "$FROM" != "current" ]]; then
  # A released version stages the update and waits for the app to quit.
  sleep 15
  updated_on_disk && fail "the old version installed before quitting, which was not expected"
  log "Quitting the old version so the staged update installs"
  pkill -f "$INSTALLED/Contents/MacOS/" || fail "the old version was not running any more"
  wait_for 60 updated_on_disk || fail "the staged update was not installed after the app quit"
  open -g "$INSTALLED" || fail "could not launch the updated copy"
else
  wait_for 90 updated_on_disk || fail "the update was downloaded but never installed"
fi

wait_for 30 is_running || fail "the updated copy is not running"
sleep 2
is_running || fail "the updated copy exited right after launch"
RUNNING_VERSION="$(/usr/bin/log show --last 40s --info --style compact \
  --predicate "subsystem == \"$BUNDLE_ID\" AND category == \"app\"" 2>/dev/null \
  | sed -n 's/.*ClipboardX \([0-9.]*\) started.*/\1/p' | tail -1)"
[[ "$RUNNING_VERSION" == "$NEW_VERSION" ]] \
  || fail "expected the running copy to report $NEW_VERSION, got '${RUNNING_VERSION:-nothing}'"

echo "OK — $FROM: $OLD_VERSION ($OLD_BUILD, Sparkle $OLD_SPARKLE) → $NEW_VERSION ($NEW_BUILD, Sparkle $NEW_SPARKLE) in $((SECONDS - START))s;" \
  "feed read, update downloaded, signature valid, $HOW, new version running"
