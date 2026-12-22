#!/usr/bin/env bash
# Runs the tests of the first flavor's scheme on a simulator.
# Usage: [TEST=<Target/Class/test>] [DEVICE=<id>] <submodule path>/ios/run_tests.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_ios_tools
stop_if_missing "cannot test"
pick_device ios
generate_project
xcode_settings "${FLAVORS%% *}"

step "test ${TEST:-(whole suite)}"
set -- -project "$XCODE_PROJECT" -scheme "$SCHEME" -destination "id=$DEVICE_ID"
[ -z "${TEST:-}" ] || set -- "$@" "-only-testing:$TEST"
quiet_xcodebuild "$@" test
done_msg "tests passed"
