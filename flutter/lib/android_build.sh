#!/usr/bin/env bash
# Flutter Android release build, used by release_android.sh. Source this file after lib/common.sh.
#
# It builds only: the caller installs the flavor's config first (install_flavor_config), once for both formats.

# shellcheck source=../../common/lib/release_output.sh
source "$FLUTTER_TOOLS_DIR/../common/lib/release_output.sh"

# Whether release falls back to the debug key: Gradle names that key and finds no key.properties to use instead.
signs_with_debug_key() {
  local gradle properties="android/key.properties"
  gradle="$(cat android/app/build.gradle android/app/build.gradle.kts 2>/dev/null)" || true
  grep -qE "signingConfigs\\.(getByName\\(\"debug\"\\)|debug)" <<<"$gradle" || return 1
  grep -q "key\\.properties" <<<"$gradle" || return 0
  ! grep -q "env_assets/keystore" <<<"$gradle" || properties="env_assets/keystore/key.properties"
  [ ! -f "$properties" ]
}

# Leaves the path in Release/ in PUBLISHED_FILE.
# Usage: build_flutter_android apk|aab <flavor> [flutter build args...]
build_flutter_android() {
  local format="$1" target="$2" command artifact
  shift 2
  case "$format" in
    apk) command="apk"; artifact="build/app/outputs/flutter-apk/app-release.apk" ;;
    aab) command="appbundle"; artifact="build/app/outputs/bundle/release/app-release.aab" ;;
    *) fail "unknown format: $format (apk or aab)" ;;
  esac

  # Where the flavor's dart-defines live, or nothing when the app compiles its config in (lib/common.sh).
  local env_file
  env_file=$(dart_define_file "$target")
  if [ -n "$env_file" ]; then
    set -- --dart-define-from-file="$env_file" "$@"
    info "config: $env_file"
  else
    info "no env_assets/ — the app compiles its config in"
  fi

  if flavor_has_firebase "$target" && android_reads_google_services; then
    need_file android/app/google-services.json "$(firebase_file_fix "$target" google-services.json)" "then: make env-$target"
    stop_if_missing "cannot build the $format"
  fi

  # Flutter's template signs release with the debug key; Play refuses such a file, so say it before the build.
  if signs_with_debug_key; then
    warn "release is signed with the debug key — fine to install, refused by Play: make setup-android-keystore"
  fi

  # Version and build number come from pubspec.yaml, never a flag: a flag ships a number git never saw.
  local version app_name
  version=$(grep '^version:' pubspec.yaml | head -1 | cut -d' ' -f2)
  app_name="$(project_setting "$PROJECT_DIR" APP_NAME "$(basename "$PROJECT_DIR")")"

  rm -f "$artifact"
  $FL build "$command" --release "$@"

  # Into Release/ like the Android scripts, one file per flavor and format: dev and prod never replace each other.
  PUBLISHED_FILE="$(publish_release_file "$PROJECT_DIR" "$artifact" "$target-$app_name-${version/+/-}" "$format" "$target-")"
  print_release_summary "$PUBLISHED_FILE"
}
