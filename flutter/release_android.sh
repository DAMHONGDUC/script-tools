#!/usr/bin/env bash
# One flavor's Android release: install its config, then the release APK and AAB into <project>/Release/.
# Usage: [ONLY=apk|aab] <script-tools>/flutter/release_android.sh <flavor> [flutter build args...]
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
source "$FLUTTER_TOOLS_DIR/lib/android_build.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "release_android.sh <flavor> [flutter build args...]"
shift

need_flutter
need_flavor_config
need_dir android "this app has no Android project: $FL create --platforms=android ."
stop_if_missing "cannot release $TARGET"

step "release $TARGET — config"
install_flavor_config "$TARGET"

for format in ${ONLY:-apk aab}; do
  step "release $TARGET — $format"
  build_flutter_android "$format" "$TARGET" "$@"
done

done_msg "released $TARGET for Android — upload Release/ in Play Console"
