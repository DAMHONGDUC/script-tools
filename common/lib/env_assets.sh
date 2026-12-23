#!/usr/bin/env bash
# Installs one flavor's files from env_assets/, the only place they are edited. Source this file after log.sh,
# need.sh and project.sh, from the project root, with FLAVORS set.
#
#   env_assets/<flavor>/    what differs between environments
#   env_assets/fastlane/    the App Store Connect key and signing settings every flavor shares
#
# A platform names its files with env_file, then calls env_install. No line printed here holds a value.

ENV_ROWS=""

# Usage: env_file need|opt <path under env_assets/> <installed path, or - when it is read in place> "<how to get it>"
env_file() {
  ENV_ROWS="$ENV_ROWS$1|$2|$3|$4
"
}

# True when git ignores env_assets/: the project keeps its config there, and a clone comes without it.
expects_env_assets() { git check-ignore -q env_assets/ 2>/dev/null; }

need_env_assets() {
  need_dir env_assets "not in git: copy it from your backup or another machine" "or start one: make setup-env"
}

# Writes env_assets/<flavor>/env.sample.json: the base keys and the project's ENV_KEYS, blank. One already there is kept
# (owner's rule); delete it for a new one. Then names the keys env.json lacks. Usage: write_env_sample <flavor>
write_env_sample() {
  local sample="env_assets/$1/env.sample.json" script lacking ENV_KEYS
  ENV_KEYS="$(project_setting "$PWD" ENV_KEYS)"
  export ENV_KEYS
  script="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../flutter/lib" && pwd)/dart_defines.py"
  if [ -e "$sample" ]; then
    item "kept     $sample"
  else
    python3 -I "$script" "$1" >"$sample"
    ok "created  $sample"
  fi
  lacking="$(python3 -I "$script" "$1" --missing)"
  [ -z "$lacking" ] || warn "env_assets/$1/env.json lacks $lacking — add each with its $1 value"
}

# The signing files of flavor $1, the same on every platform with an Android build. Usage: env_signing need|opt <flavor> <installed path>
env_signing() {
  env_file "$1" "$2/key.properties" "$3" "storeFile, storePassword, keyAlias and keyPassword of the upload key: copy it from your backup"
}

# The fastlane credentials. Usage: env_fastlane need|opt
env_fastlane() {
  env_file "$1" "fastlane/fastlane.env" "ios/fastlane/.env" "the App Store Connect key and signing settings every flavor shares: copy it from your backup"
}

# One command per file still on the old layout, for the owner to run: `mv -n` never replaces a file.
# Usage: old_layout_moves <platform>
old_layout_moves() {
  local flavor file name
  if [ -f env_assets/fastlane.env ]; then
    echo "mkdir -p env_assets/fastlane && mv -n env_assets/fastlane.env env_assets/fastlane/fastlane.env"
  elif [ "$1" = react_native ] && [ -f ios/fastlane/.env ] && [ ! -f env_assets/fastlane/fastlane.env ]; then
    echo "mkdir -p env_assets/fastlane && mv -n ios/fastlane/.env env_assets/fastlane/fastlane.env"
  fi
  for file in ios/fastlane/*.p8; do
    [ -f "$file" ] && echo "mkdir -p env_assets/fastlane && mv -n $file env_assets/fastlane/"
  done
  for flavor in $FLAVORS; do
    if [ -f "env_assets/$flavor.json" ] && [ -f "env/$flavor.json" ]; then
      echo "pick one of env_assets/$flavor.json and env/$flavor.json, and delete the other"
    elif [ -f "env_assets/$flavor.json" ]; then
      echo "mkdir -p env_assets/$flavor && mv -n env_assets/$flavor.json env_assets/$flavor/env.json"
    elif [ "$1" = flutter ] && [ -f "env/$flavor.json" ] && [ ! -f "env_assets/$flavor/env.json" ]; then
      echo "mkdir -p env_assets/$flavor && mv -n env/$flavor.json env_assets/$flavor/env.json"
    fi
    for file in "env_assets/$flavor"-*; do
      [ -f "$file" ] || continue
      name="${file#"env_assets/$flavor-"}"
      echo "mkdir -p env_assets/$flavor && mv -n $file env_assets/$flavor/$name"
    done
    if [ -f env/key.properties ] && [ ! -f "env_assets/$flavor/key.properties" ]; then
      echo "mkdir -p env_assets/$flavor && cp -n env/key.properties env_assets/$flavor/key.properties"
    fi
  done
  return 0
}

# Stops on the old layout. Reading it would keep two layouts alive, and a build could take the wrong file.
# Usage: refuse_old_layout <platform>
refuse_old_layout() {
  local moves
  moves="$(old_layout_moves "$1")"
  [ -n "$moves" ] || return 0
  bad "files are still on the old layout; back them up, then run:" >&2
  printf '\n%s\n\n' "$moves" >&2
  fail "nothing was changed — run make check-env after moving them"
}

# Copies every file named with env_file. All are checked before anything is written.
# `available` installs what is there and asks for nothing: a debug run needs no release key.
# Usage: env_install <flavor> [available]
env_install() {
  local flavor="$1" mode="${2:-}" need src dst fix pairs="" stale="" width=0 other

  while IFS='|' read -r need src dst fix; do
    [ -n "$need" ] || continue
    if [ -f "env_assets/$src" ]; then
      [ "$dst" = - ] || pairs="$pairs$src|$dst
"
    elif [ "$need" = need ] && [ "$mode" != available ]; then
      missing "env_assets/$src" "$fix"
    elif [ "$dst" != - ] && [ -f "$dst" ]; then
      # Left by another flavor, it would point this build at that flavor. A file of nobody's is not touched.
      for other in $FLAVORS; do
        if [ "$other" != "$flavor" ] && cmp -s "env_assets/$other/${src#*/}" "$dst"; then
          stale="$stale$dst
"
          break
        fi
      done
    fi
  done <<<"$ENV_ROWS"
  [ "$NEED_COUNT" = 0 ] || info "make check-env checks what is inside each file"
  stop_if_missing "cannot install the $flavor config"

  while IFS='|' read -r src dst; do
    [ "${#src}" -le "$width" ] || width="${#src}"
  done <<<"$pairs"

  step "config — $flavor"
  while IFS='|' read -r src dst; do
    [ -n "$src" ] || continue
    mkdir -p "$(dirname "$dst")"
    cp "env_assets/$src" "$dst"
    item "env_assets/$(pad "$src" "$width") => $dst"
  done <<<"$pairs"
  while read -r dst; do
    [ -n "$dst" ] || continue
    rm "$dst"
    item "$dst removed: another flavor's, and $flavor has none"
  done <<<"$stale"
  done_msg "$flavor config installed"
}
