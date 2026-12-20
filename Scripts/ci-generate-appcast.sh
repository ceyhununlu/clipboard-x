#!/bin/bash
#
# Signs the release DMG with Sparkle EdDSA and writes appcast.xml.
#
# Env:
#   SPARKLE_PRIVATE_KEY   EdDSA private key (from generate_keys -x)
#   VERSION               marketing version (e.g. 1.2.0)
#   BUILD_NUMBER          CFBundleVersion
#   DMG_PATH              path to the DMG
#   REPO                  owner/name (default from GITHUB_REPOSITORY)
#   OUT_APPCAST           output path (default build/appcast.xml)
#   APP_PATH              built app, read for its minimum macOS version
#                         (default build/ClipboardX.app)
#
# For Scripts/update-rehearsal.sh only:
#   DOWNLOAD_BASE_URL     where the DMG will be served from
#                         (default: this version's GitHub release)
#   PREVIOUS_APPCAST_URL  feed to carry older items over from; empty skips it
#                         (default: the latest GitHub release's appcast)

set -euo pipefail

REPO="${REPO:-${GITHUB_REPOSITORY:-ceyhununlu/clipboard-x}}"
VERSION="${VERSION:?}"
BUILD_NUMBER="${BUILD_NUMBER:?}"
DMG_PATH="${DMG_PATH:?}"
OUT_APPCAST="${OUT_APPCAST:-build/appcast.xml}"

if [[ -z "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  echo "error: SPARKLE_PRIVATE_KEY secret is required" >&2
  exit 1
fi
if [[ ! -f "$DMG_PATH" ]]; then
  echo "error: missing DMG at $DMG_PATH" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="${APP_PATH:-$ROOT/build/ClipboardX.app}"

# Prefer the sign_update that ships inside the Sparkle package SwiftPM already
# resolved for the build: always the same version as the framework in the app,
# and no second download. Fall back to fetching that exact version.
SIGN_UPDATE="$(find "$ROOT/.build/artifacts" -type f -name sign_update -perm +111 2>/dev/null | head -1 || true)"
if [[ -z "$SIGN_UPDATE" ]]; then
  SPARKLE_VERSION="$(
    sed -n '/"identity" : "sparkle"/,/"version"/s/.*"version" : "\([^"]*\)".*/\1/p' "$ROOT/Package.resolved"
  )"
  : "${SPARKLE_VERSION:?could not read the Sparkle version from Package.resolved}"
  TOOLS_ROOT="${RUNNER_TEMP:-/tmp}/sparkle-tools-$SPARKLE_VERSION"
  mkdir -p "$TOOLS_ROOT"
  if [[ ! -x "$TOOLS_ROOT/bin/sign_update" ]]; then
    curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/${SPARKLE_VERSION}/Sparkle-${SPARKLE_VERSION}.tar.xz" \
      -o "$TOOLS_ROOT/sparkle.tar.xz"
    tar -xJf "$TOOLS_ROOT/sparkle.tar.xz" -C "$TOOLS_ROOT"
  fi
  SIGN_UPDATE="$(find "$TOOLS_ROOT" -type f -name sign_update | head -1)"
fi
test -x "$SIGN_UPDATE"

KEY_FILE="$(mktemp "${RUNNER_TEMP:-/tmp}/sparkle_ed_private.XXXXXX")"
# Never leave the private key behind, whichever way the script exits.
trap 'rm -f "$KEY_FILE"' EXIT
chmod 600 "$KEY_FILE"
# Private key file is a single line of base64 from generate_keys -x
printf '%s\n' "$SPARKLE_PRIVATE_KEY" >"$KEY_FILE"

# -p prints only the EdDSA signature. Without it, sign_update emits a full
# `sparkle:edSignature="…" length="…"` attribute string, which must not be
# wrapped again inside sparkle:edSignature="…".
SIGNATURE="$("$SIGN_UPDATE" "$DMG_PATH" --ed-key-file "$KEY_FILE" -p | tr -d '\r\n')"
rm -f "$KEY_FILE"

# Lets Sparkle skip this update on a macOS too old to run it, instead of
# installing an app that will not launch.
MIN_SYSTEM_VERSION="$(
  /usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP_PATH/Contents/Info.plist" 2>/dev/null || true
)"
MIN_SYSTEM_ELEMENT=""
if [[ -n "$MIN_SYSTEM_VERSION" ]]; then
  MIN_SYSTEM_ELEMENT="
      <sparkle:minimumSystemVersion>${MIN_SYSTEM_VERSION}</sparkle:minimumSystemVersion>"
fi

if [[ -z "$SIGNATURE" || "$SIGNATURE" == *sparkle:edSignature* || "$SIGNATURE" == *' '* ]]; then
  echo "error: unexpected sign_update -p output: ${SIGNATURE:0:80}" >&2
  exit 1
fi

LENGTH="$(wc -c <"$DMG_PATH" | tr -d ' ')"
DMG_NAME="$(basename "$DMG_PATH")"
DOWNLOAD_BASE_URL="${DOWNLOAD_BASE_URL:-https://github.com/${REPO}/releases/download/v${VERSION}}"
DOWNLOAD_URL="${DOWNLOAD_BASE_URL%/}/${DMG_NAME}"
PUB_DATE="$(date -u '+%a, %d %b %Y %H:%M:%S +0000')"

# Repair a previously published enclosure that double-wrapped sign_update output:
#   sparkle:edSignature="sparkle:edSignature="SIG" length="N""
sanitize_appcast() {
  sed -E 's/sparkle:edSignature="sparkle:edSignature="([^"]+)" length="[0-9]+""/sparkle:edSignature="\1"/g'
}

# The feed installed copies are reading right now. Normally that is the latest
# release's appcast — but Release Please creates the new release before its
# files exist, so "latest" can already be the release being built and have no
# appcast yet. In that case use the newest release that does have one.
find_previous_appcast_url() {
  local latest="https://github.com/${REPO}/releases/latest/download/appcast.xml"
  if curl -fsSLI "$latest" >/dev/null 2>&1; then
    printf '%s\n' "$latest"
    return
  fi
  local auth=()
  [[ -n "${GH_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer $GH_TOKEN")
  curl -fsSL ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/${REPO}/releases?per_page=20" 2>/dev/null \
    | python3 -c '
import json, sys
try:
    releases = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for release in releases:
    if release.get("draft"):
        continue
    for asset in release.get("assets", []):
        if asset.get("name") == "appcast.xml":
            print(asset["browser_download_url"])
            sys.exit(0)
' 2>/dev/null || true
}

# Unset: look the previous feed up. Set but empty: skip it (the rehearsal).
PREVIOUS_APPCAST_URL="${PREVIOUS_APPCAST_URL-$(find_previous_appcast_url)}"
PREV_FILE="${RUNNER_TEMP:-/tmp}/prev-appcast.xml"
PREV_ITEMS=""
if [[ -n "$PREVIOUS_APPCAST_URL" ]] \
  && curl -fsSL "$PREVIOUS_APPCAST_URL" -o "$PREV_FILE" 2>/dev/null; then
  sanitize_appcast <"$PREV_FILE" >"${PREV_FILE}.sanitized"
  mv "${PREV_FILE}.sanitized" "$PREV_FILE"
  # Keep prior <item> blocks, drop any that already describe this short version.
  PREV_ITEMS="$(awk -v ver="$VERSION" '
    /<item>/ { buf=$0; capture=1; next }
    capture {
      buf = buf ORS $0
      if (/<\/item>/) {
        if (buf !~ "<sparkle:shortVersionString>" ver "</sparkle:shortVersionString>")
          print buf
        capture=0
        buf=""
      }
    }
  ' "$PREV_FILE")"
else
  echo "note: no previous appcast found; publishing this release's item alone" >&2
fi

# Sparkle only offers an update whose build number is HIGHER than the one
# installed. If this build's number is not above every release already
# published, no installed copy would ever be offered it — and nothing would
# say so. Refuse to publish that. (The build number is the CI run number; it
# restarts from 1 if the workflow file is renamed or the repository recreated.)
HIGHEST_PUBLISHED="$(
  sed -n 's/.*<sparkle:version>\([0-9][0-9]*\)<\/sparkle:version>.*/\1/p' <<<"$PREV_ITEMS" | sort -n | tail -1
)"
if [[ -n "$HIGHEST_PUBLISHED" && "$BUILD_NUMBER" =~ ^[0-9]+$ && "$BUILD_NUMBER" -le "$HIGHEST_PUBLISHED" ]]; then
  echo "error: build number $BUILD_NUMBER is not higher than the published build $HIGHEST_PUBLISHED." >&2
  echo "       Installed copies would never be offered this release. Pass a BUILD_NUMBER" >&2
  echo "       above $HIGHEST_PUBLISHED (for example by offsetting the run number in ci.yml)." >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT_APPCAST")"
{
  cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>ClipboardX</title>
    <link>https://github.com/${REPO}</link>
    <description>ClipboardX updates</description>
    <language>en</language>
    <item>
      <title>ClipboardX ${VERSION}</title>
      <sparkle:version>${BUILD_NUMBER}</sparkle:version>
      <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>${MIN_SYSTEM_ELEMENT}
      <pubDate>${PUB_DATE}</pubDate>
      <enclosure url="${DOWNLOAD_URL}" length="${LENGTH}" type="application/octet-stream" sparkle:edSignature="${SIGNATURE}" />
    </item>
EOF
  if [[ -n "$PREV_ITEMS" ]]; then
    printf '%s\n' "$PREV_ITEMS"
  fi
  cat <<'EOF'
  </channel>
</rss>
EOF
} >"$OUT_APPCAST"

echo "Wrote $OUT_APPCAST"
echo "  url: $DOWNLOAD_URL"
echo "  edSignature: ${SIGNATURE:0:24}…"
