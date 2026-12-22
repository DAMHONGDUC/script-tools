#!/usr/bin/env bash
# Runs the app in debug on a device or simulator for one flavor, with its dart-define config attached.
# Usage: [DEVICE=<id>] [ON=ios|android] <script-tools>/flutter/run_app.sh <flavor> [flutter run args...]
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "run_app.sh <flavor> [flutter run args...]"
shift

need_flutter
need_flavor_config
stop_if_missing "cannot run $TARGET"

# Where the flavor's dart-defines live, or nothing when the app compiles its config in (lib/common.sh).
ENV_FILE=$(dart_define_file "$TARGET")
if [ -n "$ENV_FILE" ]; then
  # Existence only — never the contents.
  set -- --dart-define-from-file="$ENV_FILE" "$@"
  info "config: $ENV_FILE"
else
  info "no env_assets/ — the app compiles its config in"
fi

# Without either, flutter run picks the only device or asks.
if [ -n "${DEVICE:-}${ON:-}" ]; then
  # shellcheck source=../common/lib/device.sh
  source "$FLUTTER_TOOLS_DIR/../common/lib/device.sh"
  pick_device "${ON:-}"
  set -- -d "$DEVICE_ID" "$@"
fi

step "run — $TARGET"
$FL run "$@"
