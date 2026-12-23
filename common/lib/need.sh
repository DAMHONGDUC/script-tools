#!/usr/bin/env bash
# What a command needs before it starts. Source this file after log.sh.
#
# Every script collects all that is missing first, then stops once, before it changes anything (owner's rule):
#
#   [10:04:31]:   ✘ missing: npm
#                 => install Node.js: brew install node
#   [10:04:31]: ✘   cannot set up — 1 thing missing, nothing was changed

NEED_COUNT=0

# Records one missing thing, then how to get it, one line per step. Never put a value from a secret file in either.
# Usage: missing "<what, by name or path>" "<fix>" ["<next step>"...]
missing() {
  bad "missing: $1" >&2
  shift
  local fix
  for fix in "$@"; do
    printf '%16s=> %s\n' '' "$fix" >&2
  done
  NEED_COUNT=$((NEED_COUNT + 1))
}

# Usage: need_file <path> "<fix>"...    need_dir <path> "<fix>"...    need_command <name> "<fix>"...
need_file() { [ -f "$1" ] || missing "$@"; }
need_dir() { [ -d "$1" ] || missing "$1/" "${@:2}"; }
need_command() { command -v "$1" >/dev/null 2>&1 || missing "$@"; }

need_xcode() {
  if [ "$(uname)" != Darwin ]; then
    missing "macOS" "an iOS build runs only on a Mac with Xcode"
  elif ! xcrun --find xcodebuild >/dev/null 2>&1; then
    missing "Xcode" "install it from the App Store, then: sudo xcode-select -s /Applications/Xcode.app"
  fi
}

# The gems a Gemfile names, installed. The Gemfile is in the folder the lane runs in or at the project root: bundler
# looks upwards. Usage: need_bundle <folder the lane runs in, e.g. ios>
need_bundle() {
  if [ ! -f "$1/Gemfile" ] && [ ! -f Gemfile ]; then
    missing "$1/Gemfile" "it names fastlane, and CocoaPods when the app uses it: restore it from git, or create it: make setup-fastlane"
  elif ! command -v bundle >/dev/null 2>&1; then
    missing "bundler" "gem install bundler" "cd $1 && bundle install"
  elif ! (cd "$1" && bundle check) >/dev/null 2>&1; then
    missing "gems of the Gemfile $1/ uses" "cd $1 && bundle install"
  fi
}

# Stops here when anything was recorded. Usage: stop_if_missing "<what cannot happen>"
stop_if_missing() {
  [ "$NEED_COUNT" != 0 ] || return 0
  local things="things"
  [ "$NEED_COUNT" != 1 ] || things="thing"
  fail "$1 — $NEED_COUNT $things missing, nothing was changed"
}
