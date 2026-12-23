#!/usr/bin/env bash
# Assertions, and throwaway projects that include this repo the way a submodule does. Source this file.
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAILED=0 PASSED=0
export NO_COLOR=1
# A runner's own settings must not steer the project under test.
unset PROJECT_ROOT ON DEVICE TEST ONLY NOTE SEND_TO STRIP DRY_RUN MAKEFLAGS MAKELEVEL

section() { printf '\n%s\n' "$1"; }
pass() { PASSED=$((PASSED + 1)); printf '  ok    %s\n' "$1"; }
flunk() {
  FAILED=$((FAILED + 1))
  printf '  FAIL  %s\n' "$1"
  [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/        /'
}

# An empty project of a platform, in a git repository, and moves into it.
# Usage: new_project <platform> ["<line of script-tools.properties>"]
new_project() {
  local dir="$WORK/$1-$RANDOM"
  mkdir -p "$dir/packages"
  cd "$dir" || exit 1
  git init -q
  ln -s "$REPO" packages/script-tools
  printf 'FLAVORS=dev prod\n%s\n' "${2:-}" >script-tools.properties
  printf 'PLATFORM := %s\nSCRIPT_TOOLS := packages/script-tools\ninclude $(SCRIPT_TOOLS)/common/commands.mk\n' "$1" >Makefile
}

# Usage: expect_ok "<what>" <command...>
expect_ok() {
  local what="$1" output
  shift
  if output="$("$@" 2>&1)"; then pass "$what"; else flunk "$what" "$output"; fi
}

# The command must fail, and say the text. Usage: expect_fail "<what>" "<text>" <command...>
expect_fail() {
  local what="$1" text="$2" output
  shift 2
  if output="$("$@" 2>&1)"; then
    flunk "$what (it passed)" "$output"
  elif printf '%s' "$output" | grep -qF -- "$text"; then
    pass "$what"
  else
    flunk "$what (no \"$text\")" "$output"
  fi
}

# The command's output must not match the pattern. Usage: expect_silent "<what>" "<regex>" <command...>
expect_silent() {
  local what="$1" pattern="$2" output
  shift 2
  output="$("$@" 2>&1)"
  if printf '%s' "$output" | grep -qE -- "$pattern"; then flunk "$what"; else pass "$what"; fi
}

expect_same() { if [ "$2" = "$3" ]; then pass "$1"; else flunk "$1" "$2
--- is not ---
$3"; fi; }
expect_file() { if [ -f "$1" ]; then pass "$1 is there"; else flunk "$1 is there"; fi; }
expect_no_file() { if [ -e "$1" ]; then flunk "$1 is not there"; else pass "$1 is not there"; fi; }

finish() {
  printf '\n%s passed, %s failed\n' "$PASSED" "$FAILED"
  [ "$FAILED" = 0 ]
}
