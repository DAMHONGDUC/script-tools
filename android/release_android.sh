#!/usr/bin/env bash
# One flavor's release: installs its config, then builds the signed APK and AAB into <project>/Release/.
# Usage: [ONLY=apk|aab] <submodule path>/android/release_android.sh <flavor>
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

flavor="${1:-}"
in_list "$flavor" "$FLAVORS" || fail "usage: release_android.sh <flavor>   (flavor: ${FLAVORS// /, })"

[ -z "${SEND_TO:-}" ] || fail "sending to $SEND_TO is not written yet for a native Android project"

# Every release installs its flavor's config first (owner's rule): the key of the other flavor must not sign it.
bash "$android_lib_dir/../prepare_env.sh" "$flavor"

for format in ${ONLY:-apk aab}; do
  step "release $flavor — $format"
  if [ -n "$(flavor_title "$flavor")" ]; then
    FLAVOR="$flavor" bash "$android_lib_dir/../build_release_$format.sh"
  else
    env -u FLAVOR bash "$android_lib_dir/../build_release_$format.sh"
  fi
done
done_msg "released $flavor for Android — upload Release/ in Play Console"
