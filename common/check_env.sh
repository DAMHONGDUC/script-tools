#!/usr/bin/env bash
# Checks env_assets/ (fastlane/, then every flavor in FLAVORS) without installing anything.
# Prints file names, key names and verdicts, never a value; every problem comes with its fix. Exits 1 on any.
# Usage: check_env.sh <platform>   (from the project root, or with PROJECT_ROOT)
set -eu
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for lib in log need project env_assets; do
  # shellcheck disable=SC1090
  source "$COMMON_DIR/lib/$lib.sh"
done

PLATFORM="$1"
cd "$(find_project_root script-tools.properties pubspec.yaml package.json settings.gradle.kts settings.gradle project.yml)"
FLAVORS="$(project_flavors "$PWD")"
ENV_KEYS="$(project_setting "$PWD" ENV_KEYS)"
export ENV_KEYS

refuse_old_layout "$PLATFORM"
need_env_assets
need_command python3 "xcode-select --install"
stop_if_missing "cannot check the config"

CHECKS="$COMMON_DIR/lib/check_env.py"
[ "$PLATFORM" != flutter ] || CHECKS="$COMMON_DIR/../flutter/lib/check_env.py"
# One `<level>|<message>` per line; the last line, `end|`, proves the checks were not cut short.
REPORT="$(python3 -I -B "$CHECKS" "$FLAVORS" "$PLATFORM")" || fail "the check itself failed — nothing was verified"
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
