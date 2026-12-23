#!/usr/bin/env bash
# Prints the SHA-1 and SHA-256 of an app's Android keys, which the Firebase console asks for.
# The release password is read from key.properties, so nothing is typed, and it is never printed.
# Usage: <script-tools>/flutter/show_android_sha.sh
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
source "$FLUTTER_TOOLS_DIR/lib/android_keystore.sh"

need_keytool
need_file "$RELEASE_KEY" "copy $KEYS/ from your backup, or make new keys: make setup-android-keystore"
need_file "$PROPERTIES" "copy $KEYS/ from your backup, or make new keys: make setup-android-keystore"
stop_if_missing "cannot read the Android keys"

KEY_PASSWORD="$(sed -nE 's/^[[:space:]]*storePassword[[:space:]]*[=:][[:space:]]*//p' "$PROPERTIES" | tr -d '\r')"
export KEY_PASSWORD
[ -n "$KEY_PASSWORD" ] || fail "storePassword is blank in $PROPERTIES"

print_certificate release "$RELEASE_KEY" KEY_PASSWORD
[ ! -f "$DEBUG_KEY" ] || print_certificate debug "$DEBUG_KEY" DEBUG_PASSWORD
done_msg "add them in the Firebase console => Project settings => Your apps => the Android app"
