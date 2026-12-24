#!/usr/bin/env bash
# One flavor's iOS and Android release at the same time, with the same build number. One log each, in build/release/.
# Usage: [SEND_TO="testflight firebase"] [NOTE="..."] <script-tools>/flutter/release_both.sh <flavor>
#
# iOS starts first: its lane raises the build number, and Android would read the old one. Android starts when
# build_ipa.sh makes READY_FILE: the number and the flavor's config are settled then, and are not touched again.
# It deploys no backend: that is deploy_backend.sh, run before this one.
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

# Inside a function for the reason release_ios.sh gives: this runs as long as that one.
main() {
  local target="${1:-}" logs="$PROJECT_DIR/build/release" ios_to="" android_to="" ios_status=0 android_status=0
  require_flavor "$target" "release_both.sh <flavor>"
  ! in_list testflight "${SEND_TO:-}" || ios_to=testflight
  ! in_list firebase "${SEND_TO:-}" || android_to=firebase

  # What Android lacks is said now, not once the IPA is on its way.
  CHECK_ONLY=1 SEND_TO="$android_to" bash "$FLUTTER_TOOLS_DIR/release_android.sh" "$target"

  mkdir -p "$logs"
  export READY_FILE="$logs/ready"
  rm -f "$READY_FILE" "$logs/ios.log" "$logs/android.log"

  IOS_PID="" ANDROID_PID=""
  trap 'stop_builds; exit 130' INT TERM

  step "release $target — iOS (log: build/release/ios.log)"
  SEND_TO="$ios_to" bash "$FLUTTER_TOOLS_DIR/release_ios.sh" "$target" >"$logs/ios.log" 2>&1 &
  IOS_PID=$!
  while [ ! -f "$READY_FILE" ] && kill -0 "$IOS_PID" 2>/dev/null; do sleep 1; done

  if [ ! -f "$READY_FILE" ]; then
    wait "$IOS_PID" || true
    tail -n 20 "$logs/ios.log" >&2
    fail "iOS stopped before its build, so Android was not started"
  fi

  step "release $target — Android at the same time (log: build/release/android.log)"
  CONFIG_INSTALLED=1 SEND_TO="$android_to" bash "$FLUTTER_TOOLS_DIR/release_android.sh" "$target" >"$logs/android.log" 2>&1 &
  ANDROID_PID=$!

  wait "$ANDROID_PID" || android_status=$?
  report Android "$android_status" "$logs/android.log"
  wait "$IOS_PID" || ios_status=$?
  report iOS "$ios_status" "$logs/ios.log"

  # One can be out while the other failed: the command that repeats only the failed one, at the number both have.
  if [ "$android_status" != 0 ]; then
    warn "Android again, alone: make release-android-$target${android_to:+ $android_to}"
  fi
  if [ "$ios_status" != 0 ]; then
    warn "iOS again, alone: make release-ios-$target${ios_to:+ $ios_to} — with ONLY=upload when the IPA was built"
  fi
  [ "$ios_status$android_status" = 00 ] || exit 1
  done_msg "released $target $(grep '^version:' pubspec.yaml | head -1 | cut -d' ' -f2) for iOS and Android"
}

# Usage: report <platform> <exit code> <log>
report() {
  if [ "$2" = 0 ]; then
    ok "$1: $(tail -n 5 "$3" | grep '✔' | tail -n 1 | sed 's/.*✔ *//')"
  else
    bad "$1 failed, the end of its log:" >&2
    tail -n 20 "$3" >&2
  fi
}

# Ctrl-C reaches the children of a terminal, but not when an agent or CI stops this script.
stop_builds() {
  local pid
  for pid in $IOS_PID $ANDROID_PID; do
    pkill -TERM -P "$pid" 2>/dev/null || true
    kill "$pid" 2>/dev/null || true
  done
}

main "$@"; exit 0
