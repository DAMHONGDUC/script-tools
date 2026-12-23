#!/usr/bin/env bash
# Uploads the IPA already in build/ios/ipa, without rebuilding — for a release that built and then failed to upload.
# Usage: <script-tools>/flutter/upload_ipa.sh <flavor>
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

TARGET="${1:-}"
require_flavor "$TARGET" "upload_ipa.sh <flavor>"

IPA_DIR="build/ios/ipa"
# Named before fastlane spends a minute on App Store Connect to say the same thing.
ls "$IPA_DIR"/*.ipa >/dev/null 2>&1 || missing "$IPA_DIR/*.ipa" "build it: make release-ios-$TARGET ONLY=build"
if [ -f "$IPA_DIR/flavor.txt" ] && [ "$(cat "$IPA_DIR/flavor.txt")" != "$TARGET" ]; then
  fail "the IPA in $IPA_DIR is a $(cat "$IPA_DIR/flavor.txt") build — make release-ios-$TARGET ONLY=build"
fi
need_file ios/fastlane/Fastfile "restore it from git, or write it: docs/guides/RELEASE.md in script-tools says what goes in it"
need_bundle ios
stop_if_missing "cannot upload $TARGET"

ensure_utf8_locale

step "upload $TARGET"
for ipa in "$IPA_DIR"/*.ipa; do
  item "$ipa"
done
# No notes: the lane composes "<flavor> - <version> (<build>)" itself.
(cd ios && bundle exec fastlane upload flavor:"$TARGET")

done_msg "uploaded $TARGET to TestFlight"
