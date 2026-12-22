#!/usr/bin/env bash
# Shared by every flutter/ script: finds the project, moves into it, resolves the SDK. Source this file.

FLUTTER_TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../../common/lib/project.sh
source "$FLUTTER_TOOLS_DIR/../common/lib/project.sh"
# shellcheck source=../../common/lib/log.sh
source "$FLUTTER_TOOLS_DIR/../common/lib/log.sh"
# shellcheck source=../../common/lib/need.sh
source "$FLUTTER_TOOLS_DIR/../common/lib/need.sh"
# shellcheck source=../../common/lib/ruby.sh
source "$FLUTTER_TOOLS_DIR/../common/lib/ruby.sh"

# Every path the scripts touch — ios/, functions/, env_assets/, pubspec.yaml — is relative to the app, so move there once.
PROJECT_DIR="$(find_project_root pubspec.yaml)"
cd "$PROJECT_DIR"

# `flutter` is a shell alias for `fvm flutter` on a dev machine, and aliases do not exist inside a script.
if [ -f .fvmrc ] && command -v fvm >/dev/null 2>&1; then
  FL="fvm flutter"
  DT="fvm dart"
else
  FL="flutter"
  DT="dart"
fi

# The flavors every flavored script accepts: FLAVORS in script-tools.properties, default "dev prod".
FLAVORS="$(project_setting "$PROJECT_DIR" FLAVORS "dev prod")"

# Fails with the usage line unless $1 is one of FLAVORS.
# Usage: require_flavor <flavor> "<usage line>"
require_flavor() {
  in_list "$1" "$FLAVORS" && return 0
  if [ -z "$1" ]; then
    bad "missing: the flavor" >&2
  else
    bad "unknown flavor: $1" >&2
  fi
  fail "usage: $2   (flavor: ${FLAVORS// /, })"
}

# Records the Flutter SDK as missing. A pinned version without fvm runs on whatever flutter is on the PATH.
need_flutter() {
  [ "$FL" != "fvm flutter" ] || return 0
  need_command flutter "install it: https://docs.flutter.dev/get-started/install" "or with fvm: brew install fvm && fvm install"
  [ ! -f .fvmrc ] || warn "missing: fvm, so the version in .fvmrc is not used — brew install fvm && fvm install"
}

# `.firebaserc` holds the CLI's project aliases, one per flavor that has a Firebase project.
has_firebase() { [ -f .firebaserc ]; }

# True when `.firebaserc` gives flavor $1 a project: its builds then need the Firebase files.
flavor_has_firebase() { has_firebase && [ -n "$(firebase_project_id "$1")" ]; }

# True when the Android build reads google-services.json: only the Gradle plugin of that name does.
android_reads_google_services() { grep -qs 'com.google.gms.google-services' android/*.gradle* android/app/*.gradle*; }

# True when git ignores env_assets/: this app keeps its config there, and a clone comes without it.
expects_env_assets() { git check-ignore -q env_assets/ 2>/dev/null; }

need_env_assets() {
  need_dir env_assets "not in git: copy it from your backup or another machine into $PROJECT_DIR/" "then check it: make check-env"
}

# The same, only for an app that keeps its config there.
need_flavor_config() {
  if expects_env_assets; then
    need_env_assets
  fi
}

# Where a Firebase file of flavor $1 comes from. Usage: firebase_file_fix <flavor> <file name>
firebase_file_fix() {
  local platform="iOS"
  [ "$2" != google-services.json ] || platform="Android"
  printf 'download it: Firebase console => the %s project => Project settings => Your apps => the %s app, into env_assets/%s/%s' \
    "$1" "$platform" "$1" "$2"
}

# The Firebase CLI's config: firebase.json at the root, or the backend kept whole in firebase/. Nothing without one.
firebase_config() {
  local config
  for config in firebase.json firebase/firebase.json; do
    if [ -f "$config" ]; then
      printf '%s' "$config"
      return 0
    fi
  done
}

# The backend's functions folder, next to firebase.json, or nothing.
functions_dir() {
  local dir
  for dir in functions firebase/functions; do
    if [ -f "$dir/package.json" ]; then
      printf '%s' "$dir"
      return 0
    fi
  done
}

# The Firebase project of flavor $1: its `.firebaserc` alias, else the one its GoogleService-Info.plist belongs to,
# so an app without `.firebaserc` still deploys. Prints the project id only, or nothing.
firebase_project_id() {
  if has_firebase; then
    sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' .firebaserc
  elif [ -f "env_assets/$1/GoogleService-Info.plist" ]; then
    python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb")).get("PROJECT_ID", ""))' \
      "env_assets/$1/GoogleService-Info.plist" 2>/dev/null || true
  fi
}

# The checked-in template that declares dart-define config for flavor $1, or nothing.
# `env/<flavor>.example.json` when flavors list different keys, `env/env.example.json` when they share them.
# An app with neither compiles its config in and never gets --dart-define-from-file.
env_template() {
  if [ -f "env/$1.example.json" ]; then
    printf '%s' "env/$1.example.json"
  elif [ -f "env/env.example.json" ]; then
    printf '%s' "env/env.example.json"
  fi
}

# The dart-define config of flavor $1, read where it lives — nothing is copied for it:
#   env_assets/<flavor>/env.json   an app that keeps one folder per flavor (required there)
#   env/<flavor>.json              an app on the old layout, when env/ holds a template for it
# Prints the path, or nothing when the app compiles its config in. A declared config that is missing fails: an IPA
# built without the flag ships empty config and crashes on the first Firebase call, naming nothing useful.
# Call as a plain assignment, `FILE=$(dart_define_file dev)`, so a failure stops the caller (`local` would hide it).
dart_define_file() {
  if [ -d "env_assets/$1" ]; then
    need_file "env_assets/$1/env.json" "the dart-defines of $1: copy the file from your backup" "make check-env names the keys it must hold"
    stop_if_missing "no config for $1"
    printf '%s' "env_assets/$1/env.json"
    return 0
  fi
  [ -n "$(env_template "$1")" ] || return 0
  need_file "env/$1.json" "cp $(env_template "$1") env/$1.json" "then fill in its values"
  stop_if_missing "no config for $1"
  printf '%s' "env/$1.json"
}

# True when pubspec.yaml declares package $1 in any section.
has_dep() { grep -q "^[[:space:]]*$1:" pubspec.yaml; }

# True when $1/package.json defines npm script $2. Missing prints `{}` on npm 10, `undefined` before.
has_npm_script() {
  case "$(cd "$1" && npm pkg get "scripts.$2" 2>/dev/null)" in
    '{}' | undefined | '') return 1 ;;
  esac
  return 0
}


# Runs flutter/dart/bin/<name>.dart, resolving that package the first time.
# `--verbosity=error`: Dart prints "Running build hooks..." to stderr, which task runners label as errors.
# Usage: run_dart_tool <name> [args...]
run_dart_tool() {
  local package="$FLUTTER_TOOLS_DIR/dart" name="$1"
  shift
  if [ ! -f "$package/.dart_tool/package_config.json" ]; then
    (cd "$package" && $DT pub get >/dev/null)
  fi
  $DT run --verbosity=error "$package/bin/$name.dart" "$@"
}

# Installs flavor $1's real config from env_assets/ — the first step of every command that builds or deploys
# (owner's rule), so nothing runs against whichever config the checkout last held. An app with no env_assets/
# keeps no flavored config, and says so rather than skipping silently.
# Usage: install_flavor_config <flavor>
install_flavor_config() {
  if [ -d env_assets ]; then
    bash "$FLUTTER_TOOLS_DIR/prepare_env.sh" "$1"
  elif expects_env_assets; then
    need_env_assets
    stop_if_missing "cannot install the $1 config"
  else
    info "no env_assets/ — this app keeps no flavored config, nothing to install"
  fi
}
