#!/usr/bin/env bash
# Everything a fresh clone needs: submodules, the generated Xcode project, Swift packages.
# Usage: <submodule path>/ios/set_up.sh [--deep]   (--deep also clears this project's Xcode caches, and reopens it)
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

case "${1:-}" in
  --deep | '') ;;
  *) fail "usage: set_up.sh [--deep]" ;;
esac
need_command git "xcode-select --install"
need_ios_tools
stop_if_missing "cannot set up"

if [ -f .gitmodules ]; then
  step "submodules"
  git submodule update --init --recursive
fi

if [ "${1:-}" = --deep ]; then
  bash "$ios_lib_dir/../reset_xcode.sh"
else
  step "project"
  generate_project
  xcode_settings "${FLAVORS%% *}"
  step "swift packages"
  quiet_xcodebuild -project "$XCODE_PROJECT" -scheme "$SCHEME" -resolvePackageDependencies
fi

if expects_env_assets && [ ! -d env_assets ]; then
  warn "missing: env_assets/ — not in git: copy it from your backup or another machine, or start one: make setup-env"
fi
done_msg "set up; next: make run-${FLAVORS%% *}"
