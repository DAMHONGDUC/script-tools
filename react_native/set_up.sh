#!/usr/bin/env bash
# One-step setup of a React Native project: submodules, latest code, JS dependencies, then a clean
# CocoaPods install on macOS.
# Usage: <submodule path>/react_native/set_up.sh [--deep]   (NO_PULL=1 skips `git pull`)
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

deep=0
case "${1:-}" in
  --deep) deep=1 ;;
  '') ;;
  *) fail "usage: set_up.sh [--deep]" ;;
esac

root="$(rn_project_root)"
cd "$root"

need_command git "xcode-select --install"
need_command npm "install Node.js: brew install node"
need_file package-lock.json "npm ci installs from it: restore it from git, or make it: npm install"
if [ "$(uname)" = Darwin ] && [ -f ios/Podfile ]; then
  need_command bundle "gem install bundler"
  need_file Gemfile "it names CocoaPods: restore it from git"
fi
stop_if_missing "cannot set up"

# Only this project's outputs: the caches of the machine serve every other project too.
if [ "$deep" = 1 ]; then
  step "caches"
  rm -rf node_modules android/.gradle android/build android/app/build android/app/.cxx ios/build
fi

step "submodules"
git submodule update --init --recursive
git submodule foreach --quiet 'printf "  %s at %s\n" "$sm_path" "$(git rev-parse --short HEAD)"'

if [ -z "${NO_PULL:-}" ]; then
  step "pull"
  # Fast-forward only: never creates a merge commit; stops if the branch has diverged.
  git pull --ff-only
fi

step "JS dependencies"
npm ci

if [ "$(uname)" = Darwin ] && [ -f ios/Podfile ]; then
  step "CocoaPods"
  bundle install
  # A clean install, so pods match package.json after a pull or a branch switch.
  info "removing ios/Pods, ios/Podfile.lock and ios/build"
  rm -rf ios/Pods ios/Podfile.lock ios/build
  ensure_utf8_locale
  (cd ios && bundle exec pod install --repo-update)
else
  warn "skipping CocoaPods: iOS builds need macOS"
fi

done_msg "set up; next: make run-${FLAVORS%% *}"
