#!/usr/bin/env bash
# Installs one flavor's debug build on a device or emulator, then opens it.
# Usage: [DEVICE=<id>] <submodule path>/android/run_app.sh <flavor>
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
# shellcheck source=../common/lib/device.sh
source "$android_lib_dir/../../common/lib/device.sh"

flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: run_app.sh <flavor>   (flavor: ${FLAVORS// /, })"
[ "${ON:-android}" = android ] || fail "an Android project runs on Android only"
use_studio_jdk
need_gradle "$PROJECT_DIR"
need_command adb "install it: Android Studio => SDK Manager => Platform-Tools, then add platform-tools/ to PATH"
stop_if_missing "cannot run $flavor"

pick_device android
[ "$DEVICE_SYSTEM" = android ] || fail "$DEVICE_ID is not an Android device"
if [ -d env_assets ]; then
  bash "$android_lib_dir/../prepare_env.sh" "$flavor" available
fi

step "run — $flavor"
# Both Gradle and adb act on the device this names.
export ANDROID_SERIAL="$DEVICE_ID"
title="$(flavor_title "$flavor")"
./gradlew ":$APP_MODULE:install${title}Debug"

# Gradle writes the id it built with, suffixes included.
metadata="$APP_MODULE/build/outputs/apk/${title:+$flavor/}debug/output-metadata.json"
app_id="$(sed -n 's/.*"applicationId": "\(.*\)".*/\1/p' "$metadata" 2>/dev/null | head -1)"
if [ -n "$app_id" ]; then
  adb shell monkey -p "$app_id" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || warn "installed, but $app_id has no screen to open"
fi
done_msg "$flavor is on $DEVICE_ID"
