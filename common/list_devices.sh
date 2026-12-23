#!/usr/bin/env bash
# Lists every iOS simulator, Android emulator and real device with the id `make run-<flavor> DEVICE=<id>` takes.
# Usage: [ON=ios|android] list_devices.sh
set -eu
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/log.sh
source "$COMMON_DIR/lib/log.sh"
# shellcheck source=lib/need.sh
source "$COMMON_DIR/lib/need.sh"

need_command python3 "xcode-select --install"
stop_if_missing "cannot list devices"

python3 -I -B "$COMMON_DIR/lib/devices.py" list "${ON:-}"
