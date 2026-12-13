#!/usr/bin/env bash
# Runs the app in debug on a device or simulator for one flavor, with its dart-define config attached.
# Usage: <script-tools>/flutter/run_app.sh <flavor> [flutter run args...]
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "run_app.sh <flavor> [flutter run args...]"
shift

# Where the flavor's dart-defines live, or nothing when the app compiles its config in (lib/common.sh).
ENV_FILE=$(dart_define_file "$TARGET")
if [ -n "$ENV_FILE" ]; then
  # Existence only — never the contents.
  set -- --dart-define-from-file="$ENV_FILE" "$@"
  info "config: $ENV_FILE"
else
  info "no dart-define config — this app compiles its config in"
fi

step "run — $TARGET"
$FL run "$@"
