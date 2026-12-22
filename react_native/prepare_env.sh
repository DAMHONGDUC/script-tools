#!/usr/bin/env bash
# Installs one flavor's real config from env_assets/ into the paths the app, Gradle and fastlane read.
# Usage: <submodule path>/react_native/prepare_env.sh <flavor> [available]
#   available  installs what is there and asks for nothing: what a debug run needs
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

cd "$(rn_project_root)"
flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: prepare_env.sh <flavor>   (flavor: ${FLAVORS// /, })"

refuse_old_layout react_native
need_env_assets
stop_if_missing "cannot install the $flavor config"

if [ -d ios ]; then
  env_fastlane need
fi
env_file opt "$flavor/app.env" .env ""
env_signing opt "$flavor" android/key.properties
env_install "$flavor" "${2:-}"
