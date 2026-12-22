#!/usr/bin/env bash
# Everything a fresh clone needs: submodules, then every Gradle dependency.
# Usage: <submodule path>/android/set_up.sh [--deep]   (--deep deletes every build output first)
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

case "${1:-}" in
  --deep | '') ;;
  *) fail "usage: set_up.sh [--deep]" ;;
esac
use_studio_jdk
need_command git "xcode-select --install"
need_gradle "$PROJECT_DIR"
stop_if_missing "cannot set up"

if [ "${1:-}" = --deep ]; then
  step "clean"
  ./gradlew clean
  rm -rf .gradle
fi

if [ -f .gitmodules ]; then
  step "submodules"
  git submodule update --init --recursive
fi

step "dependencies"
./gradlew ":$APP_MODULE:dependencies" --refresh-dependencies --quiet >/dev/null

if expects_env_assets && [ ! -d env_assets ]; then
  warn "missing: env_assets/ — not in git: copy it from your backup or another machine, or start one: make setup-env"
fi
done_msg "set up; next: make run-${FLAVORS%% *}"
