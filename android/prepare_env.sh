#!/usr/bin/env bash
# Installs one flavor's signing key settings and Firebase file from env_assets/ into the paths Gradle reads.
# Usage: <submodule path>/android/prepare_env.sh <flavor> [available]
#   available  installs what is there and asks for nothing: what a debug run needs
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: prepare_env.sh <flavor>   (flavor: ${FLAVORS// /, })"

refuse_old_layout android
need_env_assets
stop_if_missing "cannot install the $flavor config"

env_signing need "$flavor" "$(project_setting "$PROJECT_DIR" ANDROID_KEY_PROPERTIES key.properties)"
env_file opt "$flavor/google-services.json" "$APP_MODULE/google-services.json" ""
env_install "$flavor" "${2:-}"
