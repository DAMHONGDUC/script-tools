#!/usr/bin/env bash
# Lints with SwiftLint when the project configures it, else runs Xcode's static analyzer.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_ios_tools
[ ! -f .swiftlint.yml ] || need_command swiftlint "the project has a .swiftlint.yml: brew install swiftlint"
stop_if_missing "cannot analyze"

if [ -f .swiftlint.yml ]; then
  step "swiftlint"
  swiftlint lint --strict --quiet
else
  generate_project
  xcode_settings "${FLAVORS%% *}"
  step "xcode analyze"
  quiet_xcodebuild -project "$XCODE_PROJECT" -scheme "$SCHEME" -destination "generic/platform=iOS Simulator" analyze
fi
done_msg "analyzed"
