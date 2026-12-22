#!/usr/bin/env bash
# Runs flutter test; arguments pass through, so a path runs just that file or folder.
# Usage: <script-tools>/flutter/run_tests.sh [test/features/x/y_test.dart ...]
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_flutter
[ "$#" != 0 ] || need_dir test "the app has no tests yet: they go in test/<path>_test.dart"
for arg in "$@"; do
  case "$arg" in
    test | test/* | *_test.dart) [ -e "${arg%%[?]*}" ] || missing "$arg" "no such test file or folder; the path starts at $PROJECT_DIR/" ;;
  esac
done
stop_if_missing "cannot test"

step "test ${*:-(whole suite)}"
$FL test "$@"
