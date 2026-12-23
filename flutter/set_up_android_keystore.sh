#!/usr/bin/env bash
# Makes an app's Android debug key and release key from scratch, all of it in env_assets/keystore/, where Gradle reads it.
# One release key for every flavor: flavors that ship one app id must share it, and the others may.
# Keys already there are moved to env_assets/keystore/old/, never deleted. A password is never printed.
# Usage: <script-tools>/flutter/set_up_android_keystore.sh
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

KEYS="env_assets/keystore"
# The app's own: ~/.android/debug.keystore signs every other app on this machine and is left alone.
DEBUG_KEY="$KEYS/debug.keystore"
RELEASE_KEY="$KEYS/release.keystore"
PROPERTIES="$KEYS/key.properties"
STUDIO_JAVA="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin"
# A comma would end the name inside a certificate.
APP="$(project_setting "$PROJECT_DIR" APP_NAME "$(basename "$PROJECT_DIR")" | tr -d ',')"

# macOS has a keytool that only says Java is missing, so it is run once to find out.
if ! keytool -help >/dev/null 2>&1; then
  if [ -x "$STUDIO_JAVA/keytool" ]; then
    PATH="$STUDIO_JAVA:$PATH"
  else
    missing "keytool" "install Android Studio, or a JDK: brew install openjdk"
  fi
fi
need_dir android "create the Android app: flutter create --platforms=android ."
need_env_assets
expects_env_assets || missing "env_assets/ in .gitignore" "make setup-env adds it"
stop_if_missing "cannot make the Android keys"

old=()
# Also where the key used to be: a folder per flavor, and android/. A blank template of make setup-env is no key.
for file in "$DEBUG_KEY" "$RELEASE_KEY" "$PROPERTIES" env_assets/debug.keystore env_assets/*/upload.jks env_assets/*/key.properties \
  android/*.jks android/app/*.jks android/key.properties; do
  case " ${old[*]-} " in *" $file "*) continue ;; esac
  [ -f "$file" ] || continue
  case "$file" in
    *.properties) grep -qE '^[[:space:]]*(storeFile|storePassword|keyPassword)[[:space:]]*[=:][[:space:]]*[^[:space:]]' "$file" || continue ;;
  esac
  old+=("$file")
done
if [ "${#old[@]}" -gt 0 ]; then
  step "keys already there"
  for file in "${old[@]}"; do item "$file"; done
  warn "phones with an app signed by the old keys must uninstall it first, and lose its data"
  ask "Make new keys? The old ones move to $KEYS/old/ [y/N] "
  read -r answer || answer=""
  case "$answer" in y | Y | yes) ;; *) fail "stopped — nothing was changed" ;; esac
fi

# Usage: read_password "<question>"; hidden while typed, into $REPLY.
read_password() {
  ask "$1"
  IFS= read -rs REPLY || { echo; fail "no answer — nothing was changed"; }
  echo
}

step "release key password"
item "at least 6 letters, digits or signs; no accents, no spaces, no backslash. Nothing shows while you type"
while :; do
  read_password "Password (Enter = a random one): "
  KEY_PASSWORD="$REPLY"
  if [ -z "$KEY_PASSWORD" ]; then
    KEY_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9' < <(head -c 4096 /dev/urandom) | cut -c1-32)"
    [ "${#KEY_PASSWORD}" = 32 ] || fail "could not make a password"
    item "a random password is used; it is in $PROPERTIES"
    break
  fi
  # key.properties cannot hold the other characters as they are.
  if [ -n "$(printf '%s' "$KEY_PASSWORD" | LC_ALL=C tr -d '!-[]-~')" ]; then
    warn "it has a space, a backslash or an accented letter — turn the Vietnamese keyboard off and type it again"
    continue
  fi
  if [ "${#KEY_PASSWORD}" -lt 6 ]; then
    warn "too short: ${#KEY_PASSWORD} typed, at least 6 needed"
    continue
  fi
  read_password "The same again: "
  [ "$REPLY" != "$KEY_PASSWORD" ] || break
  warn "the two do not match"
done
export KEY_PASSWORD
# What the Android tools use for every debug key; it protects nothing, so it is not asked.
export DEBUG_PASSWORD=android

umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Passwords go through the environment: on the command line they show in the process list.
# Usage: make_key <file> <alias> <name> <variable holding the password>
make_key() {
  keytool -genkeypair -keystore "$1" -storetype PKCS12 -alias "$2" -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=$3" -storepass:env "$4" -keypass:env "$4" >"$work/log" 2>&1 && return 0
  cat "$work/log" >&2
  fail "keytool could not make the key — nothing was changed"
}
make_key "$work/debug.keystore" androiddebugkey "$APP debug" DEBUG_PASSWORD
make_key "$work/release.keystore" upload "$APP" KEY_PASSWORD

if [ "${#old[@]}" -gt 0 ]; then
  step "old keys"
  kept="$KEYS/old/$(date '+%Y%m%d-%H%M%S')"
  for file in "${old[@]}"; do
    mkdir -p "$kept/$(dirname "$file")"
    mv -n "$file" "$kept/$file"
  done
  ok "moved to $kept/"
fi

step "new keys"
mkdir -p "$KEYS"
# storeFile is relative to android/ (rootProject.file in the Gradle file).
printf 'storeFile=../%s\nstorePassword=%s\nkeyAlias=upload\nkeyPassword=%s\n' "$RELEASE_KEY" "$KEY_PASSWORD" "$KEY_PASSWORD" >"$work/key.properties"
for file in "$DEBUG_KEY" "$RELEASE_KEY" "$PROPERTIES"; do
  cp "$work/$(basename "$file")" "$file"
  chmod 600 "$file"
  ok "created  $file"
done

# Usage: print_certificate <title> <file> <alias> <variable holding the password>
print_certificate() {
  step "$1 certificate, for the Firebase console"
  keytool -list -v -keystore "$2" -alias "$3" -storepass:env "$4" 2>/dev/null |
    sed -nE 's/^[[:space:]]*(SHA1|SHA256): /\1 /p' | while read -r line; do item "$line"; done
}
print_certificate debug "$work/debug.keystore" androiddebugkey DEBUG_PASSWORD
print_certificate release "$work/release.keystore" upload KEY_PASSWORD

warn "back up $KEYS/ off this machine: without them the app can never be updated"
if ! grep -qs "$KEYS" android/app/build.gradle android/app/build.gradle.kts; then
  warn "android/app/build.gradle does not read $KEYS/ yet, so nothing signs with these keys: docs/guides/RELEASE.md in script-tools"
fi
done_msg "next: ONLY=apk make release-android-${FLAVORS%% *}"
