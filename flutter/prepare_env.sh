#!/usr/bin/env bash
# Installs one flavor's real config from env_assets/ into every path the build, the backend and fastlane read.
# Overwrites: this is how a checkout switches environment.
# Usage: <script-tools>/flutter/prepare_env.sh <flavor>
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "prepare_env.sh <flavor>"

refuse_old_layout flutter
need_env_assets
stop_if_missing "cannot install the $TARGET config"

env_fastlane need
# Read in place by every build and run (dart_define_file), so it is only checked here.
env_file need "$TARGET/env.json" - "the dart-defines of $TARGET: copy the file from your backup"
env_file need "$TARGET/Info.plist" ios/Runner/Info.plist "the whole ios/Runner/Info.plist with the values of $TARGET: copy it from your backup, or start from the one in git"

# Demanded from a flavor `.firebaserc` gives a project, google-services.json only when the Android build reads it.
IOS_FIREBASE=opt
ANDROID_FIREBASE=opt
if flavor_has_firebase "$TARGET"; then
  IOS_FIREBASE=need
  if android_reads_google_services; then
    ANDROID_FIREBASE=need
  fi
elif has_firebase; then
  warn ".firebaserc has no $TARGET alias — $TARGET builds without a Firebase project; to give it one: firebase use --add"
fi
env_file "$IOS_FIREBASE" "$TARGET/GoogleService-Info.plist" ios/Runner/GoogleService-Info.plist "$(firebase_file_fix "$TARGET" GoogleService-Info.plist)"
env_file "$ANDROID_FIREBASE" "$TARGET/google-services.json" android/app/google-services.json "$(firebase_file_fix "$TARGET" google-services.json)"

# With env_assets/keystore/ one key signs every flavor, and Gradle reads it in place.
[ -d env_assets/keystore ] || env_signing opt "$TARGET" android/key.properties
# functions/ is where the Firebase CLI reads .env from.
if [ -d functions ]; then
  env_file need "$TARGET/function.env" functions/.env "the KEY=value lines functions/ reads; an empty file is fine when it reads none"
fi

env_install "$TARGET"
write_env_sample "$TARGET"

if [ -d functions ]; then
  warn "functions/.env reaches the backend only on the next deploy"
fi
