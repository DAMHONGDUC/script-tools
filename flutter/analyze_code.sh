#!/usr/bin/env bash
# Analyzes the project and every package under it. Infos fail the run too — the CI gate.
set -eu
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_flutter
stop_if_missing "cannot analyze"

step "analyze"
$FL analyze --fatal-infos "$@"
