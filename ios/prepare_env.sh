#!/usr/bin/env bash
# Installs one flavor's xcconfig and Firebase file from env_assets/ into the paths Xcode reads.
# IOS_XCCONFIG and IOS_GOOGLE_PLIST in script-tools.properties name those paths.
# Usage: <submodule path>/ios/prepare_env.sh <flavor> [available]
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: prepare_env.sh <flavor>   (flavor: ${FLAVORS// /, })"

refuse_old_layout ios
need_env_assets
xcconfig="$(project_setting "$PROJECT_DIR" IOS_XCCONFIG)"
google="$(project_setting "$PROJECT_DIR" IOS_GOOGLE_PLIST)"
[ -n "$xcconfig" ] || [ ! -f "env_assets/$flavor/Config.xcconfig" ] ||
  missing "IOS_XCCONFIG in script-tools.properties" "the path Xcode reads Config.xcconfig from"
[ -n "$google" ] || [ ! -f "env_assets/$flavor/GoogleService-Info.plist" ] ||
  missing "IOS_GOOGLE_PLIST in script-tools.properties" "the path Xcode reads GoogleService-Info.plist from"
stop_if_missing "cannot install the $flavor config"

[ -z "$xcconfig" ] || env_file need "$flavor/Config.xcconfig" "$xcconfig" "the build settings of $flavor: copy it from your backup, or make setup-env"
[ -z "$google" ] || env_file need "$flavor/GoogleService-Info.plist" "$google" "Firebase console => the $flavor project => Project settings => Your apps => the iOS app"
env_install "$flavor" "${2:-}"
