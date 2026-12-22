#!/usr/bin/env bash
# Runs the unit tests of the first flavor. Usage: [TEST=<ClassName>] <submodule path>/android/run_tests.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

use_studio_jdk
need_gradle "$PROJECT_DIR"
stop_if_missing "cannot test"

step "test ${TEST:-(whole suite)}"
set -- ":$APP_MODULE:test$(flavor_title "${FLAVORS%% *}")DebugUnitTest"
[ -z "${TEST:-}" ] || set -- "$@" --tests "*$TEST*"
./gradlew "$@"
