#!/usr/bin/env bash
# Builds one flavor in debug, installs it on a simulator, iPhone or iPad, and opens it.
# Usage: [DEVICE=<id>] <submodule path>/ios/run_app.sh <flavor>
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: run_app.sh <flavor>   (flavor: ${FLAVORS// /, })"
[ "${ON:-ios}" = ios ] || fail "an iOS project runs on iOS only"
need_ios_tools
stop_if_missing "cannot run $flavor"

pick_device ios
[ "$DEVICE_SYSTEM" = ios ] || fail "$DEVICE_ID is not an iOS device"
if [ -d env_assets ]; then
  bash "$ios_lib_dir/../prepare_env.sh" "$flavor" available
fi
generate_project
xcode_settings "$flavor"

step "build — $flavor ($SCHEME, $CONFIGURATION)"
quiet_xcodebuild -project "$XCODE_PROJECT" -scheme "$SCHEME" -configuration "$CONFIGURATION" \
  -destination "id=$DEVICE_ID" -derivedDataPath build/run -allowProvisioningUpdates build

folder="$CONFIGURATION-iphoneos"
[ "$DEVICE_KIND" = ios-device ] || folder="$CONFIGURATION-iphonesimulator"
# The app itself, not the test runner or an app extension's host next to it.
app="$(find "build/run/Build/Products/$folder" -maxdepth 1 -name '*.app' ! -name '*-Runner.app' | head -1)"
[ -n "$app" ] || fail "built, but no .app in build/run/Build/Products/$folder"
bundle_id="$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")"

step "run — $flavor"
if [ "$DEVICE_KIND" = ios-device ]; then
  xcrun devicectl device install app --device "$DEVICE_ID" "$app" >/dev/null
  xcrun devicectl device process launch --device "$DEVICE_ID" "$bundle_id" >/dev/null
else
  xcrun simctl install "$DEVICE_ID" "$app"
  xcrun simctl launch "$DEVICE_ID" "$bundle_id" >/dev/null
fi
done_msg "$bundle_id is on $DEVICE_ID"
