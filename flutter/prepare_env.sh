#!/usr/bin/env bash
# Installs one flavor's real config from env_assets/ into every path the build, the backend and fastlane read.
# Overwrites: this is how a checkout switches environment.
# Usage: <script-tools>/flutter/prepare_env.sh <flavor>
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

SRC="env_assets"
TARGET="${1:-}"
require_flavor "$TARGET" "prepare_env.sh <flavor>"

# Gitignored, so a clone never has it.
[ -d "$SRC" ] || fail "$SRC/ is missing — restore your own copy"

# Layout: one folder per flavor for what differs between environments, and the files every flavor shares at the
# top (the fastlane credentials: one Apple team, one match repository).
#   env_assets/fastlane.env               shared
#   env_assets/<flavor>/env.json          dart-defines, read in place by every build and run (never copied)
#   env_assets/<flavor>/Info.plist        and the Firebase files, function.env, when the app has them
# An app still on the old flat names (<flavor>.json, <flavor>-Info.plist) keeps working, with a warning.
if [ -d "$SRC/$TARGET" ]; then
  FLAT=0
  FLAVOR_DIR="$TARGET/"
  name() { printf '%s' "$FLAVOR_DIR$1"; }
else
  FLAT=1
  name() {
    case "$1" in
      env.json) printf '%s.json' "$TARGET" ;;
      *) printf '%s-%s' "$TARGET" "$1" ;;
    esac
  }
fi

# `<source under env_assets>|<destination>`, newline separated; no path here has a space.
# Every app keeps the fastlane credentials and the flavored Info.plist.
PAIRS="
fastlane.env|ios/fastlane/.env
$(name Info.plist)|ios/Runner/Info.plist
"

# The dart-defines: a flavor folder's env.json is read in place by every build and run (dart_define_file), so it is
# only checked here; the old flat layout still copies <flavor>.json to env/.
if [ "$FLAT" = 1 ]; then
  PAIRS="$(name env.json)|env/$TARGET.json$PAIRS"
else
  dart_define_file "$TARGET" >/dev/null
fi

# Demanded from an app that owns a Firebase backend; from any other, installed when the flavor has them.
FIREBASE_PAIRS="$(name google-services.json)|android/app/google-services.json
$(name GoogleService-Info.plist)|ios/Runner/GoogleService-Info.plist"
STALE=""
if has_firebase; then
  PAIRS="$PAIRS$FIREBASE_PAIRS
"
else
  for pair in $FIREBASE_PAIRS; do
    SRC_NAME="${pair%%|*}"
    DST_FILE="${pair#*|}"
    if [ -f "$SRC/$SRC_NAME" ]; then
      PAIRS="$PAIRS$pair
"
      continue
    fi
    [ -f "$DST_FILE" ] || continue
    # Left by another flavor, it would point this build at that flavor's project. A file of nobody's is not touched.
    for other in $FLAVORS; do
      if cmp -s "$SRC/$other/$(basename "$SRC_NAME")" "$DST_FILE"; then
        STALE="$STALE $DST_FILE"
        break
      fi
    done
  done
fi

# functions/ is where the Firebase CLI reads .env from.
HAS_FUNCTIONS=0
if [ -d functions ]; then
  HAS_FUNCTIONS=1
  PAIRS="$PAIRS$(name function.env)|functions/.env
"
fi

if [ "$FLAT" = 1 ]; then
  warn "no $SRC/$TARGET/ — reading the old flat names; move the flavor's files into $SRC/$TARGET/"
fi

# All checked before anything is written.
MISSING=""
for pair in $PAIRS; do
  SRC_FILE="$SRC/${pair%%|*}"
  [ -f "$SRC_FILE" ] || MISSING="$MISSING $SRC_FILE"
done

if [ -n "$MISSING" ]; then
  warn "missing in $SRC/:"
  for f in $MISSING; do
    item "$f"
  done
  fail "nothing was copied"
fi

# Widest source first, so every destination starts in the same column.
WIDTH=0
for pair in $PAIRS; do
  SRC_FILE="$SRC/${pair%%|*}"
  if [ "${#SRC_FILE}" -gt "$WIDTH" ]; then
    WIDTH="${#SRC_FILE}"
  fi
done

step "config — $TARGET"
for pair in $PAIRS; do
  SRC_FILE="$SRC/${pair%%|*}"
  DST_FILE="${pair#*|}"
  mkdir -p "$(dirname "$DST_FILE")"
  cp "$SRC_FILE" "$DST_FILE"
  item "$(pad "$SRC_FILE" "$WIDTH") -> $DST_FILE"
done
for f in $STALE; do
  rm "$f"
  item "$f removed: another flavor's, and $TARGET has none"
done

done_msg "$TARGET config installed"

if [ "$HAS_FUNCTIONS" = 1 ]; then
  warn "functions/.env reaches the backend only on the next deploy"
fi
