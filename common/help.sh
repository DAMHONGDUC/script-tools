#!/usr/bin/env bash
# The guide `make help` prints: the frame's commands this platform has, by group, then the project's own targets.
# Usage: help.sh <platform>
set -eu
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/project.sh
source "$COMMON_DIR/lib/project.sh"
# shellcheck source=lib/frame.sh
source "$COMMON_DIR/lib/frame.sh"

PLATFORM="$1"
PROJECT="${PROJECT_ROOT:-$PWD}"
FLAVORS="$(project_flavors "$PROJECT")"
FIRST="${FLAVORS%% *}"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  BOLD=$(printf '\033[1m') DIM=$(printf '\033[2m') OFF=$(printf '\033[0m')
else
  BOLD='' DIM='' OFF=''
fi

printf '%s%s%s - flavors: %s\n\n' "$BOLD" "$(platform_title "$PLATFORM")" "$OFF" "$FLAVORS"
printf '%sFirst time%s\n' "$BOLD" "$OFF"
printf '  %d. %-26s %s\n' \
  1 "make setup-env" "create env_assets/ with blank templates" \
  2 "make check-env" "after filling in env_assets/" \
  3 "make setup" "install everything" \
  4 "make run-$FIRST" "run the app"

group=""
for command in $(frame_commands); do
  case "$(platform_script "$PLATFORM" "$command")" in none:*) continue ;; esac
  if [ "$(command_field "$command" 1)" != "$group" ]; then
    group="$(command_field "$command" 1)"
    printf '\n%s%s%s\n' "$BOLD" "$group" "$OFF"
  fi
  printf '  make %-26s %s\n' "${command/\%/<flavor>}" "$(command_field "$command" 2)"
  options="$(command_field "$command" 3)"
  [ -z "$options" ] || printf '  %31s %s[%s]%s\n' '' "$DIM" "$options" "$OFF"
done

# `target: ## what it does` in the project's own make files.
own="$(cd "$PROJECT" && for file in ${PROJECT_MAKEFILES:-}; do sed -nE 's/^([A-Za-z0-9_%-]+):[^#]*## (.*)/\1|\2/p' "$file"; done)"
if [ -n "$own" ]; then
  printf '\n%sProject%s\n' "$BOLD" "$OFF"
  printf '%s\n' "$own" | while IFS='|' read -r target text; do
    printf '  make %-26s %s\n' "${target/\%/<flavor>}" "$text"
  done
fi
