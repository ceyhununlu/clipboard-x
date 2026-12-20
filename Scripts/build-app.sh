#!/bin/bash
#
# Assembles build/ClipboardX.app from the SwiftPM executable + Sparkle.framework.
#
# Environment:
#   CONFIGURATION  debug | release            (default: release)
#   UNIVERSAL      1 to build arm64 + x86_64  (default: 1, falls back to native)
#   IDENTITY       codesign identity:
#                    unset or "-"  → ad-hoc (default for local / unsigned CI)
#                    auto          → first valid Apple Development identity
#                    <name>        → exact identity (CI uses Developer ID Application)
#   VERSION        marketing version          (default: from .release-please-manifest.json)
#   BUILD_NUMBER   bundle version             (default: 1)
#   ENTITLEMENTS   path to entitlements plist (optional; used with real identities)
#   DEV            1 to build "ClipboardX Dev.app": a side-by-side development
#                  copy with its own bundle id, preferences, storage folder and
#                  no auto-updater, so it can run next to an installed release
#                  without sharing anything. Defaults to a native debug build.
#   OUT_DIR        where the bundle is assembled (default: <repo>/build)
#   REQUIRE_UNIVERSAL  1 to fail instead of falling back to a single-arch
#                  binary when the other slice cannot be built (CI sets this,
#                  so a release is never published as "universal" when it isn't).
#
# For Scripts/update-rehearsal.sh only (all require DEV=1):
#   DEV_NAME / DEV_BUNDLE_ID          a differently named throwaway copy
#   SU_FEED_URL / SU_PUBLIC_ED_KEY    give that copy an updater pointed at a
#                                     local test feed with a throwaway key
#
# Certificates are NEVER read from the repo. CI imports them from GitHub secrets
# into a temporary keychain before invoking this script with IDENTITY set.

set -euo pipefail

# APP_NAME is the SwiftPM product; DISPLAY_NAME is the bundle the user sees.
APP_NAME="ClipboardX"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEV="${DEV:-0}"
if [[ "$DEV" == "1" ]]; then
  DISPLAY_NAME="${DEV_NAME:-ClipboardX Dev}"
  BUNDLE_ID="${DEV_BUNDLE_ID:-com.ceyhununlu.clipboardx.dev}"
  CONFIGURATION="${CONFIGURATION:-debug}"
  UNIVERSAL="${UNIVERSAL:-0}"
else
  DISPLAY_NAME="$APP_NAME"
  BUNDLE_ID="com.ceyhununlu.clipboardx"
  CONFIGURATION="${CONFIGURATION:-release}"
  UNIVERSAL="${UNIVERSAL:-1}"
fi
REQUIRE_UNIVERSAL="${REQUIRE_UNIVERSAL:-0}"
# Release Please owns the version; reading it keeps local builds honest.
MANIFEST_VERSION="$(sed -n 's/.*"\.": *"\([^"]*\)".*/\1/p' "$ROOT/.release-please-manifest.json" 2>/dev/null || true)"
VERSION="${VERSION:-${MANIFEST_VERSION:-0.0.0}}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
DEPLOYMENT_TARGET="15.0"
RELEASE_FEED_URL="https://github.com/ceyhununlu/clipboard-x/releases/latest/download/appcast.xml"
RELEASE_PUBLIC_ED_KEY="856Nep5BQKkM2FvuT8qc2qPrX1ZL5Jj12dZPUg7C2eA="
if [[ "$DEV" == "1" ]]; then
  # A dev copy has no updater unless a test feed is supplied; it must never
  # follow the real feed, or a release would replace it.
  SU_FEED_URL="${SU_FEED_URL:-}"
  SU_PUBLIC_ED_KEY="${SU_PUBLIC_ED_KEY:-}"
else
  # A release always uses the real feed and key, whatever the environment says.
  SU_FEED_URL="$RELEASE_FEED_URL"
  SU_PUBLIC_ED_KEY="$RELEASE_PUBLIC_ED_KEY"
fi

pick_identity() {
  local requested="${IDENTITY:--}"
  case "$requested" in
    -|"")
      printf '%s\n' "-"
      return
      ;;
    auto)
      local line name
      while IFS= read -r line; do
        [[ "$line" == *CSSMERR_* || "$line" == *REVOKED* ]] && continue
        name="$(sed -n 's/.*"\(Apple Development: .*\)".*/\1/p' <<<"$line")"
        if [[ -n "$name" ]]; then
          printf '%s\n' "$name"
          return
        fi
      done < <(security find-identity -v -p codesigning 2>/dev/null || true)
      printf '%s\n' "-"
      return
      ;;
    *)
      printf '%s\n' "$requested"
      return
      ;;
  esac
}

IDENTITY="$(pick_identity)"

OUT="${OUT_DIR:-$ROOT/build}"
APP="$OUT/$DISPLAY_NAME.app"
CONTENTS="$APP/Contents"
ENTITLEMENTS="${ENTITLEMENTS:-$ROOT/Resources/ClipboardX.entitlements}"

log() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$1" >&2; }

SLICE_DIR="$OUT/slices"
rm -rf "$SLICE_DIR"
mkdir -p "$SLICE_DIR"

# Builds one architecture and copies its binary to $SLICE_DIR/<arch>.
#
# The copy is what makes a universal build possible on every toolchain: older
# SwiftPM writes each triple to its own .build/<triple>/ directory, but newer
# ones put every triple in the same products directory, so the second build
# overwrites the first before lipo can combine them.
build_slice() {
  local arch="$1"
  local triple="$arch-apple-macosx$DEPLOYMENT_TARGET"
  local log_file="$SLICE_DIR/build-$arch.log"
  local bin_dir
  if ! swift build \
    --package-path "$ROOT" \
    --configuration "$CONFIGURATION" \
    --triple "$triple" \
    --product "$APP_NAME" >"$log_file" 2>&1; then
    return 1
  fi
  bin_dir="$(
    swift build \
      --package-path "$ROOT" \
      --configuration "$CONFIGURATION" \
      --triple "$triple" \
      --show-bin-path 2>>"$log_file"
  )" || return 1
  cp "$bin_dir/$APP_NAME" "$SLICE_DIR/$arch" || return 1
  # A slice that is not the architecture it claims would make lipo fail later
  # with a far less obvious message.
  [[ "$(lipo -archs "$SLICE_DIR/$arch" 2>/dev/null)" == "$arch" ]]
}

slice_failed() {
  local arch="$1"
  echo "error: could not build the $arch slice. Last lines of the build log:" >&2
  tail -n 20 "$SLICE_DIR/build-$arch.log" >&2 || true
}

log "Building $DISPLAY_NAME ($CONFIGURATION)"
NATIVE_ARCH="$(uname -m)"
if ! build_slice "$NATIVE_ARCH"; then
  slice_failed "$NATIVE_ARCH"
  exit 1
fi
SLICES=("$SLICE_DIR/$NATIVE_ARCH")

if [[ "$UNIVERSAL" == "1" ]]; then
  if [[ "$NATIVE_ARCH" == "arm64" ]]; then
    OTHER_ARCH="x86_64"
  else
    OTHER_ARCH="arm64"
  fi
  log "Building $OTHER_ARCH slice"
  if build_slice "$OTHER_ARCH"; then
    SLICES+=("$SLICE_DIR/$OTHER_ARCH")
  elif [[ "$REQUIRE_UNIVERSAL" == "1" ]]; then
    slice_failed "$OTHER_ARCH"
    echo "       REQUIRE_UNIVERSAL=1, so not falling back to a $NATIVE_ARCH-only binary." >&2
    exit 1
  else
    warn "Could not build the $OTHER_ARCH slice; shipping a $NATIVE_ARCH-only binary."
  fi
fi

log "Assembling bundle"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources" "$CONTENTS/Frameworks"

# The executable carries the bundle's name, so the dev copy is a distinct
# process: `pkill -x ClipboardX` never touches "ClipboardX Dev" or vice versa.
EXECUTABLE="$CONTENTS/MacOS/$DISPLAY_NAME"
if [[ ${#SLICES[@]} -gt 1 ]]; then
  lipo -create "${SLICES[@]}" -output "$EXECUTABLE"
else
  cp "${SLICES[0]}" "$EXECUTABLE"
fi
chmod +x "$EXECUTABLE"
rm -rf "$SLICE_DIR"

# Embed Sparkle (SPM binary XCFramework → universal macOS slice).
SPARKLE_SRC="$(
  find "$ROOT/.build" -path '*/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework' -type d 2>/dev/null | head -1
)"
if [[ -z "$SPARKLE_SRC" ]]; then
  SPARKLE_SRC="$(find "$ROOT/.build" -path "*/$CONFIGURATION/Sparkle.framework" -type d 2>/dev/null | head -1)"
fi
if [[ -z "$SPARKLE_SRC" ]]; then
  echo "error: Sparkle.framework not found under .build — did swift build run?" >&2
  exit 1
fi
log "Embedding Sparkle from $SPARKLE_SRC"
ditto "$SPARKLE_SRC" "$CONTENTS/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$EXECUTABLE" 2>/dev/null || true

log "Rendering icon"
swift "$ROOT/Scripts/make-icon.swift" "$OUT/AppIcon.iconset" >/dev/null
iconutil --convert icns "$OUT/AppIcon.iconset" --output "$CONTENTS/Resources/AppIcon.icns"
rm -rf "$OUT/AppIcon.iconset"

UPDATER_PLIST_KEYS="	<key>SUFeedURL</key>
	<string>$SU_FEED_URL</string>
	<key>SUPublicEDKey</key>
	<string>$SU_PUBLIC_ED_KEY</string>
	<key>SUEnableAutomaticChecks</key>
	<true/>
	<key>SUAutomaticallyUpdate</key>
	<true/>
	<key>SUScheduledCheckInterval</key>
	<integer>3600</integer>"

if [[ "$DEV" == "1" ]]; then
  # Its history lives in its own Application Support folder. No SUFeedURL
  # means the app starts no updater, so a dev copy is never replaced by a
  # release.
  EXTRA_PLIST_KEYS="	<key>ClipboardXStorageDirectory</key>
	<string>$DISPLAY_NAME</string>"
  if [[ -n "$SU_FEED_URL" && -n "$SU_PUBLIC_ED_KEY" ]]; then
    EXTRA_PLIST_KEYS+="
$UPDATER_PLIST_KEYS"
    if [[ "$SU_FEED_URL" == http://* ]]; then
      # The rehearsal serves its feed from this machine over plain HTTP.
      EXTRA_PLIST_KEYS+="
	<key>NSAppTransportSecurity</key>
	<dict>
		<key>NSAllowsArbitraryLoads</key>
		<true/>
	</dict>"
    fi
  fi
else
  EXTRA_PLIST_KEYS="$UPDATER_PLIST_KEYS"
fi

cat >"$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>$DISPLAY_NAME</string>
	<key>CFBundleExecutable</key>
	<string>$DISPLAY_NAME</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>$BUNDLE_ID</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$DISPLAY_NAME</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$VERSION</string>
	<key>CFBundleVersion</key>
	<string>$BUILD_NUMBER</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key>
	<string>$DEPLOYMENT_TARGET</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>ClipboardX. Available under the MIT license.</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
	<key>NSSupportsAutomaticTermination</key>
	<false/>
	<key>NSSupportsSuddenTermination</key>
	<false/>
$EXTRA_PLIST_KEYS
</dict>
</plist>
PLIST

printf 'APPL????' >"$CONTENTS/PkgInfo"

log "Signing with identity: $IDENTITY"
sign_one() {
  local target="$1"
  local args=(--force --sign "$IDENTITY" --identifier "$BUNDLE_ID")
  if [[ "$IDENTITY" != "-" ]]; then
    args+=(--options runtime --timestamp)
    if [[ -f "$ENTITLEMENTS" ]]; then
      args+=(--entitlements "$ENTITLEMENTS")
    fi
  else
    args+=(--timestamp=none)
  fi
  codesign "${args[@]}" "$target"
}

# Sign nested Sparkle helpers inside-out, then the framework, then the app.
while IFS= read -r nested; do
  sign_one "$nested"
done < <(find "$CONTENTS/Frameworks/Sparkle.framework" \( -name '*.dylib' -o -name 'Autoupdate' -o -name 'Updater' -o -name 'Downloader' -o -name 'Installer.xpc' -o -name 'Downloader.xpc' \) 2>/dev/null | sort -r)
# Sign XPC services and Updater.app bundles
while IFS= read -r bundle; do
  sign_one "$bundle"
done < <(find "$CONTENTS/Frameworks/Sparkle.framework" \( -name '*.app' -o -name '*.xpc' \) 2>/dev/null | sort -r)
sign_one "$CONTENTS/Frameworks/Sparkle.framework"
sign_one "$APP"
codesign --verify --deep --strict "$APP"

if [[ "$DEV" == "1" ]]; then
  # macOS lets two apps register the same global shortcut, and both then fire.
  # Unless the dev copy already has shortcuts of its own, give it ⌃⇧⌘V (open
  # history) and ⌃⌥⌘V (paste as plain text) so it never doubles up with an
  # installed ClipboardX. Done here so every way of building the dev copy —
  # make dev, make smoke, this script — gets it.
  # (A KeyCombo is stored as JSON; modifiers: control 1, option 2, shift 4, command 8.)
  dev_default_hotkey() {
    local key="$1" json="$2"
    defaults read "$BUNDLE_ID" "$key" >/dev/null 2>&1 \
      || defaults write "$BUNDLE_ID" "$key" -data "$(printf '%s' "$json" | xxd -p | tr -d '\n')"
  }
  dev_default_hotkey openHistoryHotkey '{"keyCode":9,"modifiers":13}'
  dev_default_hotkey pastePlainTextHotkey '{"keyCode":9,"modifiers":11}'
fi

log "Built $APP"
lipo -archs "$EXECUTABLE" | sed 's/^/    architectures: /'
du -sh "$APP" | sed 's/^/    size: /'
