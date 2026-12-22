#!/usr/bin/env bash
# Names what run-ios or run-android needs and this machine lacks, all at once, before the React Native CLI fails on it.
# Usage: <submodule path>/react_native/check_tools.sh ios|android
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
# shellcheck source=../android/lib/need_android.sh
source "$rn_lib_dir/../../android/lib/need_android.sh"

cd "$(rn_project_root)"
need_command npx "install Node.js: brew install node"
need_dir node_modules "make set-up"

case "${1:-}" in
  ios)
    need_xcode
    need_dir ios/Pods "make set-up"
    ;;
  android)
    need_gradle "$PWD/android"
    # The CLI starts an emulator itself when no device is connected, so only adb is needed.
    need_command adb "install it: Android Studio => SDK Manager => Platform-Tools, then add platform-tools/ to PATH"
    ;;
  *) fail "usage: check_tools.sh ios|android" ;;
esac

stop_if_missing "cannot run on $1"
