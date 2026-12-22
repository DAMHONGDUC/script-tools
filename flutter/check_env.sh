#!/usr/bin/env bash
# Checks env_assets/ (the shared fastlane.env, then every flavor in FLAVORS) without installing anything.
# Prints file names, key names and verdicts, never a value; every problem comes with its fix. Exits 1 on any.
# Usage: <script-tools>/flutter/check_env.sh
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

[ -d env_assets ] || fail "env_assets/ is missing — restore your own copy"
command -v python3 >/dev/null 2>&1 || fail "python3 is missing — install the Xcode command line tools"

# One `<level>|<message>` per line; the last line, `end|`, proves the checks were not cut short.
REPORT="$(python3 -I "$FLUTTER_TOOLS_DIR/lib/check_env.py" "$FLAVORS")" || fail "the check itself failed — nothing was verified"
PROBLEMS=0
WARNINGS=0
ENDED=0

while IFS='|' read -r level message; do
  case "$level" in
    step) step "$message" ;;
    ok) ok "$message" ;;
    info) info "$message" ;;
    warn) warn "$message"; WARNINGS=$((WARNINGS + 1)) ;;
    bad) bad "$message"; PROBLEMS=$((PROBLEMS + 1)) ;;
    # No timestamp on these, so a line to paste is copied as it stands.
    fix) printf '%16s=> %s\n' '' "$message" ;;
    paste) printf '%s\n' "$message" ;;
    end) ENDED=1 ;;
  esac
done <<<"$REPORT"

[ "$ENDED" = 1 ] || fail "the check stopped early — nothing was verified"
[ "$((PROBLEMS + WARNINGS))" = 0 ] || info "line numbers are the files' as they are now: with several edits in one file, start from the bottom"
[ "$PROBLEMS" = 0 ] || fail "env check failed — problems: $PROBLEMS, warnings: $WARNINGS"
done_msg "env check passed — warnings: $WARNINGS"
