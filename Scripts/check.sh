#!/bin/bash
#
# Quiet build + test. Prints one summary line on success and only the
# diagnostics that matter on failure, so the result is cheap to read for
# people and for coding agents alike. `swift test` prints a line per test
# (hundreds of lines); this prints a handful.
#
# Usage:
#   Scripts/check.sh                 build everything, run every test
#   Scripts/check.sh HistoryStore    run only tests whose name matches: a
#                                    regular expression over suite, test
#                                    function and target names, passed to
#                                    `swift test --filter` ('Filter|Folding')
#
# Exit status: 0 when the build and the selected tests pass, 1 otherwise.
# The full, unfiltered log path is printed on failure.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

LOG="$(mktemp -t clipboardx-check)"
MAX_LINES=40

strip_ansi() { sed $'s/\x1b\\[[0-9;]*m//g'; }

if ! swift build --build-tests >"$LOG" 2>&1; then
  echo "BUILD FAILED"
  # Compiler diagnostics look like "/path/File.swift:12:5: error: message".
  strip_ansi <"$LOG" \
    | grep -E '^/[^ ]+:[0-9]+:[0-9]+: error: ' \
    | sed "s#^$ROOT/##" \
    | awk '!seen[$0]++' \
    | head -n "$MAX_LINES"
  if ! strip_ansi <"$LOG" | grep -qE '^/[^ ]+:[0-9]+:[0-9]+: error: '; then
    # Not a source error (dependency resolution, linker, …): show the tail.
    strip_ansi <"$LOG" | grep -E 'error' | awk '!seen[$0]++' | head -n "$MAX_LINES"
  fi
  echo "full log: $LOG"
  exit 1
fi

FILTER="${1:-}"
TEST_ARGS=(--skip-build)
if [[ -n "$FILTER" ]]; then
  TEST_ARGS+=(--filter "$FILTER")
fi

if ! swift test "${TEST_ARGS[@]}" >"$LOG" 2>&1; then
  echo "TESTS FAILED"
  # Swift Testing marks failures with ✘; keep each distinct issue line.
  strip_ansi <"$LOG" \
    | grep -E '✘ Test .* recorded an issue|^error: ' \
    | sed -E "s#$ROOT/##g; s/^✘ Test //" \
    | awk '!seen[$0]++' \
    | head -n "$MAX_LINES"
  echo "full log: $LOG"
  exit 1
fi

# Each test target reports its own "Test run with N tests" line; add them up.
TOTAL="$(strip_ansi <"$LOG" \
  | sed -nE 's/.*Test run with ([0-9]+) tests?.*/\1/p' \
  | awk '{ total += $1 } END { print total + 0 }')"
if [[ "$TOTAL" -eq 0 ]]; then
  echo "error: no tests ran — the filter '$FILTER' matched nothing" >&2
  exit 1
fi
echo "OK — build succeeded, $TOTAL tests passed${FILTER:+ (filter: $FILTER)}"
rm -f "$LOG"
