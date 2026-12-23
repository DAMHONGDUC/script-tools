#!/usr/bin/env bash
# Gives an app what release-ios needs in git: ios/Gemfile and ios/fastlane/Fastfile, then installs the gems.
# Never overwrites, so it is safe to run again. The team, bundle ids and entitlements come from the Xcode project.
# Signing is not set up here: on a Mac Xcode signs by itself, and only CI needs match (the certificates lane).
# Usage: <script-tools>/flutter/set_up_fastlane.sh
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

XCODE_PROJECT="ios/Runner.xcodeproj/project.pbxproj"
FASTFILE="ios/fastlane/Fastfile"
GEMFILE="ios/Gemfile"
# Bundler looks upwards, so a Gemfile at the root already serves ios/.
[ -f "$GEMFILE" ] || [ ! -f Gemfile ] || GEMFILE="Gemfile"

need_command bundle "gem install bundler"
if [ ! -f "$FASTFILE" ]; then
  need_command plutil "it ships with macOS: run this on a Mac"
  need_command python3 "xcode-select --install"
  need_file "$XCODE_PROJECT" "create the iOS app: flutter create --platforms=ios ."
  need_dir packages/script-tools "the Fastfile imports its lanes from there: add the submodule at that path"
fi
stop_if_missing "cannot set up fastlane"

if [ ! -f "$FASTFILE" ]; then
  # Read whole before a file is written: a project it cannot read leaves nothing behind.
  if ! content="$(plutil -convert json -o - "$XCODE_PROJECT" | python3 -I "$FLUTTER_TOOLS_DIR/lib/fastfile.py" "$FLAVORS" 2>&1)"; then
    while read -r line; do
      missing "$line" "set it in Xcode, or write $FASTFILE by hand: docs/guides/RELEASE.md in script-tools"
    done <<<"$content"
    stop_if_missing "cannot write $FASTFILE"
  fi
fi

step "files"
if [ -f "$GEMFILE" ]; then
  item "kept     $GEMFILE"
  grep -q fastlane "$GEMFILE" || warn "$GEMFILE does not name fastlane — add: gem \"fastlane\""
else
  printf 'source "https://rubygems.org"\n\ngem "fastlane"\n' >"$GEMFILE"
  ok "created  $GEMFILE"
fi
if [ -f "$FASTFILE" ]; then
  item "kept     $FASTFILE"
else
  mkdir -p "$(dirname "$FASTFILE")"
  printf '%s\n' "$content" >"$FASTFILE"
  ok "created  $FASTFILE"
fi

step "gems"
ensure_utf8_locale
(cd ios && bundle install) || fail "bundle install failed — the files are written: fix what it says, then run this again"

step "next"
item "first release of an app: Xcode => Settings => Accounts must hold your Apple ID, to create the App Store profile"
item "commit $GEMFILE, $GEMFILE.lock and $FASTFILE"
done_msg "fastlane is set up; next: make release-ios-${FLAVORS##* }"
