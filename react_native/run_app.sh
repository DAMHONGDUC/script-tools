#!/usr/bin/env bash
# Runs the app in debug on a simulator, emulator or phone, with one flavor's config installed.
# Usage: [DEVICE=<id>] [ON=ios|android] <submodule path>/react_native/run_app.sh <flavor>
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
# shellcheck source=../common/lib/device.sh
source "$rn_lib_dir/../../common/lib/device.sh"

cd "$(rn_project_root)"
flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: run_app.sh <flavor>   (flavor: ${FLAVORS// /, })"

if [ -n "${DEVICE:-}" ]; then
  pick_device
else
  system="$(run_system ios android)"
  pick_device "$system"
fi
bash "$rn_lib_dir/../check_tools.sh" "$DEVICE_SYSTEM"

if [ -d env_assets ]; then
  bash "$rn_lib_dir/../prepare_env.sh" "$flavor" available
else
  info "no env_assets/ — nothing to install for $flavor"
fi

step "run — $flavor"
if [ "$DEVICE_SYSTEM" = ios ]; then
  npx react-native run-ios --udid "$DEVICE_ID"
else
  # Metro runs on this machine; a phone reaches it through the cable.
  adb -s "$DEVICE_ID" reverse tcp:8081 tcp:8081 || true
  npx react-native run-android --deviceId "$DEVICE_ID"
fi
