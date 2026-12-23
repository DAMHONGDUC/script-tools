#!/usr/bin/env bash
# Where an app's Android keys live, and what reads them with keytool. Source this file after common.sh.

KEYS="env_assets/keystore"
# The app's own: ~/.android/debug.keystore signs every other app on this machine and is left alone.
DEBUG_KEY="$KEYS/debug.keystore"
RELEASE_KEY="$KEYS/release.keystore"
PROPERTIES="$KEYS/key.properties"
STUDIO_JAVA="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin"
# What the Android tools use for every debug key; it protects nothing, so it is not asked.
export DEBUG_PASSWORD=android

# macOS has a keytool that only says Java is missing, so it is run once to find out.
need_keytool() {
  ! keytool -help >/dev/null 2>&1 || return 0
  if [ -x "$STUDIO_JAVA/keytool" ]; then
    PATH="$STUDIO_JAVA:$PATH"
  else
    missing "keytool" "install Android Studio, or a JDK: brew install openjdk"
  fi
}

# Passwords go through the environment: on the command line they show in the process list.
# Usage: print_certificate <title> <file> <variable holding the password>
print_certificate() {
  local text
  step "$1 certificate, for the Firebase console"
  # On a key made a moment ago keytool can print it all and still exit 1, so the fingerprints decide.
  text="$(LC_ALL=C keytool -J-Duser.language=en -list -v -keystore "$2" -storepass:env "$3" 2>&1)" || true
  text="$(sed -nE 's/^[[:space:]]*(SHA1|SHA256): /\1 /p' <<<"$text")"
  [ -n "$text" ] || fail "keytool cannot open $2: is its password the one in $PROPERTIES?"
  while read -r line; do item "$line"; done <<<"$text"
}
