#!/usr/bin/env bash
# Starts the script behind one command of the frame, after checking the command, its flavor and its options.
# Usage: run_command.sh <platform> <typed command>   (called by common/commands.mk; options come from the environment)
set -eu
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/log.sh
source "$COMMON_DIR/lib/log.sh"
# shellcheck source=lib/project.sh
source "$COMMON_DIR/lib/project.sh"
# shellcheck source=lib/frame.sh
source "$COMMON_DIR/lib/frame.sh"

PLATFORM="$1"
TYPED="$2"
PROJECT="${PROJECT_ROOT:-$PWD}"
FLAVORS="$(project_flavors "$PROJECT")"

# Usage: stop "<message>" ["<next line>"...]
stop() {
  bad "$1" >&2
  shift
  local line
  for line in "$@"; do
    printf '%16s=> %s\n' '' "$line" >&2
  done
  exit 2
}

# An old name never runs something else: it prints the name to type now.
stop_if_old_name() {
  local now
  now="$(new_name_of "$PLATFORM" "$TYPED" "$1")"
  [ -z "$now" ] || stop "make $TYPED is gone" "$now"
}

COMMAND="" FLAVOR=""
stop_if_old_name exact
for name in $(frame_commands); do
  case "$name" in
    *-%)
      prefix="${name%\%}"
      if [ "$TYPED" = "${prefix%-}" ]; then
        stop "missing: the flavor" "type one of: $(for f in $FLAVORS; do printf 'make %s%s  ' "$prefix" "$f"; done)"
      fi
      case "$TYPED" in
        "$prefix"*) COMMAND="$name" FLAVOR="${TYPED#"$prefix"}" ;;
      esac
      ;;
    "$TYPED") COMMAND="$name" ;;
  esac
  [ -z "$COMMAND" ] || break
done
if [ -z "$COMMAND" ]; then
  stop_if_old_name pattern
  stop "no command named $TYPED" "make help lists them"
fi

SCRIPT="$(platform_script "$PLATFORM" "$COMMAND")"
case "$SCRIPT" in
  '') stop "$PLATFORM/commands.conf has no line for $COMMAND" ;;
  none:*) stop "make $TYPED: not available on $(platform_title "$PLATFORM") — ${SCRIPT#none: }" ;;
esac

if [ -n "$FLAVOR" ] && ! in_list "$FLAVOR" "$FLAVORS"; then
  stop "unknown flavor: $FLAVOR" "one of: ${FLAVORS// /, } (FLAVORS in script-tools.properties)"
fi

# `ONLY=uplaod` must not become a whole release, so a value the frame does not list stops here.
for option in ONLY ON; do
  value="${!option:-}"
  [ -n "$value" ] || continue
  allowed="$(command_option "$COMMAND" "$option")"
  [ -n "$allowed" ] || stop "make $TYPED takes no $option"
  in_list "$value" "${allowed//|/ }" || stop "$option=$value is not a choice of make $TYPED" "one of: ${allowed//|/, }"
done

# The word after the command, `testflight`: only where the frame lists it.
if [ -n "${SEND_TO:-}" ] && ! in_list "$SEND_TO" "$(command_field "$COMMAND" 3)"; then
  stop "make $TYPED does not send to $SEND_TO" "make help lists where a release goes"
fi

# Words, not a path: a line may carry an argument, `setup-deep = set_up.sh --deep`.
# shellcheck disable=SC2086
set -- $SCRIPT
script="$COMMON_DIR/../$PLATFORM/$1"
shift
[ "$COMMAND" != help ] || set -- "$PLATFORM"
[ -z "$FLAVOR" ] || set -- "$@" "$FLAVOR"
exec bash "$script" "$@"
