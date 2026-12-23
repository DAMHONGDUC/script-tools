#!/usr/bin/env bash
# Picks the device a run command uses, and starts it when it is off. Source this file after log.sh and need.sh.

device_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Sets DEVICE_ID and DEVICE_SYSTEM (ios or android) from DEVICE, else from the first ready device of system $1.
# DEVICE_KIND is ios-simulator, ios-device, android-emulator or android-device.
# Usage: pick_device [ios|android]
pick_device() {
  local line state name
  if [ -n "${DEVICE:-}" ]; then
    line="$(python3 -I -B "$device_lib_dir/devices.py" find "$DEVICE")" || fail "no device $DEVICE — make devices lists them"
  else
    line="$(python3 -I -B "$device_lib_dir/devices.py" ready "$1")" ||
      fail "no $1 device is ready — take an id from make devices, one that is off is started: DEVICE=<id>"
  fi
  IFS=$'\t' read -r DEVICE_KIND state DEVICE_ID name <<<"$line"
  DEVICE_SYSTEM="${DEVICE_KIND%%-*}"
  case "$state" in
    off) start_device ;;
    offline) fail "$name is offline — unlock it and connect it" ;;
    unauthorized) fail "$name does not trust this machine — accept the prompt on the phone" ;;
  esac
  info "device: $name ($DEVICE_ID)"
}

start_device() {
  local line state sdk emulator waited=0
  info "starting $DEVICE_ID"
  if [ "$DEVICE_KIND" = ios-simulator ]; then
    xcrun simctl boot "$DEVICE_ID"
    xcrun simctl bootstatus "$DEVICE_ID" >/dev/null
    # The window app is Simulator up to Xcode 26 and Device Hub after it; without one the device still runs.
    open -a Simulator 2>/dev/null || open -b com.apple.dt.Devices 2>/dev/null || true
    return 0
  fi

  sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
  emulator="$(command -v emulator || printf '%s' "$sdk/emulator/emulator")"
  # Outlives this script: the app keeps running on it.
  nohup "$emulator" -avd "$DEVICE_ID" >/dev/null 2>&1 &
  while [ "$waited" -lt 180 ]; do
    sleep 3
    waited=$((waited + 3))
    line="$(python3 -I -B "$device_lib_dir/devices.py" find "$DEVICE_ID")" || continue
    state="$(printf '%s' "$line" | cut -f2)"
    if [ "$state" = running ]; then
      DEVICE_ID="$(printf '%s' "$line" | cut -f3)"
      "$(command -v adb || printf '%s' "$sdk/platform-tools/adb")" -s "$DEVICE_ID" wait-for-device shell \
        'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'
      return 0
    fi
  done
  fail "$DEVICE_ID did not start in 180 s — start it in Android Studio => Device Manager"
}

# The system a run is for when the app has both: ON, else the one it has. Usage: run_system <ios folder> <android folder>
run_system() {
  if [ -n "${ON:-}" ]; then
    printf '%s' "$ON"
  elif [ -d "$1" ] && [ -d "$2" ]; then
    fail "this app runs on both: add ON=ios, ON=android or DEVICE=<id> (make devices)"
  elif [ -d "$1" ]; then
    printf 'ios'
  else
    printf 'android'
  fi
}
