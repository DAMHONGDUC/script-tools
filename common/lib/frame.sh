#!/usr/bin/env bash
# Reads the command frame: commands.mk, <platform>/commands.conf and old_names.conf. Source this file after project.sh.

FRAME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Every command, in the order of the frame; a flavored one ends in -%.
frame_commands() { sed -nE 's/^([a-z%-]+): ## .*/\1/p' "$FRAME_DIR/commands.mk"; }

# One field of a command's line: 1 its group, 2 what it does, 3 its options. Usage: command_field <command> <1|2|3>
command_field() {
  awk -v command="$1:" -v field="$2" '
    $1 == command && $2 == "##" {
      sub(/^[^#]*## /, "")
      # Only the first two bars separate; the options use bars of their own.
      for (i = 1; i < field; i++) $0 = substr($0, index($0, "|") + 1)
      if (field < 3) $0 = substr($0, 1, index($0, "|") - 1)
      gsub(/^ +| +$/, "")
      print
    }' "$FRAME_DIR/commands.mk"
}

# The values a command accepts for an option, `build|upload`, or nothing. Usage: command_option <command> <OPTION>
command_option() {
  command_field "$1" 3 | tr ' ' '\n' | sed -n "s/^$2=//p"
}

# What runs a command on a platform: a script, with its arguments, or `none: <reason>`.
platform_script() {
  awk -v command="$2" 'index($0, command " = ") == 1 { print substr($0, length(command) + 4) }' "$FRAME_DIR/../$1/commands.conf"
}

platform_title() {
  case "$1" in
    flutter) echo "Flutter" ;;
    react_native) echo "React Native" ;;
    android) echo "Android" ;;
    ios) echo "iOS" ;;
  esac
}

# What to type instead of an old name, or nothing. Usage: new_name_of <platform> <typed> exact|pattern
new_name_of() {
  local platforms old now prefix
  while IFS='|' read -r platforms old now; do
    case "$platforms" in '#'* | '') continue ;; esac
    in_list "$1" "$platforms" || continue
    if [ "$3" = exact ] && [ "$old" = "$2" ]; then
      printf '%s\n' "$now"
      return 0
    fi
    prefix="${old%\%}"
    if [ "$3" = pattern ] && [ "$prefix" != "$old" ]; then
      case "$2" in
        "$prefix"*)
          printf '%s\n' "${now//%/${2#"$prefix"}}"
          return 0
          ;;
      esac
    fi
  done <"$FRAME_DIR/old_names.conf"
}
