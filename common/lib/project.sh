#!/usr/bin/env bash
# Platform-independent helpers for locating a project and reading its settings. Source this file.

# Prints the project root: $PROJECT_ROOT, else the nearest directory at or above $PWD holding one of the marker files.
# Usage: find_project_root settings.gradle.kts settings.gradle
find_project_root() {
  if [ -n "${PROJECT_ROOT:-}" ]; then
    (cd "$PROJECT_ROOT" && pwd)
    return
  fi
  local dir="$PWD" marker
  while [ "$dir" != "/" ]; do
    for marker in "$@"; do
      if [ -e "$dir/$marker" ]; then
        printf '%s\n' "$dir"
        return
      fi
    done
    dir="$(dirname "$dir")"
  done
  echo "No project found above $PWD (looked for: $*); run from the project or set PROJECT_ROOT." >&2
  exit 1
}

# Prints one key from a .properties file without evaluating it as shell code, or the fallback when unset.
# Usage: read_property <file> <key> [fallback]
read_property() {
  local file="$1" key="$2" fallback="${3:-}" value=""
  if [ -f "$file" ]; then
    value="$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$file" | tail -1 | sed -E "s/^[^=]*=[[:space:]]*//; s/[[:space:]]+$//" || true)"
  fi
  printf '%s\n' "${value:-$fallback}"
}

# Prints a setting the project's Makefile holds, `KEY := value`; an older project keeps them in script-tools.properties.
# Read as text, so a script started without make finds the same value: nothing in it is expanded.
# Usage: project_setting <project root> <key> [fallback]
project_setting() {
  local value=""
  if [ -f "$1/Makefile" ]; then
    value="$(sed -nE "s/^$2[[:space:]]*[:?]?=[[:space:]]*//p" "$1/Makefile" | tail -1 | sed -E 's/(^|[[:space:]]+)#.*$//; s/[[:space:]]+$//')"
  fi
  [ -n "$value" ] || value="$(read_property "$1/script-tools.properties" "$2" "${3:-}")"
  printf '%s\n' "$value"
}

# The flavors of a project: FLAVORS in its Makefile, default "dev prod".
project_flavors() { project_setting "$1" FLAVORS "dev prod"; }

capitalize() {
  printf '%s%s\n' "$(printf '%s' "${1:0:1}" | tr '[:lower:]' '[:upper:]')" "${1:1}"
}

# True when $1 is one word of the space-separated list $2 — a flavor in FLAVORS, an env in a list.
# Usage: in_list <word> "<list>"
in_list() {
  [ -n "$1" ] || return 1
  case " $2 " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}
