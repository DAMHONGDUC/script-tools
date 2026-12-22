#!/usr/bin/env bash
# Runs every tests/*_test.sh; fails when one does.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
status=0
for test in *_test.sh; do
  printf '== %s\n' "$test"
  bash "$test" || status=1
done
exit "$status"
