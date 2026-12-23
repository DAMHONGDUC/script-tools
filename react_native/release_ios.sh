#!/usr/bin/env bash
# Builds a signed App Store IPA into <project>/Release/; SEND_TO=testflight uploads it too.
# Usage: [SEND_TO=testflight] [NOTE="..."] [ONLY=upload] <submodule path>/react_native/release_ios.sh <env> [note]
#
# fastlane does the build and upload through react_native/fastlane/Fastfile, which the project's
# ios/fastlane/Fastfile imports. Signing and upload read the team id and an App Store Connect API key
# from env_assets/fastlane/fastlane.env, installed here as ios/fastlane/.env.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
# shellcheck source=../common/lib/release_output.sh
source "$rn_lib_dir/../../common/lib/release_output.sh"

root="$(rn_project_root)"
env="${1:-}"
note="${2:-${NOTE:-}}"
only="${ONLY:-}"
if [ "${SEND_TO:-}" != testflight ]; then
  [ "$only" != upload ] || fail "ONLY=upload sends the IPA: make release-ios-$env testflight ONLY=upload"
  only=build
fi
in_list "$env" "$FLAVORS" || fail "Unknown environment: '${env}' (one of: $FLAVORS)"

step "release iOS — $env"
need_xcode
[ -f "$root/ios/fastlane/Fastfile" ] || missing "ios/fastlane/Fastfile" "restore it from git; docs/guides/RELEASE.md in script-tools says what goes in it"
[ -d "$root/node_modules" ] || missing "node_modules/" "make setup"
[ -d "$root/ios/Pods" ] || missing "ios/Pods/" "make setup"
command -v bundle >/dev/null 2>&1 || missing "bundler" "gem install bundler" "cd ios && bundle install"
stop_if_missing "cannot release $env"

# Every release installs its flavor's config first (owner's rule).
bash "$rn_lib_dir/../prepare_env.sh" "$env"

dotenv="$root/ios/fastlane/.env"
rn_require_keys "$dotenv" ASC_KEY_ID ASC_ISSUER_ID
if [ -z "${ASC_KEY_CONTENT:-$(read_property "$dotenv" ASC_KEY_CONTENT "")}" ]; then
  rn_require_keys "$dotenv" ASC_KEY_FILEPATH
  key_path="${ASC_KEY_FILEPATH:-$(read_property "$dotenv" ASC_KEY_FILEPATH "")}"
  # Relative to ios/, as on Flutter: ../env_assets/fastlane/AuthKey_<KEY_ID>.p8.
  case "$key_path" in /*) ;; *) key_path="$root/ios/$key_path" ;; esac
  [ -f "$key_path" ] || fail "ASC_KEY_FILEPATH points at $key_path, which does not exist"
fi
team_id="$(rn_ios_team_id "$root")"

workspace="$(rn_ios_workspace "$root")"
name="$(basename "$workspace" .xcworkspace)"
scheme="$(project_setting "$root" IOS_SCHEME "$name")"
app_identifier="$(rn_ios_app_identifier "$root")"
output_dir="$root/ios/build/release"
info "$app_identifier · team $team_id · ${workspace} · scheme $scheme"

if [ -n "$(git -C "$root" status --porcelain --untracked-files=no)" ]; then
  warn "uncommitted changes go into this build"
fi

if [ "$only" = upload ]; then
  [ -f "$output_dir/$scheme.ipa" ] && [ -f "$output_dir/version.txt" ] ||
    fail "no IPA to upload in ios/build/release — make release-ios-$env"
  # dev and prod write the same folder, so the IPA says which one it is.
  [ "$(cat "$output_dir/flavor.txt" 2>/dev/null)" = "$env" ] ||
    fail "the IPA in ios/build/release is not a $env build — make release-ios-$env"
else
  rm -rf "$output_dir"
  mkdir -p "$output_dir"
  printf '%s\n' "$env" >"$output_dir/flavor.txt"
fi
require_bundler ios
ensure_utf8_locale
(cd "$root/ios" && RN_WORKSPACE="$(basename "$workspace")" RN_SCHEME="$scheme" RN_APP_IDENTIFIER="$app_identifier" \
  RN_OUTPUT_DIR="$output_dir" IOS_TEAM_ID="$team_id" RELEASE_ENV="$env" RELEASE_NOTES="$note" RELEASE_ONLY="$only" \
  ASC_KEY_FILEPATH="${key_path:-}" bundle exec fastlane ios beta)

version="$(cat "$output_dir/version.txt")"
app_name="$(project_setting "$root" APP_NAME "$(basename "$root")")"
published="$(publish_release_file "$root" "$output_dir/$scheme.ipa" "$env-$app_name-$version" ipa "$env-$app_name-")"
print_release_summary "$published"

if [ "$only" = build ]; then
  done_msg "$env $version built — send it: make release-ios-$env testflight ONLY=upload"
else
  done_msg "$env $version is on TestFlight"
fi
