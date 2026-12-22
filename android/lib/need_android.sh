#!/usr/bin/env bash
# What Gradle and adb need on this machine. Source this file.

need_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../common/lib" && pwd)"
# shellcheck source=../../common/lib/log.sh
source "$need_lib_dir/log.sh"
# shellcheck source=../../common/lib/need.sh
source "$need_lib_dir/need.sh"

STUDIO_JDK="/Applications/Android Studio.app/Contents/jbr/Contents/Home"

# The JDK Android Studio ships, when the machine names none of its own.
use_studio_jdk() {
  if [ -z "${JAVA_HOME:-}" ] && [ -d "$STUDIO_JDK" ]; then
    export JAVA_HOME="$STUDIO_JDK"
  fi
}

# Usage: need_gradle <project root>
need_gradle() {
  if [ ! -f "$1/gradlew" ]; then
    missing "gradlew" "restore it from git, or make it: gradle wrapper"
  elif [ ! -x "$1/gradlew" ]; then
    missing "the execute bit of gradlew" "chmod +x gradlew"
  fi

  # macOS ships a /usr/bin/java that only says no Java is installed, so it is run, not looked up.
  if ! "${JAVA_HOME:+$JAVA_HOME/bin/}java" -version >/dev/null 2>&1; then
    if [ -d "$STUDIO_JDK" ]; then
      missing "JAVA_HOME" "use the JDK of Android Studio: export JAVA_HOME=\"$STUDIO_JDK\"" "add that line to ~/.zshrc to keep it"
    else
      missing "a JDK" "install Android Studio, which ships one, or: brew install --cask temurin"
    fi
  fi

  if [ -z "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}" ] && [ ! -d "$HOME/Library/Android/sdk" ] && [ ! -d "$HOME/Android/Sdk" ] &&
    [ ! -f "$1/local.properties" ]; then
    missing "the Android SDK" "install it: Android Studio => SDK Manager" "or point ANDROID_HOME at yours"
  fi
}

# Usage: need_device [emulator]   a running device, or an emulator when the command works on nothing else
need_device() {
  local kind="${1:-device}" devices
  if ! command -v adb >/dev/null 2>&1; then
    missing "adb" "install it: Android Studio => SDK Manager => Platform-Tools, then add platform-tools/ to PATH"
    return 0
  fi

  devices="$(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')"
  [ "$kind" != emulator ] || devices="$(printf '%s\n' "$devices" | grep '^emulator-' || true)"
  if [ -n "$devices" ]; then
    return 0
  fi
  if adb devices | grep -q unauthorized; then
    missing "permission from the connected phone" "unlock it and accept the USB debugging prompt"
  elif [ "$kind" = emulator ]; then
    missing "a running emulator" "start one: Android Studio => Device Manager"
  else
    missing "a connected device" "plug in a phone with USB debugging on, or start an emulator: Android Studio => Device Manager"
  fi
}
