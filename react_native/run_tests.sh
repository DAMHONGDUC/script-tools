#!/usr/bin/env bash
# Runs the JavaScript tests. Usage: [TEST=<path or pattern>] <submodule path>/react_native/run_tests.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

cd "$(rn_project_root)"
need_command npm "install Node.js: brew install node"
need_dir node_modules "make setup"
stop_if_missing "cannot test"

step "test ${TEST:-(whole suite)}"
# shellcheck disable=SC2086 # several paths are separated by spaces
npm test -- ${TEST:-}
