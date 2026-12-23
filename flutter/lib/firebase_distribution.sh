#!/usr/bin/env bash
# Sends an Android APK to Firebase App Distribution, used by release_android.sh. Source this file after lib/common.sh.
#
# The app and the testers are checked before the build, so a release never stops at its last step.

# The testers' groups, by alias, separated by commas.
FIREBASE_TESTER_GROUPS="$(project_setting "$PROJECT_DIR" FIREBASE_TESTER_GROUPS testers)"
FIREBASE_APP_ID=""

# The `--json` answer of a Firebase command, read by a line of Python that gets it as `result`; nothing when it failed.
# Usage: firebase_answer "<python that prints>" <firebase arguments...>
firebase_answer() {
  local code="$1"
  shift
  firebase "$@" --json 2>/dev/null | python3 -c "
import json, sys
answer = json.load(sys.stdin)
if answer.get('status') != 'success': sys.exit(1)
result = answer.get('result')
$code" 2>/dev/null
}

# Records what is missing to send flavor $1, and finds its FIREBASE_APP_ID by the package name.
need_firebase_distribution() {
  local flavor="$1" project package console apps groups group
  project="$(firebase_project_id "$flavor")"
  package="$(sed -nE 's/^[[:space:]]*applicationId[[:space:]]*=?[[:space:]]*["'\'']([^"'\'']+)["'\''].*/\1/p' android/app/build.gradle* 2>/dev/null | head -1)"
  console="https://console.firebase.google.com/project/$project"

  [ -n "$project" ] || missing "a Firebase project for $flavor" "add its alias to .firebaserc: firebase use --add"
  [ -n "$package" ] || missing "applicationId in android/app/build.gradle(.kts)" "write it there as a plain string"
  if ! command -v firebase >/dev/null 2>&1; then
    missing "firebase" "npm install -g firebase-tools" "firebase login"
    return 0
  fi
  [ -n "$project" ] && [ -n "$package" ] || return 0

  if ! apps="$(firebase_answer 'for app in result: print(app.get("packageName", ""), app["appId"])' apps:list ANDROID --project "$project")"; then
    missing "access to the Firebase project $project" "sign in as its owner: firebase login, or firebase login --reauth"
    return 0
  fi
  FIREBASE_APP_ID="$(printf '%s\n' "$apps" | awk -v package="$package" '$1 == package { print $2; exit }')"
  [ -n "$FIREBASE_APP_ID" ] || missing "the Android app $package in $project" \
    "add it: $console/settings/general => Add app => Android" "google-services.json is not needed for this"

  if ! groups="$(firebase_answer 'for group in result["groups"]: print(group["name"].split("/")[-1])' appdistribution:groups:list --project "$project")"; then
    missing "App Distribution in $project" "open it once and press Get started: $console/appdistribution"
    return 0
  fi
  for group in ${FIREBASE_TESTER_GROUPS//,/ }; do
    printf '%s\n' "$groups" | grep -qxF -- "$group" ||
      missing "the tester group $group" "make it and add the testers' emails: $console/appdistribution => Testers & Groups" \
        "another alias: FIREBASE_TESTER_GROUPS in script-tools.properties"
  done
}

# Usage: send_to_firebase <apk> "<release note>"
send_to_firebase() {
  firebase appdistribution:distribute "$1" --app "$FIREBASE_APP_ID" --groups "$FIREBASE_TESTER_GROUPS" --release-notes "$2" ||
    fail "the APK was not sent — it is built: $1"
}
