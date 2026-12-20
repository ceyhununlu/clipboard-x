#!/bin/bash
#
# Packages build/ClipboardX.app into distributable zip + DMG for GitHub Releases.
# Expects an already-built ad-hoc signed app (IDENTITY=-).
#
# Environment:
#   VERSION   marketing version used in archive names
#             (default: from .release-please-manifest.json)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST_VERSION="$(sed -n 's/.*"\.": *"\([^"]*\)".*/\1/p' "$ROOT/.release-please-manifest.json" 2>/dev/null || true)"
export VERSION="${VERSION:-${MANIFEST_VERSION:-0.0.0}}"

"$ROOT/Scripts/package-zip.sh"
"$ROOT/Scripts/package-dmg.sh"
