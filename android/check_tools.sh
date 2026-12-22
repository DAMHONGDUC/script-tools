#!/usr/bin/env bash
# Names what a make target needs and this machine lacks, all at once, before Gradle or adb fails on it.
# Usage: <submodule path>/android/check_tools.sh [gradle] [device | emulator]   (from the project root)
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/need_android.sh"

for need in "$@"; do
  case "$need" in
    gradle) need_gradle "$PWD" ;;
    device | emulator) need_device "$need" ;;
    *) fail "usage: check_tools.sh [gradle] [device | emulator]" ;;
  esac
done

stop_if_missing "cannot start"
