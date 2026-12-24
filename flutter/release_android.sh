#!/usr/bin/env bash
# One flavor's Android release: install its config, then the release APK and AAB into <project>/Release/;
# SEND_TO=firebase sends the APK to the testers too.
# Usage: [SEND_TO=firebase] [NOTE="..."] [ONLY=apk|aab] <script-tools>/flutter/release_android.sh <flavor> [flutter build args...]
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
source "$FLUTTER_TOOLS_DIR/lib/android_build.sh"
source "$FLUTTER_TOOLS_DIR/lib/firebase_distribution.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "release_android.sh <flavor> [flutter build args...]"
shift

SEND_TO="${SEND_TO:-}"
# An AAB needs the app on Google Play; testers install the APK.
[ "$SEND_TO:${ONLY:-}" != firebase:aab ] || fail "Firebase gets the APK: leave ONLY=aab out"

need_flutter
need_flavor_config
need_dir android "this app has no Android project: $FL create --platforms=android ."
[ "$SEND_TO" != firebase ] || need_firebase_distribution "$TARGET"
stop_if_missing "cannot release $TARGET"
# Both set by release_both.sh: a look before it starts, and a config the iOS build is already reading.
[ "${CHECK_ONLY:-}" != 1 ] || exit 0

if [ "${CONFIG_INSTALLED:-}" != 1 ]; then
  step "release $TARGET — config"
  install_flavor_config "$TARGET"
fi

for format in ${ONLY:-apk aab}; do
  step "release $TARGET — $format"
  build_flutter_android "$format" "$TARGET" "$@"
  [ "$format" != apk ] || APK="$PUBLISHED_FILE"
done

if [ "$SEND_TO" != firebase ]; then
  done_msg "built $TARGET for Android into Release/ — not sent; to send the APK: make release-android-$TARGET firebase"
  exit 0
fi

step "release $TARGET — firebase"
VERSION="$(grep '^version:' pubspec.yaml | head -1 | cut -d' ' -f2)"
RELEASE_NOTE="$TARGET - ${VERSION%%+*} (${VERSION##*+})"
[ -z "${NOTE:-}" ] || RELEASE_NOTE="$RELEASE_NOTE
$NOTE"
send_to_firebase "$APK" "$RELEASE_NOTE"
done_msg "sent $TARGET $VERSION to the testers: $FIREBASE_TESTER_GROUPS"
warn "bump version: in pubspec.yaml before the next build, so testers can tell the two apart"
