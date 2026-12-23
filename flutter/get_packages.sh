#!/usr/bin/env bash
# Resolves the app and every package under packages/: the analyzer walks them all, and one left unresolved reports thousands of errors.
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_flutter
stop_if_missing "cannot get the packages"

step "dependencies"
$FL pub get
[ -d packages ] || exit 0
while read -r pubspec; do
  item "$(dirname "$pubspec")"
  (cd "$(dirname "$pubspec")" && $FL pub get >/dev/null </dev/null)
done < <(find packages -name pubspec.yaml -not -path '*/.*' -not -path '*/build/*' -not -path '*/ephemeral/*' | sort)
